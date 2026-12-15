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
		},
	},
}
