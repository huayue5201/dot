-- 智能关窗：按 spec 里声明的 q 动作关，未声明的走 fallback。
--
-- 三种 fallback：
--   1. 浮窗 -> 直接关；
--   2. 还有别的参与布局的窗口 -> 关这个窗口；
--   3. 只剩一个窗口 -> 换成别的 buffer 再删（有未保存修改则拒绝，最后一个时确认退出）。
local M = {}

local api = vim.api
local spec = require("feat.navigation.spec")

--- 已被本模块关掉的窗口：防止同一个 q 连按触发两次关闭（第二次落到下一个窗口上）。
local closed = {}

api.nvim_create_autocmd("WinClosed", {
	group = api.nvim_create_augroup("NavSmartCloseCleanup", { clear = true }),
	desc = "清理 smart_close 的窗口标记",
	callback = function()
		for win in pairs(closed) do
			if not api.nvim_win_is_valid(win) then
				closed[win] = nil
			end
		end
	end,
})

local function safe_win_close(win, opts)
	if api.nvim_win_is_valid(win) then
		pcall(api.nvim_win_close, win, opts or { force = true, noautocmd = true })
	end
end

--- 当前 tab 里参与布局的（非浮动）窗口数。
--- 不能用 winnr("$")：它把浮窗也算进去，noice 等常驻浮窗会让「只剩一个窗口」误判成多窗口。
local function real_win_count()
	local n = 0
	for _, w in ipairs(api.nvim_tabpage_list_wins(0)) do
		if api.nvim_win_get_config(w).relative == "" then
			n = n + 1
		end
	end
	return n
end

--- fallback 用的替换 buffer：只取 buflisted，普通文件（buftype 为空）优先，再按 MRU 排序
---@param exclude integer 要排除的 buffer（通常是即将被删的那个）
---@return integer?
local function pick_fallback_buf(exclude)
	local candidates = {}
	for _, info in ipairs(vim.fn.getbufinfo({ buflisted = 1 })) do
		local b = info.bufnr
		if b ~= exclude and info.loaded and api.nvim_buf_is_valid(b) then
			candidates[#candidates + 1] = {
				buf = b,
				-- 普通文件 > 其它 listed buffer（terminal/help/qf 等 buftype 非空）
				normal = vim.bo[b].buftype == "" and 1 or 0,
				lastused = info.lastused or 0,
			}
		end
	end
	table.sort(candidates, function(a, b)
		if a.normal ~= b.normal then
			return a.normal > b.normal
		end
		return a.lastused > b.lastused
	end)
	return candidates[1] and candidates[1].buf or nil
end

---@param action string|fun()
---@return boolean ok
---@return string? errmsg
local function run_action(action)
	if type(action) == "function" then
		return pcall(action)
	end
	if action == "smart_close" then
		M.smart_close()
		return true
	end
	return pcall(vim.cmd, action)
end

