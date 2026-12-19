-- C / C++ / lldb-dap
return {
	adapters = {
		lldb = {
			type = "executable",
			command = {
				"lldb-dap",
				"/Library/Developer/CommandLineTools/usr/bin/lldb-dap",
				"/opt/homebrew/opt/llvm/bin/lldb-dap",
				"/usr/local/opt/llvm/bin/lldb-dap",
			},
		},
	},
	configurations = {
		c = {
			{
				name = "C: Current File",
				type = "lldb",
				request = "launch",
				program = "${fileDirname}/a.out",
				cwd = "${workspaceFolder}",
			},
			{
				name = "C: Attach to PID",
				type = "lldb",
				request = "attach",
				pid = function()
					return require("dap-core.attach").pid("C process PID: ")
				end,
				cwd = "${workspaceFolder}",
			},
		},
		cpp = {
			{
				name = "C++: Current File",
				type = "lldb",
				request = "launch",
				program = "${fileDirname}/a.out",
				cwd = "${workspaceFolder}",
			},
			{
				name = "C++: Attach to PID",
				type = "lldb",
				request = "attach",
				pid = function()
					return require("dap-core.attach").pid("C++ process PID: ")
				end,
				cwd = "${workspaceFolder}",
			},
		},
	},
}
