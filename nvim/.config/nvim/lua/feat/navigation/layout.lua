-- 窗口尺寸守卫（无状态机版）。
--
-- 规则只有一条：**声明即真相**。布局拓扑变化（开/关窗、切 tab、终端 resize）后，
-- 把每个声明窗口塞回 spec 里的期望尺寸，空间交给弹性窗口分摊。
--
-- 不做"猜用户是不是手动拖过"那套启发式：那种区分本质不可判定，只能靠时间窗 + 按键
-- 旁路去赌，失败还是静默的。想固化一次手动尺寸就用 :NavSizeHere（显式、可撤销），
-- 否则下次布局变化就回到声明值。
--
-- 只在拓扑事件后 enforce，且用「布局签名」去重：签名没变就什么都不做，避免自己触发
-- 自己、也避免无谓 resize。
local M = {}

local api = vim.api
local spec = require("feat.navigation.spec")

--- 每个 tab 上一次 enforce 后的布局签名：tab -> string。
local sig = {}

--- 空间不足的告警去重。
local notified = {}

--- 会话级显式尺寸（:NavSizeHere 写入）。以 JSON 存在 vim.g 里，重启即失效。
--- key(filetype/buftype) -> { w?: integer, h?: integer }
---@return table<string, { w?: integer, h?: integer }>
local function overrides()
	local raw = vim.g.nav_size_override
	local ok, decoded = pcall(vim.json.decode, type(raw) == "string" and raw or "")
	return ok and type(decoded) == "table" and decoded or {}
end

---@param t table
local function save_overrides(t)
	vim.g.nav_size_override = vim.json.encode(t)
end

--- 真正的普通窗口（排除浮窗）。
local function real(win)
	return api.nvim_win_is_valid(win) and api.nvim_win_get_config(win).relative == ""
end

--- 窗口的匹配键：filetype 优先，否则 buftype。
local function key_of(win)
	local buf = api.nvim_win_get_buf(win)
	local ft = vim.bo[buf].filetype
	return ft ~= "" and ft or vim.bo[buf].buftype
end

local function resolve(size)
	if type(size) == "function" then
		local ok, res = pcall(size)
		return ok and res or nil
	end
	return size
end

--- 同一个 buffer 同时开在多个窗口里（如冻结表头拆出的辅助窗口）时，声明尺寸该给谁没有
--- 答案，索性不碰。
local function shared(win, buf)
	return #vim.fn.win_findbuf(buf or api.nvim_win_get_buf(win)) > 1
end

--- 某窗口的期望尺寸：override 优先，其次声明值。只回归声明里管着的维度。
---@return integer|nil width, integer|nil height
local function desired(win)
	local buf = api.nvim_win_get_buf(win)
	if shared(win, buf) then
		return nil
	end
	local key = key_of(win)
	local entry = spec.windows[key]
	if not entry or not entry.size then
		return nil
	end
	local size = resolve(entry.size) or {}
	local ov = overrides()[key] or {}
	return size.width and (ov.w or size.width), size.height and (ov.h or size.height)
end

--- tab 内非浮窗的包围盒（0 基，右/下为开区间）。
---@return integer left, integer top, integer right, integer bottom
local function bounds(tab)
	local left, top, right, bottom = math.huge, math.huge, -1, -1
	for _, win in ipairs(api.nvim_tabpage_list_wins(tab)) do
		if real(win) then
			local pos = api.nvim_win_get_position(win)
			left = math.min(left, pos[2])
			top = math.min(top, pos[1])
			right = math.max(right, pos[2] + api.nvim_win_get_width(win))
			bottom = math.max(bottom, pos[1] + api.nvim_win_get_height(win))
		end
	end
	return left, top, right, bottom
end

---@param tab integer
---@param dim "w"|"h"
---@return integer
local function total_of(tab, dim)
	local l, t, r, b = bounds(tab)
	if r < 0 then
		return 0
	end
	return dim == "w" and (r - l) or (b - t)
end

local function warn_once(msg)
	if notified[msg] then
		return
	end
	notified[msg] = true
	vim.notify(msg, vim.log.levels.DEBUG)
end

--- 该 tab 内该维度是否存在「可接收空间的窗口」（非 winfix）。目标窗口自己不算：
--- 把声明窗口拉回期望尺寸时，多出来的空间必须落在它之外，否则 frame_set 拿不到空间会
--- 静默失败，窗口卡在错误尺寸。
---@param tab integer
---@param dim "w"|"h"
---@param skip integer
---@return boolean
local function has_donor(tab, dim, skip)
	for _, win in ipairs(api.nvim_tabpage_list_wins(tab)) do
		if win ~= skip and real(win) then
			local fixed = dim == "w" and vim.wo[win].winfixwidth or vim.wo[win].winfixheight
			if not fixed then
				return true
			end
		end
	end
	return false
end

--- 写一次尺寸，并在这次修改让窗口区域「缩」掉时立刻撤销。
---
--- cmdheight=0 时 Neovim 会把窗口让出的行变成命令行区，屏幕上出现一块纯背景空白带且
--- 不会自己收回（wincmd = 也救不回）；宽度上对应的是 frame 右边界缩进、右侧留死列。
--- 所以改完立刻核对：命令行区变高、或包围盒变窄 -> 写回旧值。
local function resize_safely(win, dim, value)
	local set = dim == "w" and api.nvim_win_set_width or api.nvim_win_set_height
	local get = dim == "w" and api.nvim_win_get_width or api.nvim_win_get_height
	local old = get(win)
	if old == value then
		return
	end

	local tab = api.nvim_win_get_tabpage(win)
	local cmd, right = vim.o.cmdheight, select(3, bounds(tab))
	if not pcall(set, win, value) then
		return
	end
	if vim.o.cmdheight > cmd or select(3, bounds(tab)) < right then
		pcall(set, win, old)
	end
