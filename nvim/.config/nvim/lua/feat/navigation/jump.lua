-- 跳转落点守卫。
--
-- 痛点：焦点在插件的「状态窗口」里（sqmeow 的抽屉/表格、neo-tree 等），打开文件或 LSP
-- 跳转会把目标文件塞进这个窗口，插件界面被顶掉。'winfixbuf' 只能拒绝（E1513），不能改道。
--
-- 做法：
--   * 插件侧把状态窗口设为 'winfixbuf'，于是「原地被替换」不可能发生，最差只是 E1513；
--   * 这里在会「跳到当前位置」的入口改道：跳转前把焦点挪到最近用过的普通编辑窗口，
--     Neovim 自己就不会去动状态窗口；
--   * 状态 buffer 被 wipe 后要把锁在窗口上的 'winfixbuf' 解开，否则那个窗口会变成
--     再也打不开文件的死窗口。
--
-- 补丁面刻意压到最小：只托住「当前窗口换 buffer」的两个入口（因为 sqmeow 等插件自己
-- 设了 winfixbuf，没有别的事件钩子能在 E1513 之前介入），加 LSP 的 _show_document。
-- 都可以用 vim.g.nav_jump_patch = false 关掉。
local M = {}

local api = vim.api
local spec = require("feat.navigation.spec")

--- 窗口是否是「状态窗口」：插件自己锁了它，或它显示的是声明为 focus = "redirect" 的界面。
---@param win integer
---@return boolean
function M.is_state_window(win)
	if type(win) ~= "number" or not api.nvim_win_is_valid(win) then
		return false
	end
	if vim.fn.exists("&winfixbuf") == 1 and vim.wo[win].winfixbuf then
		return true
	end
	local ok, state = pcall(function()
		return spec.is_state_buf(api.nvim_win_get_buf(win))
	end)
	return ok and state
end

--- 窗口是否可以充当跳转落点：普通 split，显示的是一个普通文件 buffer。
---@param win integer
---@return boolean
local function is_editor(win)
	if type(win) ~= "number" or not api.nvim_win_is_valid(win) then
		return false
	end
	if api.nvim_win_get_config(win).relative ~= "" then
		return false
	end
	if M.is_state_window(win) then
		return false
	end
	local ok, buftype = pcall(function()
		return vim.bo[api.nvim_win_get_buf(win)].buftype
	end)
	return ok and buftype == ""
end

--- 最近一次停留过的普通编辑窗口。跳转优先落在它上面。
---@type integer|nil
local last_editor = nil

--- 找跳转落点。`create` 为真时，实在没有编辑窗口就新开一个（不开在侧边栏那一侧）。
---@param create? boolean
---@return integer|nil
function M.editing_window(create)
	if is_editor(last_editor) then
		return last_editor
	end
	for _, win in ipairs(api.nvim_tabpage_list_wins(0)) do
		if is_editor(win) then
			return win
		end
	end
	if create then
		local side = vim.tbl_filter(function(win)
			return api.nvim_win_is_valid(win) and M.is_state_window(win)
		end, api.nvim_tabpage_list_wins(0))
		local right = #side > 0 and api.nvim_win_get_position(side[1])[2] > 0
		vim.cmd(right and "topleft new" or "botright new")
		return api.nvim_get_current_win()
	end
	return nil
end

--- 把焦点从状态窗口挪回编辑区；已经在编辑区就什么都不做。
---@param create? boolean 没有编辑窗口时是否新开一个
---@return boolean 是否成功改道
function M.to_editor(create)
	local cur = api.nvim_get_current_win()
	if not M.is_state_window(cur) then
		return false
	end
	local win = M.editing_window(create)
	if not win then
		return false
	end
	api.nvim_set_current_win(win)
	return true
end

