-- Go / delve
return {
	adapters = {
		delve = {
			type = "spawn_tcp",
			command = "dlv",
			args = { "dap", "--listen=127.0.0.1:{port}" },
			ready_pattern = "DAP server listening",
		},
	},
	configurations = {
		go = {
			{
				name = "Go: Current File",
				type = "delve",
				request = "launch",
				mode = "debug",
				program = "${file}",
				arguments = { allowNonTerminalInteractive = true },
			},
		},
	},
}