end

--- 为每个声明窗口算出最终写入的尺寸（必要时按比例压缩，避免注定失败的 resize）。
---@param tab integer
---@return { win: integer, w: integer|nil, h: integer|nil }[]
local function plan(tab)
	local targets, elastic = {}, 0
	for _, win in ipairs(api.nvim_tabpage_list_wins(tab)) do
		if real(win) then
			local w, h = desired(win)
			if w or h then
				targets[#targets + 1] = { win = win, w = w, h = h }
			else
				elastic = elastic + 1
			end
		end
	end

	for _, dim in ipairs({ "w", "h" }) do
		local total = total_of(tab, dim)
		local sum = 0
		for _, d in ipairs(targets) do
			sum = sum + (d[dim] or 0)
		end
		if total > 0 and sum > 0 then
			-- 弹性窗口每列/行至少留 1
			local avail = math.max(0, total - elastic)
			if sum > avail then
				local scale = avail / sum
				for _, d in ipairs(targets) do
					if d[dim] then
						d[dim] = math.max(1, math.floor(d[dim] * scale))
					end
				end
				warn_once(("[navigation] %s空间不足，已按比例压缩声明尺寸"):format(dim == "w" and "宽度" or "高度"))
			end
		end
	end

	return targets
end

---@param tab integer
local function enforce(tab)
	for _, d in ipairs(plan(tab)) do
		if d.w and has_donor(tab, "w", d.win) then
			resize_safely(d.win, "w", d.w)
		end
		if d.h and has_donor(tab, "h", d.win) then
			resize_safely(d.win, "h", d.h)
		end
	end
end

--- 布局签名：窗口集合 + 各窗口尺寸 + 窗口当前承载的类型。
---@param tab integer
---@return string
local function layout_sig(tab)
	local parts = {}
	for _, win in ipairs(api.nvim_tabpage_list_wins(tab)) do
		if real(win) then
			parts[#parts + 1] = ("%d:%dx%d:%s"):format(
				win,
				api.nvim_win_get_width(win),
				api.nvim_win_get_height(win),
				key_of(win) or ""
			)
		end
	end
	table.sort(parts)
	return table.concat(parts, "|")
end

--- 对单个 tab 做一次"签名变化才 enforce"。
---@param tab integer
---@param force? boolean
---@return boolean changed
function M.sync(tab, force)
	if not api.nvim_tabpage_is_valid(tab) then
		return false
	end
	local before = layout_sig(tab)
	if not force and sig[tab] == before then
		return false
	end
	enforce(tab)
	sig[tab] = layout_sig(tab)
	return true
end

--- 对全部 tab 同步。
function M.sync_all(force)
	for _, tab in ipairs(api.nvim_list_tabpages()) do
		M.sync(tab, force)
	end
end

--- 把当前窗口的尺寸固化为该类窗口的会话级 override。
function M.size_here()
	local win = api.nvim_get_current_win()
	local key = key_of(win)
	local entry = spec.windows[key]
	if not entry or not entry.size then
		vim.notify(("当前窗口（%s）没有声明尺寸"):format(key ~= "" and key or vim.bo[api.nvim_win_get_buf(win)].buftype), vim.log.levels.WARN)
		return
	end
	local size = resolve(entry.size) or {}
	local ov = overrides()
	local cur = ov[key] or {}
	if size.width then
		cur.w = api.nvim_win_get_width(win)
	end
	if size.height then
		cur.h = api.nvim_win_get_height(win)
	end
	ov[key] = cur
	save_overrides(ov)
	sig = {}
	M.sync(api.nvim_win_get_tabpage(win), true)
	vim.notify(("已固化 %s 的尺寸：%s"):format(key, vim.inspect(cur)), vim.log.levels.INFO)
end

--- 清空会话级 override，所有声明窗口回到声明值。
function M.reset()
	vim.g.nav_size_override = nil
	sig = {}
	M.sync_all(true)
end

--- 注册 autocmd 与命令。由 feat.navigation.setup() 调用。
function M.setup()
	pcall(api.nvim_del_user_command, "NavSizeHere")
	api.nvim_create_user_command("NavSizeHere", function()
		M.size_here()
	end, { desc = "固化当前窗口尺寸（本次会话）" })

	pcall(api.nvim_del_user_command, "NavSizeReset")
	api.nvim_create_user_command("NavSizeReset", function()
		M.reset()
	end, { desc = "清空固化的窗口尺寸，回到声明值" })

	local group = api.nvim_create_augroup("NavLayoutGuard", { clear = true })

	--- 拓扑变化后统一同步（schedule 一次，合并同一批事件）。
	local function on_topology()
		vim.schedule(function()
			if vim.g.nav_layout_off then
				return
			end
			M.sync_all(false)
		end)
	end

	api.nvim_create_autocmd("WinClosed", {
		group = group,
		desc = "关窗后把声明窗口塞回期望尺寸",
		callback = on_topology,
	})

	api.nvim_create_autocmd({ "WinNew", "BufWinEnter", "TabEnter", "TabNew", "VimResized" }, {
		group = group,
		desc = "布局变化后同步期望尺寸",
		callback = on_topology,
	})

	M.sync_all(true)
end

return M
