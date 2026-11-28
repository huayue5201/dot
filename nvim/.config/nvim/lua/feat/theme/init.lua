-- 多主题管理：安装见 lua/plugins/ui/colorscheme.lua，条目见 lua/feat/theme/themes.lua。
-- 这里负责三件事：激活（setup → :colorscheme）、记住上次选择、:Theme 选择界面。
--
-- 用法：
--   :Theme              列表选择（回车切换，写盘记住）
--   :Theme kanagawa-ink 直接切
--   :Theme reset        回默认（kissaten-evening）
--   <leader>uT          同 :Theme
--
-- 记忆文件放 stdpath("state")/theme.json，不进配置仓库（每台机器各留各的）。

local M = {}

local DEFAULT_ID = "kissaten-evening"
local STATE_FILE = vim.fs.joinpath(vim.fn.stdpath("state"), "theme.json")

local entries = require("feat.theme.themes")
local by_id = {}
for _, e in ipairs(entries) do
	by_id[e.id] = e
end

---@type string? 当前生效的条目 id（未应用过为 nil）
local current_id

----------------------------------------------------------------------
-- 持久化
----------------------------------------------------------------------

local function read_saved()
	local ok, lines = pcall(vim.fn.readfile, STATE_FILE)
	if not ok or type(lines) ~= "table" then
		return nil
	end
	local ok2, data = pcall(vim.json.decode, table.concat(lines, "\n"))
	if not ok2 or type(data) ~= "table" then
		return nil
	end
	return data.theme
end

local function write_saved(id)
	vim.fn.mkdir(vim.fn.stdpath("state"), "p")
	local ok, err = pcall(vim.fn.writefile, { vim.json.encode({ theme = id }) }, STATE_FILE)
	if not ok then
		vim.notify("主题记忆写入失败: " .. tostring(err), vim.log.levels.WARN)
	end
end

----------------------------------------------------------------------
-- 激活
----------------------------------------------------------------------

---@param id string
---@param opts? { persist?: boolean, quiet?: boolean }
---@return boolean ok
function M.apply(id, opts)
	opts = opts or {}
	local e = by_id[id]
	if not e then
		return false
	end

	if e.bg then
		vim.o.background = e.bg
	end
	if e.setup then
		local ok, err = pcall(e.setup)
		if not ok then
			vim.notify(("主题 %s 的 setup 失败: %s"):format(id, err), vim.log.levels.ERROR)
			return false
		end
	end
	local ok, err = pcall(vim.cmd.colorscheme, e.cs)
	if not ok then
		vim.notify(("应用主题 %s (%s) 失败: %s"):format(id, e.cs, err), vim.log.levels.ERROR)
		return false
	end

	current_id = id
	vim.g.theme_id = id
	if opts.persist ~= false then
		write_saved(id)
	end
	if not opts.quiet then
		vim.notify(("主题: %s"):format(e.label or id), vim.log.levels.INFO)
	end
	return true
end

---@return string?
function M.current()
	return current_id
end

---@return string[]
function M.ids()
	local out = {}
	for _, e in ipairs(entries) do
		out[#out + 1] = e.id
	end
	return out
end

---@return table[]
function M.list()
	return vim.deepcopy(entries)
end

----------------------------------------------------------------------
-- 选择界面
----------------------------------------------------------------------

---@param e table
local function preview(e)
	local lines = {
		("主题: %s"):format(e.label or e.id),
		("id: %s"):format(e.id),
		("colorscheme: %s"):format(e.cs),
		("family: %s"):format(e.family or "-"),
		("background: %s"):format(e.bg or "继承"),
	}
	if e.note then
		lines[#lines + 1] = ""
		lines[#lines + 1] = e.note
	end
	if e.id == current_id then
		lines[#lines + 1] = ""
		lines[#lines + 1] = "← 当前主题"
	end
	return lines
end

function M.pick()
	require("ui.picker").pick({
		title = "Theme",
		items = entries,
		text = function(e)
			return (e.id == current_id and "● " or "  ") .. (e.label or e.id)
		end,
		preview = preview,
		on_choose = function(e)
			M.apply(e.id)
		end,
	})
end

----------------------------------------------------------------------
-- 启动 / 命令
----------------------------------------------------------------------

function M.setup()
	vim.api.nvim_create_user_command("Theme", function(cmd)
		local arg = cmd.args ~= "" and cmd.args or nil
		if arg == nil then
			M.pick()
		elseif arg == "reset" then
			M.apply(DEFAULT_ID)
		elseif by_id[arg] then
			M.apply(arg)
		else
			vim.notify(
				("未知主题 %s\n可用: %s\nreset = 回默认"):format(arg, table.concat(M.ids(), ", ")),
				vim.log.levels.ERROR
			)
		end
	end, {
		nargs = "?",
		desc = "切换配色主题（无参 = 列表，reset = 回默认）",
		complete = function(arg)
			local out = { "reset" }
			for _, id in ipairs(M.ids()) do
				if arg == "" or id:find(arg, 1, true) == 1 then
					out[#out + 1] = id
				end
			end
			return out
		end,
	})

	-- 恢复上次选择；存档不存在或已失效就回默认。
	-- 调用点必须在所有插件 config 之后（init.lua 末尾），否则这些插件的
	-- ColorScheme 钩子收不到这次激活。
	local saved = read_saved()
	if saved and by_id[saved] and M.apply(saved, { persist = false, quiet = true }) then
		return
	end
	if not M.apply(DEFAULT_ID, { persist = false, quiet = true }) then
		vim.notify("默认主题 " .. DEFAULT_ID .. " 应用失败", vim.log.levels.ERROR)
	end
end

return M
