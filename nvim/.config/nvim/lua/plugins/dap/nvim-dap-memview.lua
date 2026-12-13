-- https://github.com/rabrooks/nvim-dap-memview
-- 停止在断点时用 :DapMemView {expr} 看内存 hex dump，每次 stop 自动刷新并高亮变动的字节。
-- <leader>dm 光标下表达式 / <leader>dM 手动输入。窗口内：r 刷新 [] 翻页 <CR> 跟随指针 <BS> 回退 g 改表达式 q 关闭。

return {
	"rabrooks/nvim-dap-memview",
	dependencies = { "mfussenegger/nvim-dap" },
	config = function()
		require("dap-memview").setup({
			bytes_per_line = 16,
			count = 256,
			auto_refresh = true,
			window = {
				position = "botright",
				height = 18,
			},
		})

		vim.keymap.set("n", "<leader>dm", function()
			require("dap-memview").open(vim.fn.expand("<cexpr>"))
		end, { desc = "DAP: 内存视图（光标下表达式）" })

		vim.keymap.set("n", "<leader>dM", function()
			vim.ui.input({ prompt = "Memory expression: " }, function(input)
				if input and input ~= "" then
					require("dap-memview").open(input)
				end
			end)
		end, { desc = "DAP: 内存视图（手动输入）" })
	end,
}
