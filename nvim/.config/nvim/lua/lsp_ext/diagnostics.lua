-- lua/lsp_ext/diagnostics.lua
---@brief 诊断 UI 配置（图标 / 虚拟文本 / 浮动窗 / 下划线 / 排序）
---@diagnostic disable: assign-type-mismatch, missing-fields
local icons = require("lsp_ext.icons")
local M = {}

local severity_icon = {
	[vim.diagnostic.severity.ERROR] = icons.ERROR,
	[vim.diagnostic.severity.WARN] = icons.WARN,
	[vim.diagnostic.severity.INFO] = icons.INFO,
	[vim.diagnostic.severity.HINT] = icons.HINT,
}

function M.setup()
	vim.diagnostic.config({
		-- 行内提示走 Neovim 内置 virtual_text（不再用 tiny-inline-diagnostic）
		virtual_text = {
			spacing = 2,
			source = "if_many", -- 多来源时才显示 LSP 名，减少噪音
			-- 光标所在行改由 virtual_lines 整块展开，这里跳过，避免同一行两份
			current_line = false,
			format = function(diagnostic)
				local icon = severity_icon[diagnostic.severity] or icons.INFO
				return string.format("%s%s", icon, diagnostic.message)
			end,
		},
		-- 只有光标停在有诊断的行时，才把该行诊断展开成整块虚拟行（多行消息不截断）。
		-- 内置实现按 CursorHold 更新（'updatetime'=300ms），离开该行后恢复行内文本。
		virtual_lines = {
			current_line = true,
			source = "if_many",
			format = function(diagnostic)
				local icon = severity_icon[diagnostic.severity] or icons.INFO
				return string.format("%s%s", icon, diagnostic.message)
			end,
		},
		-- 浮动窗口（:lua vim.diagnostic.open_float() / <leader>e 等触发）
		float = {
			border = "rounded", -- 圆角边框，配色跟随当前主题
			source = "always", -- 显示来源（LSP 名称）
			header = "", -- 不显示标题栏
			prefix = "", -- 消息前缀留空（默认是 "● "）
			focusable = false, -- 窗口不可聚焦，避免抢走光标
		},
		-- 行号左侧的符号与高亮
		signs = {
			text = { -- 每个严重级别对应的图标
				[vim.diagnostic.severity.ERROR] = icons.ERROR,
				[vim.diagnostic.severity.WARN] = icons.WARN,
				[vim.diagnostic.severity.HINT] = icons.HINT,
				[vim.diagnostic.severity.INFO] = icons.INFO,
			},
			numhl = { -- 按严重级别给行号上高亮色
				[vim.diagnostic.severity.ERROR] = "ErrorMsg",
				[vim.diagnostic.severity.WARN] = "WarningMsg",
			},
		},
		underline = true, -- 用下划线标出问题代码段
		update_in_insert = false, -- 插入模式不实时刷新，减少红绘（离开插入时更新）
		severity_sort = true, -- 同一行/同一窗口内按严重级别排序（错误优先）
	})
	vim.lsp.log.set_level(4) -- 日志等级：4=WARN 及以上，只记录警告/错误，避免日志膨胀
end

return M
