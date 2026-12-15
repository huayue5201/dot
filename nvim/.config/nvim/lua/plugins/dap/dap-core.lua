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

		-- ── 适配器（纯表；少数需要探测路径的保留 transport/prepare 函数作为逃生口） ──
		for name, def in pairs(require("dap_ext.adapters")) do
			dap.adapters[name] = def
		end

		local emmylua_bin = "emmylua_dap"
		if vim.fn.executable("emmylua_dap") ~= 1 then
			emmylua_bin = vim.fn.expand("~/Downloads/bin/emmylua_dap")
		end

		-- osv：attach 到运行中的 Neovim
		dap.adapters.nlua = {
			type = "server",
			host = "127.0.0.1",
			port = 8086,
			schema = {
				attach = {
					type = "object",
					properties = {
						host = { type = "string", default = "127.0.0.1" },
						port = { type = "integer", default = 8086 },
					},
				},
			},
		}

		-- EmmyLua：独立 Lua 程序
		dap.adapters.emmylua = {
			type = "executable",
			command = emmylua_bin,
			args = {},
			schema = {
				launch = {
					type = "object",
					properties = {
						host = { type = "string", default = "localhost" },
						port = { type = "integer", default = 9966 },
						sourcePaths = { type = "array", items = { type = "string" } },
						ext = { type = "array", items = { type = "string" } },
					},
				},
				attach = {
					type = "object",
					properties = {
						host = { type = "string", default = "localhost" },
						port = { type = "integer", default = 9966 },
						sourcePaths = { type = "array", items = { type = "string" } },
					},
				},
			},
		}

		-- ── 启动配置（纯表：key 是 filetype，值是该类型下的配置列表） ──
		dap.configurations.lua = {
			{ name = "Lua: attach 到运行中的 Neovim", type = "nlua", request = "attach" },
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
			},
		}

		dap.configurations.rust = {
			{
				name = "Rust: Current File",
				type = "codelldb",
				request = "launch",
				program = "${workspaceFolder}/target/debug/${workspaceFolderBasename}",
				cwd = "${workspaceFolder}",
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
