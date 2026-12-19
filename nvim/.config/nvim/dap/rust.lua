-- Rust / codelldb
return {
	adapters = {
		codelldb = {
			type = "server",
			host = "127.0.0.1",
			port = "${port}",
			executable = {
				command = { "codelldb", "~/.local/share/nvim/mason/bin/codelldb" },
				args = { "--port", "${port}" },
			},
			ready_timeout = 200,
			repl_context = "watch",
		},
	},
	configurations = {
		rust = {
			{
				name = "Rust: Current File",
				type = "codelldb",
				request = "launch",
				program = function()
					return require("dap_ext.rust").program()
						or (vim.fn.getcwd() .. "/target/debug/" .. vim.fn.fnamemodify(vim.fn.getcwd(), ":t"))
				end,
				cwd = "${workspaceFolder}",
				terminal = "console",
				sourceLanguages = { "rust" },
			},
			{
				name = "Rust: Attach to PID",
				type = "codelldb",
				request = "attach",
				pid = function()
					return require("dap-core.attach").pid("Rust process PID: ")
				end,
				cwd = "${workspaceFolder}",
				sourceLanguages = { "rust" },
			},
		},
	},
}
