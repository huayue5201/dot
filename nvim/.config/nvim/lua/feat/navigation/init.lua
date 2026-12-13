-- 导航/窗口：一份声明表（spec）+ 三个执行器（apply 应用、layout 尺寸、jump 改道）
-- 外加两个动作模块（close 关窗、errors 错误跳转）。
--
-- 对外接口：setup()、smart_close(win)、next_error()/prev_error()。
local M = {}

local spec = require("feat.navigation.spec")
local apply = require("feat.navigation.apply")
local layout = require("feat.navigation.layout")
local jump = require("feat.navigation.jump")
local close = require("feat.navigation.close")
local errors = require("feat.navigation.errors")

--- 声明表（供外部/测试读取）。
M.windows = spec.windows

--- 智能关窗：按 spec 里该 buffer 的 q 动作关，未声明的走 fallback。
---@param win? integer
function M.smart_close(win)
	close.smart_close(win)
end

-- 兼容旧接口
M.next_error = errors.next
M.prev_error = errors.prev
M.next_error_repeatable = errors.next_error_repeatable
M.prev_error_repeatable = errors.prev_error_repeatable
M._repeat_jump_callback = errors._repeat
M.error_patterns = errors.patterns
M.get_error_lines = errors.get_lines

--- 注册 autocmd 与命令。由 init.lua 调用。
function M.setup()
	vim.api.nvim_create_autocmd({ "FileType", "BufEnter" }, {
		group = vim.api.nvim_create_augroup("NavApplySpec", { clear = true }),
		desc = "按声明表应用 buffer 选项与快捷键",
		callback = apply.buffer,
	})

	layout.setup()
	jump.setup()
end

return M
