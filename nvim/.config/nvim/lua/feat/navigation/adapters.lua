-- 第三方插件内部 API 的唯一入口。
--
-- 这里刻意集中所有"读别人内部模块"的代码：升级导致内部 API 变化时只改这一个文件，
-- 而不是散落在 spec / layout 里。每个函数都 pcall + 常量兜底，取不到就用安全的默认值。
local M = {}

--- overseer 底部任务列表的期望尺寸：直接问它自己的布局模块算。
---@return { width: integer, height: integer }
function M.overseer_list()
	local ok, size = pcall(function()
		local layout = require("overseer.layout")
		local opts = require("overseer.config").task_list
		return {
			width = layout.calculate_width(nil, opts),
			height = layout.calculate_height(nil, opts),
		}
	end)
	return ok and size or { width = 40, height = 10 }
end

--- 一 tab 一组终端，面板高度由 tab-terminal.nvim 决定。
function M.tab_terminal_panel()
	local ok, height = pcall(function()
		return require("tab_terminal").panel_size()
	end)
	return { height = ok and height or 12 }
end

--- 终端侧栏：贴在终端面板右侧的窄竖栏。
function M.tab_terminal_sidebar()
	local ok, width = pcall(function()
		return require("tab_terminal.sidebar").config.width
	end)
	return { width = ok and width or 10 }
end

function M.sqmeow_drawer()
	local ok, width = pcall(function()
		return require("sqmeow.config").get().ui.drawer.width
	end)
	return { width = ok and width or 42 }
end

function M.sqmeow_result()
	local ok, height = pcall(function()
		return require("sqmeow.config").get().ui.result.height
	end)
	return { height = ok and height or 16 }
end

return M
