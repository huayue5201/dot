-- https://github.com/error311/wayfinder.nvim
-- 围绕当前符号/文件的关联代码探索：定义、引用、调用者、测试、最近提交。
-- 不是通用搜索，替代「跳过去、grep、跳回来」的来回操作；Trail 可把探索路径持久化。
--
-- 键位放在 <leader>s（符号 / 查询）下：w = Wayfinder。
-- 窗口前缀 <leader>w 已被 nvim-window-picker 占用，不复用。

return {
	"error311/wayfinder.nvim",
	config = function()
		vim.keymap.set("n", "<leader>sw", "<Plug>(WayfinderOpen)", {
			silent = true,
			desc = "Wayfinder：符号/引用/调用/测试探索",
		})
	end,
}
