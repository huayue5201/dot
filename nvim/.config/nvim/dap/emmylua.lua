-- Lua / EmmyLua 独立调试器
local emmylua = vim.fn.executable("emmylua_dap") == 1 and "emmylua_dap"
	or vim.fn.expand("~/Downloads/bin/emmylua_dap")

return {
	adapters = {
		emmylua = {
			type = "executable",
			command = emmylua,
		},
	},
	configurations = {
		lua = {
			{
				name = "Lua: EmmyLua Debug",
				type = "emmylua",
				request = "launch",
				host = "localhost",
				port = 9966,
				sourcePaths = { "${workspaceFolder}" },
				ext = { ".lua", ".lua.txt", ".lua.bytes" },
				ideConnectDebugger = true,
			},
		},
	},
}
