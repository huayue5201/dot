-- dap-core：DAP 核心 + 适配器/扩展 + AI 工具（本地插件）
-- 配置全部是纯数据表：dap.adapters.<name> 与 dap.configurations.<filetype>，
-- 与 nvim-dap 一样的用法（filetype 即绑定键），不需要 register/bind 方法。
-- UI 相关配置见 dap-ui.lua。
return {
	dir = "~/neovim-plugins/dap-core.nvim",
	name = "dap-core",
	lazy = false,
	dependencies = {
		"jbyuki/one-small-step-for-vimkind",
	},
	config = function()
		local dap = require("dap-core")

		-- 适配器与启动配置在配置根目录的 dap/<name>.lua（类似 lsp/，一个适配器一个文件）
		require("dap-ext.adapters_dir").load()

		dap.setup({ path_mappings = {} })

		-- 断点按项目自动持久化由 dap-core 默认启用（~/.local/state/nvim/dap-core/breakpoints/<hash>.json）。
		-- probe-rs 适配器 + 芯片/SVD/ELF 解析 + RTT 流桥接
		require("dap_ext.probe_rs").setup()

		-- Lua 调试服务端（osv）：只在 lua 文件里映射
		require("dap-ui.keymaps").apply({
			defaults = false,
			mappings = {
				["<leader>rl"] = {
					fn = function()
						require("osv").launch({ port = 8086 })
					end,
					filetypes = { "lua" },
					desc = "[R]un [L]ua: 启动 osv（Lua 调试服务端）",
				},
			},
		})
	end,
}
