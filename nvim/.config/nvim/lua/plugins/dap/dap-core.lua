-- dap-core：DAP 核心 + 适配器/扩展 + AI 工具（本地插件）
-- dap-ui 依赖本仓库；调试入口在 dap-ui 的 config 里统一初始化（dap_ext.dap_setup）。
return {
	dir = "~/neovim-plugins/dap-core.nvim",
	name = "dap-core",
	lazy = false,
	dependencies = {
		"jbyuki/one-small-step-for-vimkind",
	},
}
