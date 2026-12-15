-- Lua / osv（attach 到运行中的 Neovim）
return {
	adapters = {
		nlua = {
			type = "server",
			host = "127.0.0.1",
			port = 8086,
		},
	},
	configurations = {
		lua = {
			{
				name = "Lua: attach to Neovim",
				type = "nlua",
				request = "attach",
			},
		},
	},
}