--- 改道后重试一次「在当前窗口显示这个 buffer」。
---@param set_buf fun(buf: integer)
---@param buf integer
---@return boolean redirected
local function retry_in_editor(set_buf, buf)
	if not M.to_editor(true) then
		return false
	end
	set_buf(buf)
	return true
end

--- 把「当前窗口换 buffer」的入口兜起来：被 'winfixbuf' 顶回来时不是报 E1513，
--- 而是把落点换到编辑区重试一次。
local function guard_buffer_switches()
	local set_current_buf = api.nvim_set_current_buf
	---@diagnostic disable-next-line: duplicate-set-field
	api.nvim_set_current_buf = function(buf)
		local ok, err = pcall(set_current_buf, buf)
		if ok then
			return
		end
		if not tostring(err):match("E1513") or not retry_in_editor(set_current_buf, buf) then
			error(err, 1)
		end
	end

	local set_win_buf = api.nvim_win_set_buf
	---@diagnostic disable-next-line: duplicate-set-field
	api.nvim_win_set_buf = function(win, buf)
		-- 只有「当前窗口」才改道；显式指定别的窗口是调用方自己的决定。
		local current = win == 0 or win == api.nvim_get_current_win()
		if not current or not M.is_state_window(api.nvim_get_current_win()) then
			return set_win_buf(win, buf)
		end
		local ok, err = pcall(set_win_buf, win, buf)
		if ok then
			return
		end
		if not tostring(err):match("E1513") or not retry_in_editor(function(b)
			set_win_buf(0, b)
		end, buf) then
			error(err, 1)
		end
	end

	M._unpatch_switches = function()
		api.nvim_set_current_buf = set_current_buf
		api.nvim_win_set_buf = set_win_buf
		M._unpatch_switches = nil
	end
end

--- LSP 跳转入口（:help vim.lsp.util.show_document()）自己决定把 buffer 塞进当前窗口，
--- 所以在这里先改道。私有 API，用存在性 + 参数个数做前置校验，不满足就不装。
local function redirect_show_document()
	local orig = vim.lsp.util._show_document
	if type(orig) ~= "function" then
		return
	end
	local info = debug.getinfo(orig, "u")
	if not info or (info.nparams or 0) < 3 then
		return
	end
	---@diagnostic disable-next-line: duplicate-set-field
	vim.lsp.util._show_document = function(uri, range, position_encoding, opts)
		opts = opts or {}
		-- focus == false 的预览本来就不动焦点，也不用改道。
		if opts.focus ~= false then
			M.to_editor()
		end
		return orig(uri, range, position_encoding, opts)
	end
end

--- 记住窗口归属：状态 buffer 被 wipe 之后，补一次 'winfixbuf' 解锁。
local function watch_windows()
	local ours = {}

	api.nvim_create_autocmd({ "BufWinEnter", "WinEnter" }, {
		group = api.nvim_create_augroup("NavJumpRedirect", { clear = false }),
		callback = function()
			local win = api.nvim_get_current_win()
			if M.is_state_window(win) then
				ours[win] = true
			elseif ours[win] then
				ours[win] = nil
				if vim.fn.exists("&winfixbuf") == 1 and vim.wo[win].winfixbuf then
					vim.wo[win].winfixbuf = false
				end
			end
			if is_editor(win) then
				last_editor = win
			end
		end,
	})

	api.nvim_create_autocmd("WinClosed", {
		group = api.nvim_create_augroup("NavJumpRedirect", { clear = false }),
		callback = function(args)
			local win = tonumber(args.match)
			ours[win] = nil
			if last_editor == win then
				last_editor = nil
			end
		end,
	})
end

function M.setup()
	if M._set_up then
		return
	end
	M._set_up = true

	watch_windows()

	if vim.g.nav_jump_patch == false then
		return
	end
	redirect_show_document()
	guard_buffer_switches()
end

--- 测试用：卸载对 api 的包装。
function M._teardown()
	if M._unpatch_switches then
		M._unpatch_switches()
	end
end

return M
