-- 多光标：Neovim 内置 multicursor（:h multicursor），非插件。
--
-- 原先散在两处：
--   * lua/boot/keymaps.lua     —— <Esc> 清除光标（它同时关掉搜索高亮，仍留在那边）
--   * after/plugin/multicursor.lua —— <leader>oc 文本对齐
-- 现在统一收纳到这里，由 init.lua 在 boot.keymaps 之后 require。
--
-- 键位避让：<A-=> 已被 nvim-treesitter-textobjects 的参数交换占用，
-- 所以「跟随模式」改用 <M-s>（sync，语义：所有光标同步移动）。
-- copilot 的 <A-a>/<A-w> 只在插入模式，和这里的普通/可视模式不冲突。

local M = {}

local ns = vim.api.nvim_create_namespace("nvim.multicursor")

--- 当前词/选区的字面量搜索模式（\V 之下只需转义反斜杠，\< \> 仍生效）
---@param text string
---@param word? boolean
---@return string
local function search_pattern(text, word)
	local escaped = vim.fn.escape(text, "\\")
	if word then
		return "\\V\\<" .. escaped .. "\\>"
	end
	return "\\V" .. escaped
end

--- 清除本 buffer 的所有多余光标（<Esc> 的清理由 boot.keymaps 负责）
function M.clear()
	vim.api.nvim_buf_clear_namespace(0, ns, 0, -1)
	vim.api.nvim_exec_autocmds("User", { pattern = "MulticursorChanged" })
end

--- 在当前位置放一个光标，再让它执行一次移动；带 count 时重复放置
--- 用 API 放 extmark（= 加光标）而不是 1Q，避免依赖 feedkeys 的异步队列
---@param opts { movement: string, count?: integer }
local function add_cursor_and_move(opts)
	vim.cmd("normal! 2q=") -- 强制关掉跟随模式，否则新光标会跟着一起移动
	local count = math.max(opts.count or vim.v.count1, 1)
	for _ = 1, count do
		local pos = vim.api.nvim_win_get_cursor(0)
		vim.api.nvim_buf_set_extmark(0, ns, pos[1] - 1, pos[2], {})
		vim.cmd("normal! " .. opts.movement)
	end
end

--- 光标放到「当前词」或「可视选区」的所有出现处
---@param opts? { visual_mode?: boolean }
local function select_all(opts)
	opts = opts or {}
	local pos = vim.api.nvim_win_get_cursor(0)
	if opts.visual_mode then
		local selection = vim.fn.getregion(vim.fn.getpos("v"), vim.fn.getpos("."))
		vim.fn.setreg("/", "\\V" .. table.concat(selection, "\\n"))
		vim.cmd("normal! \27") -- 退出可视模式，否则 zq 只会作用于选区
	else
		vim.fn.setreg("/", search_pattern(vim.fn.expand("<cword>"), true))
	end
	vim.cmd("normal! zqgn") -- 在「上一次搜索模式」的每个匹配处放光标
	vim.api.nvim_win_set_cursor(0, pos)
end

--- 放一个光标并跳到下一个/上一个匹配（首次按下时先设定搜索模式）
---@param opts { forward_search?: boolean, visual_mode?: boolean, force?: boolean }
local function search(opts)
	local next_move = opts.forward_search and "n" or "N"
	local count = vim.v.count1
	local has_cursor = #vim.api.nvim_buf_get_extmarks(0, ns, 0, -1) > 0

	-- 可视模式：先记下选区文本 / 起点，并立刻离开可视模式（否则 normal! 会在选区上执行）
	local selection
	if opts.visual_mode then
		selection = table.concat(vim.fn.getregion(vim.fn.getpos("v"), vim.fn.getpos(".")), "\\n")
		local start = vim.fn.getpos("v")
		vim.cmd("normal! \27")
		vim.api.nvim_win_set_cursor(0, { start[2], start[3] - 1 })
	end

	-- 已经在多光标会话里：只追加一个光标，沿用当前搜索模式
	if has_cursor and not opts.force then
		add_cursor_and_move({ movement = next_move, count = count })
		return
	end

	if selection then
		vim.fn.setreg("/", "\\V" .. selection)
	else
		vim.fn.setreg("/", search_pattern(vim.fn.expand("<cword>"), true))
		vim.cmd("normal! wb") -- 回到词首
	end

	add_cursor_and_move({ movement = next_move, count = count })
end

