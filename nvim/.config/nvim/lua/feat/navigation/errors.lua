-- 错误行跳转：扫 buffer 得到错误行 -> 灌进 quickfix -> 按光标位置前后跳。
--
-- 用 quickfix 作为数据载体（可被 :copen 查看、被别的入口复用），但跳转不依赖 :cnext
-- 的内部索引（新开列表后索引为 0，:cnext 的起点与光标位置不一定一致）；改成自己按光标
-- 行找目标条目，再用 :cc 跳。
--
-- `.` 重复：Neovim 没有 repeat#set，用 g@l + operatorfunc 让一次跳转成为可重复的操作
-- （与旧实现一致）。
local M = {}

--- 匹配错误位置的正则（覆盖常见构建/测试输出的行首关键字）。
M.patterns = {
	"^%s*error%[[^%]]+%]:", -- Rust: error[E0425]:
	"^%s*error  TS%d+:", -- TypeScript/JavaScript
	"^%s*# ", -- Go
	"^%s*.*: error:",
	"^%s*warning:",
	"^%s*error:",
	"^%s*ERROR:",
	"^%s*panic",
	"FAILED",
	"failures:",
}

local TITLE_PREFIX = "nav-errors:"

local function cur_buf(bufnr)
	bufnr = bufnr or vim.api.nvim_get_current_buf()
	return bufnr == 0 and vim.api.nvim_get_current_buf() or bufnr
end

--- 当前 buffer 中所有错误行号（升序）。
---@param bufnr? integer
---@return integer[]
function M.get_lines(bufnr)
	bufnr = cur_buf(bufnr)
	local lines = vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)
	local out = {}
	for i, line in ipairs(lines) do
		for _, pattern in ipairs(M.patterns) do
			if line:find(pattern) then
				out[#out + 1] = i
				break
			end
		end
	end
	return out
end

--- 把错误行灌进 quickfix。返回条目数。
---@param bufnr? integer
---@return integer
function M.fill(bufnr)
	bufnr = cur_buf(bufnr)
	local lines = vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)
	local items = {}
	for i, line in ipairs(lines) do
		for _, pattern in ipairs(M.patterns) do
			if line:find(pattern) then
				items[#items + 1] = { bufnr = bufnr, lnum = i, text = line }
				break
			end
		end
	end
	vim.fn.setqflist({}, "r", {
		title = TITLE_PREFIX .. bufnr,
		items = items,
	})
	return #items
end

--- quickfix 里是否已经是这个 buffer 的错误列表。
---@param bufnr integer
---@return boolean
local function is_current(bufnr)
	return vim.fn.getqflist({ title = 1 }).title == TITLE_PREFIX .. bufnr
end

---@param bufnr integer
---@return table
local function ensure(bufnr)
	if not is_current(bufnr) then
		M.fill(bufnr)
	end
	local items = vim.fn.getqflist()
	-- 列表过期（buffer 内容变了）时重建
	for _, it in ipairs(items) do
		if it.bufnr ~= bufnr then
			M.fill(bufnr)
			return vim.fn.getqflist()
		end
	end
	return items
end

---@param direction "next"|"prev"
---@return integer? 1 基索引
local function target_index(direction)
	local buf = vim.api.nvim_get_current_buf()
	local items = ensure(buf)
	if #items == 0 then
		return nil
	end
	local line = vim.api.nvim_win_get_cursor(0)[1]
	if direction == "next" then
		for i, it in ipairs(items) do
			if it.lnum > line then
				return i
			end
		end
		return 1
	end
	for i = #items, 1, -1 do
		if items[i].lnum < line then
			return i
		end
	end
	return #items
end

---@param direction "next"|"prev"
local function step(direction)
	local idx = target_index(direction)
	if not idx then
		vim.notify("未找到错误位置", vim.log.levels.WARN)
		return
	end
	if not pcall(vim.cmd, ("cc %d"):format(idx)) then
		return
	end
	pcall(vim.cmd, "normal! zv") -- 展开折叠
end

--- 记录上一次跳转方向，供 . 重复。
local last_direction = nil

--- operatorfunc 回调：只有通过 g@l 触发时才有意义。
function M._repeat()
	if last_direction == "next" then
		step("next")
	elseif last_direction == "prev" then
		step("prev")
	end
end

---@param direction "next"|"prev"
local function repeatable(direction)
	last_direction = direction
	vim.o.operatorfunc = "v:lua.require'feat.navigation'._repeat_jump_callback"
	vim.api.nvim_feedkeys("g@l", "i", false)
end

function M.next()
	step("next")
end

function M.prev()
	step("prev")
end

function M.next_error_repeatable()
	repeatable("next")
end

function M.prev_error_repeatable()
	repeatable("prev")
end

-- 兼容旧接口名
M.next_error = M.next
M.prev_error = M.prev

return M
