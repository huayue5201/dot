-- dap-ui：调试 UI（复刻 nvim-dap-view 的 winbar 面板、断点标记、行内值、hover、REPL 等）
-- 依赖 dap-core；命令 :DapCoreUI 由插件自动注册，键位在 dap_ext.dap_keys 中映射。
return {
	dir = "~/neovim-plugins/dap-ui.nvim",
	name = "dap-ui",
	lazy = false,
	dependencies = { "dap-core" },
	config = function()
		require("dap_ext.dap_setup").setup()
	end,
}