--- 按行内列位对齐多个光标下的文本（列宽按最宽的那一组补齐）
local function align_cursors()
	local buf = vim.api.nvim_get_current_buf()
	local ext_cursors = vim.api.nvim_buf_get_extmarks(buf, ns, 0, -1, {})
	if #ext_cursors == 0 then
		return
	end

	local pcursor = vim.pos.cursor()
	local nlines = vim.api.nvim_buf_line_count(buf)
	local cursors = vim.iter(ext_cursors)
		:filter(function(m)
			return m[2] < nlines
		end)
		:map(function(m)
			return vim.pos.extmark(buf, m[2], m[3])
		end)
		:totable()
	cursors[#cursors + 1] = pcursor
	cursors = vim.iter(cursors)
		:unique(function(p)
			return ("%d:%d"):format(p.row, p.col)
		end)
		:totable()

	-- 按行分组，并统计每行最多的光标数
	local groups = {} ---@type table<integer, integer[]>
	local max_group_count = 0
	for _, pos in ipairs(cursors) do
		local cols = groups[pos.row] or {}
		groups[pos.row] = cols
		cols[#cols + 1] = pos.col
		max_group_count = math.max(max_group_count, #cols)
	end

	for _, cols in pairs(groups) do
		table.sort(cols)
	end

	local target_cols = {} ---@type integer[]
	for i = 1, max_group_count do
		local max_gap = 0
		for _, cols in pairs(groups) do
			if cols[i] then
				max_gap = math.max(max_gap, cols[i] - (cols[i - 1] or 0))
			end
		end
		target_cols[i] = (target_cols[i - 1] or 0) + max_gap
	end

	for row, cols in pairs(groups) do
		for i = #cols, 1, -1 do
			local prev_target = i > 1 and target_cols[i - 1] or 0
			local prev_col = i > 1 and cols[i - 1] or 0
			local spaces = (target_cols[i] - prev_target) - (cols[i] - prev_col)
			if spaces > 0 then
				vim.api.nvim_buf_set_text(buf, row, cols[i], row, cols[i], { string.rep(" ", spaces) })
			end
		end
	end

	local cols = groups[pcursor.row]
	for i, col in ipairs(cols) do
		if col == pcursor.col then
			vim.api.nvim_win_set_cursor(0, { pcursor.row + 1, target_cols[i] })
			break
		end
	end
end

function M.setup()
	-- 清除
	vim.keymap.set("n", "<M-i>", M.clear, { noremap = true, desc = "Multicursor: 清除所有光标" })

	-- 放置光标并上下移动（<Esc>/<M-i> 之外的常用入口）
	vim.keymap.set("n", "<M-j>", function()
		add_cursor_and_move({ movement = "j", count = vim.v.count1 })
	end, { noremap = true, desc = "Multicursor: 放光标并下移" })

	vim.keymap.set("n", "<M-k>", function()
		add_cursor_and_move({ movement = "k", count = vim.v.count1 })
	end, { noremap = true, desc = "Multicursor: 放光标并上移" })

	-- 全选当前词 / 选区的所有出现处
	vim.keymap.set("n", "<M-a>", function()
		select_all()
	end, { noremap = true, desc = "Multicursor: 当前词的所有出现处" })

	vim.keymap.set("x", "<M-a>", function()
		select_all({ visual_mode = true })
	end, { noremap = true, desc = "Multicursor: 选区的所有出现处" })

	-- 设搜索模式 + 放光标 + 跳到下/上一个匹配
	vim.keymap.set("n", "<M-n>", function()
		search({ forward_search = true })
	end, { noremap = true, desc = "Multicursor: 当前词 → 下一个匹配" })

	vim.keymap.set("x", "<M-n>", function()
		search({ forward_search = true, visual_mode = true })
	end, { noremap = true, desc = "Multicursor: 选区 → 下一个匹配" })

	vim.keymap.set("n", "<M-S-n>", function()
		search({ forward_search = false })
	end, { noremap = true, desc = "Multicursor: 当前词 → 上一个匹配" })

	vim.keymap.set("x", "<M-S-n>", function()
		search({ forward_search = false, visual_mode = true })
	end, { noremap = true, desc = "Multicursor: 选区 → 上一个匹配" })

	-- 强制重置搜索模式（不再沿用上一次的 pattern）
	vim.keymap.set("n", "<M-C-n>", function()
		search({ forward_search = true, force = true })
	end, { noremap = true, desc = "Multicursor: 重置模式 → 下一个匹配" })

	vim.keymap.set("x", "<M-C-n>", function()
		search({ forward_search = true, visual_mode = true, force = true })
	end, { noremap = true, desc = "Multicursor: 重置模式（选区）→ 下一个匹配" })

	vim.keymap.set("n", "<M-C-S-n>", function()
		search({ forward_search = false, force = true })
	end, { noremap = true, desc = "Multicursor: 重置模式 → 上一个匹配" })

	vim.keymap.set("x", "<M-C-S-n>", function()
		search({ forward_search = false, visual_mode = true, force = true })
	end, { noremap = true, desc = "Multicursor: 重置模式（选区）→ 上一个匹配" })

	-- 跟随模式：所有光标同步移动（原生 q=；1q= 开 / 2q= 关）
	-- 不用 <M-=>：已被 treesitter 参数交换占用
	vim.keymap.set("n", "<M-s>", "q=", { noremap = true, desc = "Multicursor: 跟随模式（同步移动）切换" })

	-- 回到上一个光标并删掉它（]C 跳下一个，Q 删当前）
	vim.keymap.set("n", "<M-m>", "[CQ", { noremap = true, desc = "Multicursor: 上一个光标并删除" })

	-- 多光标下的文本对齐（原 after/plugin/multicursor.lua）
	vim.keymap.set("n", "<leader>oc", align_cursors, { desc = "Multicursor: 文本对齐" })
end

return M
