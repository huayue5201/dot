-- dap-core：DAP 核心 + 适配器/扩展 + AI 工具（本地插件）
-- 配置全部是纯数据表：dap.adapters.<name> 与 dap.configurations.<filetype>，
-- 与 nvim-dap 一样的用法（filetype 即绑定键），不需要 register/bind 方法。
-- UI 相关配置见 dap-ui.lua。
return {
	dir = "~/neovim-plugins/dap-core.nvim",
	name = "dap-core",
	lazy = false,
	dependencies = {
		"jbyuki/one-small-step-for-vimkind",
	},
	config = function()
		local dap = require("dap-core")

		-- ── 适配器（和 nvim-dap 一样是普通表；command 可以是候选列表，自动选可用路径） ──
		local js_debug = vim.fn.expand(
			"~/.local/share/nvim/mason/packages/js-debug-adapter/js-debug/src/dapDebugServer.js"
		)
		local emmylua = vim.fn.executable("emmylua_dap") == 1 and "emmylua_dap"
			or vim.fn.expand("~/Downloads/bin/emmylua_dap")

		dap.adapters.debugpy = { type = "executable", command = { "python3", "python" }, args = { "-m", "debugpy.adapter" } }
		dap.adapters.delve = {
			type = "spawn_tcp",
			command = "dlv",
			args = { "dap", "--listen=127.0.0.1:{port}" },
			ready_pattern = "DAP server listening",
		}
		dap.adapters.codelldb = {
			type = "server",
			host = "127.0.0.1",
			port = "${port}",
			executable = { command = { "codelldb", "~/.local/share/nvim/mason/bin/codelldb" }, args = { "--port", "${port}" } },
			ready_timeout = 200,
			repl_context = "watch",
		}
		dap.adapters.lldb = {
			type = "executable",
			command = {
				"lldb-dap",
				"/Library/Developer/CommandLineTools/usr/bin/lldb-dap",
				"/opt/homebrew/opt/llvm/bin/lldb-dap",
				"/usr/local/opt/llvm/bin/lldb-dap",
			},
		}
		dap.adapters.netcoredbg = { type = "executable", command = "netcoredbg", args = { "--interpreter=vscode" } }
		dap.adapters["pwa-node"] = {
			type = "spawn_tcp",
			command = "node",
			args = { js_debug, "{port}", "127.0.0.1" },
			keep = { "type", "__pendingTargetId" },
		}
		-- osv：attach 到运行中的 Neovim
		dap.adapters.nlua = { type = "server", host = "127.0.0.1", port = 8086 }
		-- EmmyLua：独立 Lua 程序
		dap.adapters.emmylua = { type = "executable", command = emmylua }

		-- ── 启动配置（key 是 filetype） ──
		dap.configurations.lua = {
			{ name = "Lua: attach to Neovim", type = "nlua", request = "attach" },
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
		}
		dap.configurations.python = {
			{
				name = "Python: Current File",
				type = "debugpy",
				request = "launch",
				program = "${file}",
				cwd = "${workspaceFolder}",
				console = "internalConsole",
				justMyCode = true,
			},
		}
		dap.configurations.go = {
			{
				name = "Go: Current File",
				type = "delve",
				request = "launch",
				mode = "debug",
				program = "${file}",
				arguments = { allowNonTerminalInteractive = true },
			},
		}
		dap.configurations.rust = {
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
		}
		dap.configurations.c = {
			{
				name = "C: Current File",
				type = "lldb",
				request = "launch",
				program = "${fileDirname}/a.out",
				cwd = "${workspaceFolder}",
			},
		}
		dap.configurations.cpp = {
			{
				name = "C++: Current File",
				type = "lldb",
				request = "launch",
				program = "${fileDirname}/a.out",
				cwd = "${workspaceFolder}",
			},
		}
		dap.configurations.cs = {
			{
				name = "C#: Current File",
				type = "netcoredbg",
				request = "launch",
				program = "${workspaceFolder}/bin/Debug/${workspaceFolderBasename}.dll",
				cwd = "${workspaceFolder}",
			},
		}
		dap.configurations.javascript = {
			{
				name = "JavaScript: Current File",
				type = "pwa-node",
				request = "launch",
				program = "${file}",
				cwd = "${workspaceFolder}",
			},
		}
		dap.configurations.typescript = {
			{
				name = "TypeScript: Current File",
				type = "pwa-node",
				request = "launch",
				program = "${file}",
				cwd = "${workspaceFolder}",
			},
		}

		dap.setup({ path_mappings = {} })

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
