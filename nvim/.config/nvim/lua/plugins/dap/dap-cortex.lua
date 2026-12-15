-- dap-cortex：嵌入式 Cortex-M 调试（DAP ↔ GDB/MI2 适配器 + SVD 外设视图 + SWO）
-- 依赖 dap-core 与 dap-ui；命令 :DapCortex launch/attach/stop/peripherals/swo/info
return {
	dir = "~/neovim-plugins/dap-cortex.nvim",
	name = "dap-cortex",
	lazy = false,
	dependencies = { "dap-core", "dap-ui" },
	config = function()
		require("dap-cortex").setup({})

		-- C/C++ 里 <leader>dC 启动 Cortex 调试（项目配置放 .nvim/cortex.lua）
		require("dap-ui.keymaps").apply({
			defaults = false,
			mappings = {
				["<leader>dC"] = {
					fn = function()
						require("dap-cortex").launch()
					end,
					filetypes = { "c", "cpp" },
					desc = "[D]ap [C]ortex: 启动嵌入式调试",
				},
			},
		})
	end,
}
