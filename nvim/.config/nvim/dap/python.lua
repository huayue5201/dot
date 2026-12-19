-- Python / debugpy
return {
	adapters = {
		debugpy = {
			type = "executable",
			command = { "python3", "python" },
			args = { "-m", "debugpy.adapter" },
		},
	},
	configurations = {
		python = {
			{
				name = "Python: Current File",
				type = "debugpy",
				request = "launch",
				program = "${file}",
				cwd = "${workspaceFolder}",
				console = "internalConsole",
				justMyCode = true,
			},
			{
				name = "Python: Attach to debugpy",
				type = "debugpy",
				request = "attach",
				connect = function()
					local a = require("dap-core.attach")
					return {
						host = a.host("debugpy host: ", "127.0.0.1"),
						port = a.port("debugpy port: ", "5678"),
					}
				end,
				cwd = "${workspaceFolder}",
				justMyCode = true,
			},
		},
	},
}
