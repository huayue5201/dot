-- 把 spec 应用到 buffer / 窗口。只在 FileType/BufEnter 时按该 buffer 的声明跑一次。
local M = {}

local spec = require("feat.navigation.spec")

--- 分发按键动作。
---@param action string|fun()
local function dispatch(action)
	if type(action) == "function" then
		action()
	elseif action == "smart_close" then
		require("feat.navigation.close").smart_close()
	elseif action == "next_error" then
		require("feat.navigation.errors").next_error_repeatable()
	elseif action == "prev_error" then
		require("feat.navigation.errors").prev_error_repeatable()
	else
		pcall(vim.cmd, action)
	end
end

---@param win integer
---@param buf integer
---@return boolean
local function win_shows(win, buf)
	return vim.api.nvim_win_is_valid(win) and vim.api.nvim_win_get_buf(win) == buf
end

--- 应用 buffer 选项 / 全局选项 / 窗口选项。
---@param buf integer
---@param win integer|nil
local function apply_options(buf, win, entry)
	for name, value in pairs(entry.opts or {}) do
		pcall(function()
			vim.bo[buf][name] = value
		end)
	end
	for name, value in pairs(entry.global or {}) do
		pcall(function()
			vim.o[name] = value
		end)
	end
	if win and win_shows(win, buf) then
		for name, value in pairs(entry.wo or {}) do
			pcall(function()
				vim.wo[win][name] = value
			end)
		end
	end
end

--- 应用键位。同一个 buffer 对同一类声明只映射一次（ft 变化会重算）。
---@param buf integer
---@param entry table
local function apply_keys(buf, entry)
	local ft = vim.bo[buf].filetype
	local key = ft ~= "" and ft or vim.bo[buf].buftype
	if vim.b[buf].nav_keys_for == key then
		return
	end
	for key, action in pairs(entry.keys or {}) do
		vim.keymap.set("n", key, function()
			dispatch(action)
		end, {
			buffer = buf,
			silent = true,
			noremap = true,
			nowait = true,
			desc = ("导航: %s"):format(key),
		})
	end
	vim.b[buf].nav_keys_for = key
end

--- 为 buffer 应用声明。由 init.lua 的 autocmd 调用。
---@param args? { buf: integer }
function M.buffer(args)
	local buf = (args and args.buf) or vim.api.nvim_get_current_buf()
	if buf == 0 or not vim.api.nvim_buf_is_valid(buf) then
		return
	end
	local entry = spec.of_buf(buf)
	if not entry then
		return
	end
	local win = vim.api.nvim_get_current_win()
	apply_options(buf, win, entry)
	apply_keys(buf, entry)
end

--- 测试用：清掉某个 buffer 的"已应用"标记。
function M._reset(buf)
	buf = buf or vim.api.nvim_get_current_buf()
	vim.b[buf].nav_keys_for = nil
end

return M
