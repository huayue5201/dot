-- lua/dap_ext/dap_setup.lua
-- dap-core / dap-ui / dap-ext 的总配置入口（替代旧的 nvim-dap 系列插件）
local M = {}

-- 每个语言一个文件：lua/dap_ext/configs/<lang>.lua
--   M.adapters(core)?  注册该语言的自定义 adapter 描述符
--   M.configs()        返回该语言的 launch/attach 配置列表
-- 新增语言只需在这里加一行。
local LANGS = { "lua", "python", "go", "rust", "ccpp", "js" }

local function each_lang(fn)
	for _, name in ipairs(LANGS) do
		fn(require("dap_ext.configs." .. name), name)
	end
end

local function register_adapters(core)
	each_lang(function(mod)
		if mod.adapters then
			mod.adapters(core)
		end
	end)
end

local function build_configs()
	local out = {}
	each_lang(function(mod)
		for _, cfg in ipairs(mod.configs and mod.configs() or {}) do
			out[#out + 1] = cfg
		end
	end)
	return out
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
		-- 默认启动体验：读项目 .vscode/launch.json + 按 filetype 生成语言默认配置（false 可关）
		defaults = { enabled = true, discover = true, filetypes = true },
		-- 反汇编 / 内存 section（默认注册；false 可整体关闭，或单独 { disasm = false, memory = false }）
		views = { disasm = true, memory = true, count = 40, bytes = 256 },
		statusline = true, -- 是否提供 dap-ui.status() 片段
		-- 排布：dapview（复刻 nvim-dap-view：单窗口 winbar 标签页）| split | panel
		layout = "dapview",
		enable = true,
		-- 旧 panel/split 布局的配置（layout 非 dapview 时生效，保留作示例）
		panel = { width = 60, auto_open = true, jump_to_frame = true },
		split = { width = nil, height = 8, jump_to_frame = true },

		-- 断点渲染（sign / 行高亮 / 行尾虚拟文本）
		signs = {
			enabled = true,
			load_buffers = false, -- 是否为断点文件强制 bufload（默认只贴已加载 buffer）
			icons = {
				verified = "●",
				pending = "◐",
				rejected = "✕",
				error = "!",
				unsupported = "⊘",
				disabled = "○",
				-- 按断点类型覆盖图标（同一行只有该类型时生效）
				kinds = { column = "▏", ["function"] = "ƒ", data = "◆", instruction = "⌁", exception = "!" },
			},
			-- 同一行多个断点时的优先级（数字越大越优先）
			priority = { verified = 20, pending = 10, rejected = 30, error = 40, unsupported = 50, disabled = 5 },
			-- 颜色：可写 "#rrggbb"、"SomeGroup" 或 { fg=..., bg=..., bold=... }
			highlights = {
				verified = "#FF0000",
				pending = "#9370DB",
				rejected = "#8B8B7A",
				error = "#e06c75",
				unsupported = "#7f8c8d",
				disabled = "#5c6370",
				count = { fg = "#7f8c8d" },
				vtext = { link = "Comment" },
				line = { bg = "#5a3c3c" },
				kind_column = "#98c379",
				kind_function = "#56b6c2",
				kind_data = "#c678dd",
				kind_instruction = "#d19a66",
				kind_exception = "#e5c07b",
			},
			-- 断点整行高亮：true | false | { enabled=true, hl="DapCoreBreakpointLine", priority=10 }
			line_highlight = { enabled = true, hl = "DapCoreBreakpointLine", priority = 10 },
			-- 行尾虚拟文本：condition / hit_condition / log_message 摘要与命中次数
			vtext = {
				enabled = true,
				cond_prefix = "cond: ",
				hit_prefix = "hit: ",
				log_prefix = "log: ",
				cond_max = 32,
				hit_max = 16,
				log_max = 32,
				count_format = "×%d",
			},
		},
		-- 程序停住那一行的独立高亮（与断点行高亮区分）
		stopped = {
			enabled = true,
			jump = false, -- 停住时是否跳到源码行
			hl_group = "DapCoreStoppedLine",
			highlight = { bg = "#4C4C19" },
			priority = 200,
		},
		-- 行内值（停住时在行尾显示当前作用域变量的 name = value）
		inline = { enabled = true, scope = "loc", max = 20, count = 100 },
		-- K 求值光标下表达式（on_cursor_hold=true 时 CursorHold 自动弹出）
		hover = { enabled = true, on_cursor_hold = false },
		-- runInTerminal：nvim 内置终端显示被调试程序输出（console="integratedTerminal"）
		terminal = { enabled = true, height = 10, split = "botright", auto_close = true, keep_focus = false },

		-- 复刻 nvim-dap-view 的单窗口 + winbar 布局（layout = "dapview" 时生效）
		dapview = {
			auto_open = true, -- 会话启动/停住时自动打开面板
			-- 面板窗口：位置 "below" | "above" | "left" | "right"；size 为比例(0~1)或行/列数
			windows = { position = "below", size = 0.25 },
			-- winbar 标签页与鼠标可点击的控制按钮条
			winbar = {
				show = true,
				sections = {
					"watches",
					"scopes",
					"exceptions",
					"breakpoints",
					"threads",
					"repl",
					"sessions",
					"console",
				},
				default_section = "watches",
				show_keymap_hints = true, -- 例如 Watches [W]
				-- separators = { "  ", "" }, -- 标签页前后分隔符（默认无）
				-- 图标按钮条：play/pause、step_into、step_over、step_out、step_back、run_last、terminate、disconnect
				controls = { enabled = true, position = "right" }, -- position = "right" | "left"
			},
			-- Nerd Font 图标：
			icons = {
				breakpoint = "●",
				pending = "",
				collapsed = "󰅂 ",
				disabled = "",
				disconnect = "",
				enabled = "",
				expanded = "󰅀 ",
				filter = "󰈲",
				negate = " ",
				pause = "",
				play = "",
				run_last = "",
				step_back = "",
				step_into = "",
				step_out = "",
				step_over = "",
				terminate = "",
			},
			-- 高亮覆盖：键是 DapView 的逻辑名（如 FileName/TabSelected/FrameCurrent）或完整组名；
			-- 值是 "#rrggbb" 或 { link = "SomeGroup" } / { fg=..., bg=... }
			highlights = {
				FileName = { link = "qfFileName" },
				LineNumber = { link = "qfLineNr" },
				TabSelected = { link = "TabLineSel" },
				FrameCurrent = { link = "DiagnosticVirtualTextWarn" },
				WatchExpr = { link = "Identifier" },
				ControlStepOver = { link = "Function" },
			},
			-- 键位覆盖（只写要改的；默认见 dap-ui/dapview 的 DEFAULT_KEYMAPS）
			keymaps = {
				base = { next_view = "]v", prev_view = "[v", jump_to_first = "[V", jump_to_last = "]V", help = "g?" },
				console = { clear = "c", copy_value = "y", filter = "/" },
			},
		},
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
