-- feat.navigation 的行为测试
--
--   nvim --headless -u NONE -l tests/navigation.lua
--
-- 覆盖：
--   * spec 应用：buffer 选项、键位只映射一次
--   * layout：声明尺寸在布局变化后回位；:NavSizeHere 的 override 生效并可清除
--   * close：多窗口时关掉目标窗口；有声明 q 动作时按动作关
--   * errors：错误行灌进 quickfix，]d 用 :cnext 跳
--   * jump：状态窗口（winfixbuf）里 to_editor 把焦点挪回编辑区
--
-- 退出码：有失败 1，全通过 0。

vim.opt.rtp:prepend(vim.fn.getcwd())
vim.cmd("filetype on")
vim.o.hidden = true

local fails = {}
local function check(cond, msg)
	if not cond then
		fails[#fails + 1] = msg
	end
end

local api = vim.api

local function fresh_buf(ft)
	local buf = api.nvim_create_buf(true, false)
	if ft then
		vim.bo[buf].filetype = ft
	end
	return buf
end

-- ===== spec / apply =====
local apply = require("feat.navigation.apply")
local spec = require("feat.navigation.spec")

do
	local buf = fresh_buf("neotest-output")
	api.nvim_set_current_buf(buf)
	apply.buffer({ buf = buf })
	check(vim.bo[buf].buflisted == false, "apply: neotest-output 应设 buflisted=false")
	check(vim.fn.maparg("q", "n", false, true).buffer == 1, "apply: q 应映射到 buffer")
	check(vim.wo[0].winfixbuf == true, "apply: neotest-output 应设 winfixbuf")
	vim.wo[0].winfixbuf = false
	check(vim.fn.maparg("]d", "n", false, true).buffer == 1, "apply: ]d 应映射到 buffer")
	local before = vim.fn.maparg("q", "n", false, true).desc
	apply._reset(buf)
	apply.buffer({ buf = buf })
	check(vim.fn.maparg("q", "n", false, true).desc == before, "apply: 重复调用不改变映射")
	vim.wo[0].winfixbuf = false
end

-- ===== layout =====
local layout = require("feat.navigation.layout")

do
	-- 两个竖直 split：一个声明窗口（sqmeow-drawer 宽 42），一个弹性窗口
	vim.cmd("only")
	local editor = fresh_buf()
	api.nvim_set_current_buf(editor)

	local drawer = fresh_buf("sqmeow-drawer")
	vim.cmd("vsplit")
	api.nvim_set_current_buf(drawer)

	local win = api.nvim_get_current_win()
	api.nvim_win_set_width(win, 20)

	vim.cmd("wincmd p") -- 回到编辑窗口，模拟布局变化后从别的窗口触发
	layout.sync(api.nvim_get_current_tabpage(), true)

	check(api.nvim_win_get_width(win) == 42, ("layout: 声明宽度应回到 42，实际 %d"):format(api.nvim_win_get_width(win)))

	-- 手动调宽 -> 没有显式固化时，下一次强制同步回到声明值
	api.nvim_win_set_width(win, 30)
	layout.sync(api.nvim_get_current_tabpage(), true)
	check(api.nvim_win_get_width(win) == 42, "layout: 未固化时回到声明值")

	-- :NavSizeHere 固化
	api.nvim_set_current_win(win)
	api.nvim_win_set_width(win, 30)
	layout.size_here()
	api.nvim_win_set_width(win, 25)
	layout.sync(api.nvim_get_current_tabpage(), true)
	check(api.nvim_win_get_width(win) == 30, ("layout: 固化后应回到 30，实际 %d"):format(api.nvim_win_get_width(win)))

	layout.reset()
	layout.sync(api.nvim_get_current_tabpage(), true)
	check(api.nvim_win_get_width(win) == 42, "layout: reset 后回到声明值")
end

-- ===== close =====
local close = require("feat.navigation.close")

do
	vim.cmd("only")
	local a = fresh_buf()
	local b = fresh_buf()
	api.nvim_set_current_buf(a)
	vim.cmd("vsplit")
	api.nvim_set_current_buf(b)
	local win = api.nvim_get_current_win()
	close._reset()
	close.smart_close(win)
	check(not api.nvim_win_is_valid(win), "close: 多窗口时应关掉目标窗口")
	check(#api.nvim_tabpage_list_wins(0) == 1, "close: 应只剩一个窗口")
	vim.cmd("only")
end

-- 按目录批量关窗 / 关其它窗口：都跳过状态窗口（winfixbuf）、无名与非常规 buffer
do
	vim.cmd("only")
	local function named(buf, path)
		api.nvim_buf_set_name(buf, path)
		return buf
	end

	local here = named(fresh_buf(), "/tmp/nav-a/one.txt")
	local same = named(fresh_buf(), "/tmp/nav-a/two.txt")
	local other = named(fresh_buf(), "/tmp/nav-b/three.txt")
	local panel = fresh_buf("neotest-output") -- 状态窗口，不应被批量关
	local unnamed = fresh_buf()

	api.nvim_set_current_buf(here)
	for _, b in ipairs({ same, other, panel, unnamed }) do
		vim.cmd("vsplit")
		api.nvim_set_current_buf(b)
	end
	-- 回到显示 here 的窗口（不能 wincmd t + set_current_buf：会把最后一个窗口的
	-- unnamed buffer 顶掉，测试就测不到它了）
	local cur = vim.fn.bufwinid(here)
	api.nvim_set_current_win(cur)
	local panel_win = vim.fn.bufwinid(panel)
	local unnamed_win = vim.fn.bufwinid(unnamed)

	close._reset()
	local n = close.close_outside_dir()
	check(n == 1, ("close: close_outside_dir 应关 1 个，实际 %d"):format(n))
	check(vim.fn.bufwinid(other) == -1, "close: 其它目录的窗口应被关掉")
	check(vim.fn.bufwinid(same) ~= -1 and vim.fn.bufwinid(here) ~= -1, "close: 同目录窗口应保留")
	check(api.nvim_win_is_valid(panel_win), "close: 状态窗口不应被关")
	check(api.nvim_win_is_valid(unnamed_win), "close: 无名 buffer 窗口不应被关")
	check(api.nvim_win_is_valid(cur), "close: 当前窗口不应被关")

	close._reset()
	local m = close.close_others()
	check(m == 1, ("close: close_others 应关 1 个同目录窗口，实际 %d"):format(m))
	check(vim.fn.bufwinid(same) == -1, "close: close_others 应关掉同目录窗口")
	check(api.nvim_win_is_valid(panel_win) and api.nvim_win_is_valid(unnamed_win), "close: close_others 保留状态窗口")
	vim.cmd("only")
end

-- ===== errors =====
local errors = require("feat.navigation.errors")

do
	vim.cmd("only")
	local buf = fresh_buf()
	api.nvim_buf_set_lines(buf, 0, -1, false, {
		"compiling",
		"error: first",
		"ok",
		"error[E0425]: second",
	})
	api.nvim_set_current_buf(buf)
	api.nvim_win_set_cursor(0, { 1, 0 })

	local n = errors.fill(buf)
	check(n == 2, ("errors: 应识别 2 行，实际 %d"):format(n))
	check(vim.fn.getqflist({ size = 1 }).size == 2, "errors: quickfix 应有 2 条")

	errors.next()
	check(api.nvim_win_get_cursor(0)[1] == 2, "errors: next 应跳到第 2 行")
	errors.next()
	check(api.nvim_win_get_cursor(0)[1] == 4, "errors: next 应跳到第 4 行")
	errors.prev()
	check(api.nvim_win_get_cursor(0)[1] == 2, "errors: prev 应回到第 2 行")
end

-- ===== jump =====
local jump = require("feat.navigation.jump")

do
	vim.cmd("only")
	local editor = fresh_buf()
	api.nvim_set_current_buf(editor)
	local editor_win = api.nvim_get_current_win()

	local state = fresh_buf("sqmeow-drawer")
	vim.cmd("vsplit")
	api.nvim_set_current_buf(state)
	local state_win = api.nvim_get_current_win()

	-- 触发一次 WinEnter 让 last_editor 记住编辑窗口
	api.nvim_set_current_win(editor_win)
	api.nvim_set_current_win(state_win)

	check(jump.is_state_window(state_win), "jump: sqmeow-drawer 应视为状态窗口")
	check(not jump.is_state_window(editor_win), "jump: 普通编辑窗口不应视为状态窗口")

	local redirected = jump.to_editor(true)
	check(redirected, "jump: to_editor 应改道")
	check(api.nvim_get_current_win() == editor_win, "jump: 焦点应回到编辑窗口")

	jump._teardown()
	vim.cmd("only")
end

if #fails > 0 then
	for _, f in ipairs(fails) do
		io.stderr:write("FAIL: " .. f .. "\n")
	end
	io.stderr:write(("%d failure(s)\n"):format(#fails))
	os.exit(1)
end

print("navigation: all checks passed")
