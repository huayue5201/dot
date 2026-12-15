-- lua/dap_ext/dap_setup.lua
-- dap-core / dap-ui / dap-ext 的总配置入口（替代旧的 nvim-dap 系列插件）
local M = {}

local function register_adapters(core)
	-- 内建描述符（debugpy/delve/lldb/codelldb/netcoredbg/jdtls/js）由 core.setup 自动安装。

	-- Lua：osv（one-small-step-for-vimkind）走 TCP attach
	core.register_adapter({
		type = "nlua",
		transport = function(config)
			return {
				kind = "tcp",
				host = (config and config.host) or "127.0.0.1",
				port = (config and config.port) or 8086,
			}
		end,
		schema = {
			attach = {
				type = "object",
				properties = {
					host = { type = "string", default = "127.0.0.1" },
					port = { type = "integer", default = 8086 },
				},
			},
		},
	})

	-- EmmyLua：独立 Lua 程序的调试器（配合 emmy_core）
	local emmylua_bin = "emmylua_dap"
	if vim.fn.executable("emmylua_dap") ~= 1 then
		emmylua_bin = vim.fn.expand("~/Downloads/bin/emmylua_dap")
	end
	core.register_adapter({
		type = "emmylua",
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
		prepare = function(config)
			-- 启动目录在 setup 时求值会写死，之后 :cd 到别的项目会解析错源码路径
			if config.sourcePaths == nil then
				config.sourcePaths = { vim.fn.getcwd() }
			end
			return config
		end,
	})
end

local function build_configs()
	local recipes = require("dap-ext.recipes")
	local ws = "${workspaceFolder}"

	local configs = {
		-- Lua
		{ name = "Lua: attach 到运行中的 Neovim", type = "nlua", request = "attach" },
		{
			name = "Lua: EmmyLua Debug",
			type = "emmylua",
			request = "launch",
			host = "localhost",
			port = 9966,
			ext = { ".lua", ".lua.txt", ".lua.bytes" },
			ideConnectDebugger = true,
		},
		-- Python
		recipes.python({ name = "Python: 当前文件", program = "${file}", console = "integratedTerminal" }),
		recipes.pytest({ name = "Python: pytest" }),
		-- Go（dap-go 的配置层替代）
		recipes.go({ name = "Go: 调试当前文件", mode = "debug", program = "${file}", cwd = ws }),
		recipes.go({ name = "Go: 调试当前包", mode = "debug", program = "${fileDirname}", cwd = ws }),
		recipes.go({ name = "Go: 调试测试", mode = "test", program = "${fileDirname}", cwd = ws }),
		recipes.go({ name = "Go: 运行当前文件", mode = "exec", program = "${file}" }),
		-- Rust / C / C++（lldb-dap；codelldb 描述符也可用）
		recipes.rust({
			name = "Rust: cargo 调试",
			program = "${workspaceFolder}/target/debug/${workspaceFolderBasename}",
			cwd = ws,
		}),
		recipes.rust({ name = "Rust: 调试当前二进制", program = "${workspaceFolder}/target/debug/${workspaceFolderBasename}", cwd = ws }),
		{
			name = "C/C++: 调试当前可执行文件",
			type = "lldb",
			request = "launch",
			program = "${fileDirname}/${fileBasenameNoExtension}",
			cwd = ws,
		},
	}
	return configs
end

function M.setup()
	local core = require("dap-core")
	local ui = require("dap-ui")

	-- 高亮：沿用旧配色（dap-ui 认这些组名）
	vim.api.nvim_set_hl(0, "DapCoreBreakpointVerified", { fg = "#FF0000" })
	vim.api.nvim_set_hl(0, "DapCoreBreakpointLine", { bg = "#5a3c3c" })
	vim.api.nvim_set_hl(0, "DapCoreBreakpointPending", { fg = "#9370DB" })
	vim.api.nvim_set_hl(0, "DapCoreBreakpointRejected", { fg = "#8B8B7A" })
	vim.api.nvim_set_hl(0, "DapCoreStoppedLine", { bg = "#4C4C19" })
	vim.api.nvim_set_hl(0, "YellowCursor", { fg = "#FFCC00", bg = "" })
	vim.api.nvim_set_hl(0, "YellowBack", { bg = "#4C4C19" })

	core.setup({
		configurations = build_configs(),
		path_mappings = {},
	})
	register_adapters(core)

	ui.setup({
		signs = { enabled = true, load_buffers = false },
		stopped = { enabled = true, jump = false },
		statusline = true,
		panel = { width = 60, auto_open = true, jump_to_frame = true },
		-- 复刻 nvim-dap-view 的单窗口 + winbar 标签页布局
		layout = "dapview",
		dapview = {
			winbar = {
				sections = { "watches", "scopes", "exceptions", "breakpoints", "threads", "repl", "sessions", "console" },
				default_section = "watches",
				show_keymap_hints = true,
			},
			windows = { size = 0.25, position = "below" },
		},
		inline = { enabled = true, scope = "loc", max = 20 },
		hover = { enabled = true, on_cursor_hold = false },
		terminal = { enabled = true, split = "botright", auto_close = true },
	})

	-- REPL 补全：blink 菜单 / 原生 pum
	vim.api.nvim_create_autocmd("FileType", {
		pattern = { "dap-repl", "dap-stream" },
		group = vim.api.nvim_create_augroup("dap_ext_repl_keys", { clear = true }),
		desc = "dap repl/stream 的插入模式键位",
		callback = function(ev)
			if ev.match == "dap-stream" then
				return
			end
			vim.keymap.set("i", "<tab>", function()
				local ok, cmp = pcall(require, "blink.cmp")
				if ok and cmp.is_menu_visible() then
					cmp.select_next()
					return ""
				end
				return vim.fn.pumvisible() == 1 and "<C-n>" or "<Tab>"
			end, { buffer = true, expr = true, desc = "Tab completion" })
			vim.keymap.set("i", "<S-Tab>", function()
				local ok, cmp = pcall(require, "blink.cmp")
				if ok and cmp.is_menu_visible() then
					cmp.select_prev()
					return ""
				end
				return vim.fn.pumvisible() == 1 and "<C-p>" or "<S-Tab>"
			end, { buffer = true, expr = true, desc = "Reverse tab completion" })
		end,
	})

	require("dap_ext.dap_keys").setup()
	require("dap-ext.breakpoint_state").setup()
	require("dap_ext.probe_rs").setup()

	-- Lua 调试服务端（osv）：只在 lua 文件里映射
	require("dap_ext.ft_keys").map("<leader>rl", function()
		require("osv").launch({ port = 8086 })
	end, { filetypes = { "lua" }, desc = "[R]un [L]ua: 启动 osv（Lua 调试服务端）" })
end

return M