--- 智能关闭窗口。
---@param target_win? integer 目标窗口，默认当前窗口
function M.smart_close(target_win)
	local win = target_win or api.nvim_get_current_win()

	if closed[win] or not api.nvim_win_is_valid(win) then
		closed[win] = true
		return
	end

	local buf = api.nvim_win_get_buf(win)
	local name = vim.fn.bufname(buf)

	local action = spec.close_action(buf)

	if action then
		-- 声明窗口的关闭动作一律针对"它自己"，所以在目标窗口不是当前窗口时先切过去。
		if win ~= api.nvim_get_current_win() and api.nvim_win_is_valid(win) then
			pcall(api.nvim_set_current_win, win)
		end
		local ok, errmsg = run_action(action)
		if not ok then
			vim.notify(string.format("关闭失败：%s", tostring(errmsg)), vim.log.levels.ERROR)
			return -- 不记账，允许再次尝试
		end
		closed[win] = true
		return
	end

	-- fallback
	if api.nvim_win_get_config(win).relative ~= "" then
		safe_win_close(win, { force = false, noautocmd = true })
		if not api.nvim_win_is_valid(win) then
			closed[win] = true
		end
		return
	end

	if real_win_count() > 1 then
		safe_win_close(win)
		if not api.nvim_win_is_valid(win) then
			closed[win] = true
		end
		return
	end

	-- 只剩一个窗口：切到别的 buffer 再删当前
	local other_buf = pick_fallback_buf(buf)
	if not other_buf then
		if vim.fn.confirm("这是最后一个窗口，确认退出 Neovim？", "&是\n&否", 2) == 1 then
			vim.cmd("qa")
		end
		return
	end

	-- 有未保存修改时不静默丢弃（'hidden' 开启时 buf_delete 会直接丢弃改动）
	if vim.bo[buf].modified then
		vim.notify(
			string.format("缓冲区 %s 有未保存修改，已取消关闭", name ~= "" and name or "[No Name]"),
			vim.log.levels.WARN
		)
		return
	end

	api.nvim_win_set_buf(win, other_buf)
	local ok, errmsg = pcall(api.nvim_buf_delete, buf, { force = false })
	if not ok or api.nvim_buf_is_valid(buf) then
		-- 删除失败（多为未保存修改）：恢复窗口内容，避免误以为已关闭
		if api.nvim_win_is_valid(win) then
			api.nvim_win_set_buf(win, buf)
		end
		vim.notify(
			string.format(
				"无法关闭 %s：%s",
				vim.fn.bufname(buf),
				ok and "缓冲区仍存在（可能有未保存修改）" or tostring(errmsg)
			),
			vim.log.levels.WARN
		)
		return
	end

	closed[win] = true
end

--- 测试用：清空"已关闭"记账。
function M._reset()
	closed = {}
end

--- 批量关窗时能否动这个窗口：跳过浮窗、声明窗口（dap/overseer/neotest 等）、
--- winfixbuf 窗口和非常规文件（terminal/help/无名 buffer）。
---@param win integer
---@return boolean
local function batch_closable(win)
	if api.nvim_win_get_config(win).relative ~= "" then
		return false
	end
	if vim.wo[win].winfixbuf then
		return false
	end
	local buf = api.nvim_win_get_buf(win)
	local entry = spec.of_buf(buf)
	if entry then
		-- 声明为状态窗口（focus=redirect）或声明了 winfixbuf 的面板：批量关窗不动
		if entry.focus == "redirect" or (entry.wo and entry.wo.winfixbuf) then
			return false
		end
	end
	if vim.bo[buf].buftype ~= "" then
		return false
	end
	return api.nvim_buf_get_name(buf) ~= ""
end

--- buffer 所在目录；无名 buffer 返回 nil。
---@param buf integer
---@return string?
local function buf_dir(buf)
	local name = api.nvim_buf_get_name(buf)
	if name == "" then
		return nil
	end
	return vim.fn.fnamemodify(name, ":p:h")
end

--- 按条件批量关闭当前 tab 里的其它窗口（始终跳过不可动窗口）。
---@param predicate fun(win: integer, dir: string?): boolean
---@return integer count
local function close_matching(predicate)
	local cur = api.nvim_get_current_win()
	local n = 0
	for _, win in ipairs(api.nvim_tabpage_list_wins(0)) do
		if win ~= cur and api.nvim_win_is_valid(win) and batch_closable(win) then
			if predicate(win, buf_dir(api.nvim_win_get_buf(win))) then
				M.smart_close(win)
				n = n + 1
			end
		end
	end
	return n
end

--- 关闭当前 tab 里、文件目录与当前文件不同的窗口（原 <leader>caw 的能力）。
--- 当前文件无名或非常规文件时不做任何事（无法判定"本目录"）。
---@return integer count
function M.close_outside_dir()
	local cur_dir = buf_dir(api.nvim_win_get_buf(api.nvim_get_current_win()))
	if not cur_dir then
		vim.notify("当前 buffer 没有文件路径，无法按目录区分", vim.log.levels.WARN)
		return 0
	end
	return close_matching(function(_, dir)
		return dir ~= nil and dir ~= cur_dir
	end)
end

--- 关闭当前 tab 里的其它窗口（跳过浮窗 / 状态窗口 / winfixbuf）。
---@return integer count
function M.close_others()
	return close_matching(function()
		return true
	end)
end

return M
