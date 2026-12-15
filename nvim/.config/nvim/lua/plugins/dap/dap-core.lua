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

		-- 适配器描述符由用户自己管理（插件不内置 adapter）
		require("dap_ext.adapters").install()

		-- 个人自定义语言配置（Lua/osv/EmmyLua）+ 常用语言配置
		local lua_lang = require("dap_ext.configs.lua")
		local general = require("dap_ext.configs.general")
		local configurations = {}
		if lua_lang.adapters then
			lua_lang.adapters(core)
		end
		for _, cfg in ipairs(lua_lang.configs()) do
			configurations[#configurations + 1] = cfg
		end
		for _, cfg in ipairs(general.configs) do
			configurations[#configurations + 1] = cfg
		end

		core.setup({
			configurations = configurations,
			path_mappings = {},
		})
		general.bind(core)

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
