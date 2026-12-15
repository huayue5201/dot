-- C# / netcoredbg
return {
	adapters = {
		netcoredbg = {
			type = "executable",
			command = "netcoredbg",
			args = { "--interpreter=vscode" },
		},
	},
	configurations = {
		cs = {
			{
				name = "C#: Current File",
				type = "netcoredbg",
				request = "launch",
				program = "${workspaceFolder}/bin/Debug/${workspaceFolderBasename}.dll",
				cwd = "${workspaceFolder}",
			},
		},
	},
}
