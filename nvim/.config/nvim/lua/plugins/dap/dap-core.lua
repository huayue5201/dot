-- dap-core：DAP 核心 + 适配器/扩展 + AI 工具（本地插件）
-- 配置只放 core 侧的东西：adapter、launch 配置、断点持久化、自定义调试协议（probe-rs）。
-- UI 相关配置见 dap-ui.lua。
return {
	dir = "~/neovim-plugins/dap-core.nvim",
	name = "dap-core",
	lazy = false,
	dependencies = {
		"jbyuki/one-small-step-for-vimkind",
	},
	config = function()
		local core = require("dap-core")

		-- 个人自定义语言配置（Lua/osv/EmmyLua）；通用语言由 dap-ui.defaults 按 filetype 自动生成
		local lua_lang = require("dap_ext.configs.lua")
		local configurations = {}
		if lua_lang.adapters then
			lua_lang.adapters(core)
		end
		for _, cfg in ipairs(lua_lang.configs()) do
			configurations[#configurations + 1] = cfg
		end

		core.setup({
			configurations = configurations,
			path_mappings = {},
		})

		-- 按项目持久化断点（~/.local/state/nvim/dap-core/breakpoints/<hash>.json）
		require("dap-ext.breakpoint_state").setup()
		-- probe-rs 适配器 + 芯片/SVD/ELF 解析 + RTT 流桥接
		require("dap_ext.probe_rs").setup()

		-- Lua 调试服务端（osv）：只在 lua 文件里映射
		require("dap_ext.ft_keys").map("<leader>rl", function()
			require("osv").launch({ port = 8086 })
		end, { filetypes = { "lua" }, desc = "[R]un [L]ua: 启动 osv（Lua 调试服务端）" })
	end,
}
