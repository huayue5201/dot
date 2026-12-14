-- dap-core：DAP 核心 + UI + 扩展（本地插件，替代 nvim-dap 系列）
-- 依赖 one-small-step-for-vimkind 仅用于 Lua 调试（osv）；其余功能不依赖任何调试插件。
return {
	dir = "~/neovim-plugins/dap-core.nvim",
	name = "dap-core",
	lazy = false,
	dependencies = {
		"jbyuki/one-small-step-for-vimkind",
	},
	config = function()
		require("dap_ext.dap_setup").setup()
	end,
}
