-- dap-ui：调试 UI（单窗口 winbar 面板、断点标记、行内值、hover、REPL、终端等，本地插件）
--
-- 本文件是完整示范配置：列出 ui.setup() 的全部配置项并保留本机当前取值。
-- 依赖 dap-core；命令 :DapCoreUI 由插件自动注册，个人键位在 dap_ext.dap_keys 中映射。
return {
	dir = "~/neovim-plugins/dap-ui.nvim",
	name = "dap-ui",
	lazy = false,
	dependencies = { "dap-core" },
	config = function()
		local ui = require("dap-ui")

		ui.setup({
			-- 自定义 dap-core 实例（默认直接 require("dap-core")；多实例时才需要覆盖）
			-- core = require("dap-core"),

			-- ── 总开关 ──────────────────────────────────────────────────────────
			-- 是否启用 UI 层（断点 sign/行内值/hover/面板等总开关）
			enable = true,
			-- 是否启用内置颜色方案；false 时不定义装饰性高亮，回退 Neovim 默认配色，
			-- 但显式写在各自 highlights 里的覆盖仍然生效。
			ui_highlight = true,
			-- 状态栏内容（函数或字符串/表，由插件注册到 lualine/statusline 提供者）
			statusline = true,

			-- ── 反汇编 / 内存 section ───────────────────────────────────────────
			-- false 可整体关闭两个视图；也可只写 { disasm = false } / { memory = false }。
			views = {
				-- 是否注册反汇编 section
				disasm = true,
				-- 是否注册内存查看 section
				memory = true,
				-- 反汇编默认读取指令条数
				count = 40,
				-- 内存视图默认每次读取字节数（用于分页大小）
				bytes = 256,
			},

			-- ── 断点渲染（sign / 行高亮 / 行尾虚拟文本） ────────────────────────
			signs = {
				-- 断点 sign 总开关
				enabled = true,
				-- 是否为尚未加载的断点文件自动 bufload 并贴 sign（默认只在已加载 buffer 上贴）
				load_buffers = false,
				-- 各类断点 sign 文本/图标
				icons = {
					-- 已校验（verified）的普通断点
					verified = "●",
					-- 待校验（pending）
					pending = "◐",
					-- 被 adapter 拒绝（rejected）
					rejected = "✕",
					-- 请求失败/协议错误（error）
					error = "!",
					-- adapter 不支持该断点类型（unsupported）
					unsupported = "⊘",
					-- 用户禁用（disabled）
					disabled = "○",
					-- 特殊断点类型的前缀/图标
					kinds = {
						-- 列断点（column breakpoint）
						column = "▏",
						-- 函数断点
						["function"] = "ƒ",
						-- 数据断点（watchpoint）
						data = "◆",
						-- 指令断点
						instruction = "⌁",
						-- 异常断点
						exception = "!",
					},
				},
				-- sign 优先级（数字越大越优先显示）
				priority = {
					verified = 20,
					pending = 10,
					rejected = 30,
					error = 40,
					unsupported = 50,
					disabled = 5,
				},
				-- 断点相关高亮：逻辑名 → "#rrggbb" / 高亮组名 / { link = ... } / { fg=..., bg=... }
				highlights = {
					-- 已校验断点
					verified = "#FF0000",
					-- 待校验断点
					pending = "#9370DB",
					-- 被拒绝断点
					rejected = "#8B8B7A",
					-- 错误状态
					error = "#e06c75",
					-- 不支持类型
					unsupported = "#7f8c8d",
					-- 已禁用
					disabled = "#5c6370",
					-- 命中次数/计数文本
					count = { fg = "#7f8c8d" },
					-- 条件/命中/日志虚拟文本
					vtext = { link = "Comment" },
					-- 断点所在整行底色（由 line_highlight 引用）
					line = { bg = "#5a3c3c" },
					-- 列断点类型图标
					kind_column = "#98c379",
					-- 函数断点类型图标
					kind_function = "#56b6c2",
					-- 数据断点类型图标
					kind_data = "#c678dd",
					-- 指令断点类型图标
					kind_instruction = "#d19a66",
					-- 异常断点类型图标
					kind_exception = "#e5c07b",
					-- 函数断点命中时的临时位置高亮
					function_hit = { fg = "#61afef", bold = true },
				},
				-- 断点所在行的行高亮
				line_highlight = {
					-- 是否启用行高亮
					enabled = true,
					-- 使用的高亮组名（默认 DapCoreBreakpointLine）
					hl = "DapCoreBreakpointLine",
					-- 行高亮 extmark 优先级
					priority = 10,
				},
				-- 断点行尾虚拟文本（条件/命中次数/日志消息）
				vtext = {
					-- 是否显示虚拟文本
					enabled = true,
					-- 条件断点前缀
					cond_prefix = "cond: ",
					-- 命中次数前缀
					hit_prefix = "hit: ",
					-- 日志断点前缀
					log_prefix = "log: ",
					-- 条件表达式最多显示字符数
					cond_max = 32,
					-- 命中次数文本最多显示字符数
					hit_max = 16,
					-- 日志消息最多显示字符数
					log_max = 32,
					-- 计数格式（%d 为次数）
					count_format = "×%d",
				},
			},

			-- ── 程序停住那一行的独立高亮 ────────────────────────────────────────
			stopped = {
				-- 是否启用停住行高亮
				enabled = true,
				-- 停住时是否自动跳转/打开到当前执行位置
				jump = true,
				-- 使用的高亮组名
				hl_group = "DapCoreStoppedLine",
				-- 高亮组定义（会与默认值合并）
				highlight = { bg = "#4C4C19" },
				-- extmark 优先级（需高于断点行高亮）
				priority = 200,
			},

			-- ── 行内值（inline values） ─────────────────────────────────────────
			inline = {
				-- 是否启用行内值显示
				enabled = true,
				-- 显示范围："all" 所有可见作用域变量 | "loc" 仅当前行局部变量
				scope = "loc",
				-- 最多显示多少个变量
				max = 20,
				-- 行内值刷新/取值数量上限
				count = 100,
				-- 单个值渲染最大长度（默认 60）
				max_len = 60,
				-- 显示位置："inline" 行尾虚拟文本 | "eol" 行末
				position = "inline",
			},

			-- ── K 求值光标下表达式（hover） ─────────────────────────────────────
			hover = {
				-- 是否启用 K 键 hover 求值（false 时调试期间不覆盖 K，保留普通 LSP hover）
				enabled = true,
				-- 是否在 CursorHold 时自动求值（默认仅手动触发）
				on_cursor_hold = false,
			},

			-- ── runInTerminal：在 nvim 内置终端显示被调试程序输出 ───────────────
			terminal = {
				-- 是否启用内置终端接管 runInTerminal
				enabled = true,
				-- 终端窗口高度（行）
				height = 10,
				-- 打开位置："botright" 底部右侧 | "botleft" 底部左侧等
				split = "botright",
				-- 调试会话结束时是否自动关闭终端
				auto_close = true,
				-- 打开终端后是否把焦点留在调试面板（false = 聚焦终端）
				keep_focus = false,
			},

			-- ── 输入表单样式 ────────────────────────────────────────────────────
			-- "inline" = 行下单浮窗多字段行（默认）；"boxes" = 旧版每字段一个输入框
			prompt = { style = "inline" },

			-- ── 面板布局 ────────────────────────────────────────────────────────
			-- 目前只有 "dapview"（单窗口 + winbar 标签页）；保留字段仅兼容旧配置
			layout = "dapview",
			-- false 可关闭 dapview 面板（仅保留断点 sign/行内值等）；默认 true
			panel = true,

			-- ── dapview 单窗口 + winbar 布局 ────────────────────────────────────
			dapview = {
				-- 调试会话启动/停止时是否自动打开面板
				auto_open = true,
				-- 调试会话结束时的自动关闭行为
				auto_close = {
					-- 自动关闭总开关
					enabled = true,
					-- 仅用户主动停止（<leader>ds / :DapCoreUI stop 等）才关闭；自然结束/失败保留面板
					only_user_stop = true,
					-- adapter 报告 terminated 时关闭（前提是用户主动停止）
					on_terminated = true,
					-- 被调试进程 exited 时关闭
					on_exited = false,
					-- 会话连接 closed 时关闭
					on_closed = true,
					-- 还有其它活动会话时不关闭（多会话调试）
					only_when_idle = true,
					-- 同时关闭 log / stream / 独立 REPL 辅助窗口
					close_aux = false,
					-- 自动关闭时若 dapview 是最后一个窗口：true 才退出 Neovim
					quit_if_last = false,
					-- 只剩 dapview 时是否自动关闭（默认保留）
					close_when_last = false,
				},
				-- 面板窗口尺寸与位置
				windows = {
					-- 占当前编辑器高度/宽度的比例（0~1）
					size = 0.25,
					-- 打开方向："below" | "above" | "left" | "right"
					position = "below",
				},
				-- winbar 标签栏与图标按钮条
				winbar = {
					-- 是否显示 winbar
					show = true,
					-- 标签页顺序；自定义 section 可追加到列表
					sections = {
						"watches",
						"scopes",
						"exceptions",
						"breakpoints",
						"threads",
						"disasm",
						"memory",
						"repl",
						"sessions",
						"console",
						"streams",
						"log",
					},
					-- 默认打开的 section
					default_section = "watches",
					-- 标签上是否显示对应快捷键提示
					show_keymap_hints = true,
					-- 标签之间的分隔符：[未选中, 选中]
					separators = { "", "  " },
					-- 内置 section 的显示名与跳转键
					base_sections = {
						watches = { label = "Watches", keymap = "W" },
						scopes = { label = "Scopes", keymap = "S" },
						exceptions = { label = "Exceptions", keymap = "E" },
						breakpoints = { label = "Breakpoints", keymap = "B" },
						threads = { label = "Threads", keymap = "T" },
						repl = { label = "REPL", keymap = "R" },
						sessions = { label = "Sessions", keymap = "K" },
						console = { label = "Console", keymap = "C" },
						disasm = { label = "Disassembly", keymap = "D" },
						memory = { label = "Memory", keymap = "M" },
						modules = { label = "Modules", keymap = "U" },
						streams = { label = "Streams", keymap = "Y" },
						log = { label = "Log", keymap = "G" },
					},
					-- 右侧图标按钮条（play/pause、step_into/over/out/back、run_last、terminate、disconnect）
					controls = {
						-- 是否显示按钮条
						enabled = true,
						-- 位置："right" 右侧 | "left" 左侧（winbar 与浮动工具条都生效）
						position = "right",
						-- 显示模式："float" 浮动工具条；其它值按普通文本内联到 winbar
						mode = "float",
					},
				},
				-- 图标（Nerd Font）；未列出的使用插件内置默认值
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
					frame_current = "▶",
					run_last = "",
					step_back = "",
					step_into = "",
					step_out = "",
					step_over = "",
					terminate = "",
					watches = "󰈈",
					scopes = "󰆧",
					exceptions = "󰀪",
					breakpoints = "●",
					threads = "󰆈",
					repl = "󰞋",
					sessions = "󰘬",
					console = "󰆍",
					disasm = "󰍛",
					memory = "󰙅",
					modules = "󰆧",
					streams = "󰖟",
					log = "󰌱",
				},
				-- 高亮覆盖：逻辑名 → "#rrggbb" / 高亮组名 / { link = ... } / { fg=..., bg=... }
				-- 为空表示按当前 colorscheme 自动挑选可见颜色并回退。
				-- 可用逻辑名（默认 link）：
				highlights = {
					MissingData = "Comment",
					BreakpointIcon = "Special",
					FileName = "qfFileName",
					Path = "String",
					LineNumber = "qfLineNr",
					Separator = "Comment",
					Thread = "Tag",
					ThreadStopped = "Conditional",
					ThreadError = "DiagnosticError",
					FrameCurrent = "Visual",
					BreakpointHit = "Visual",
					ExceptionFilterEnabled = "DiagnosticOk",
					ExceptionFilterDisabled = "DiagnosticError",
					Tab = "TabLine",
					TabSeparator = "Comment",
					TabKey = "Special",
					TabSelected = "TabLineSel",
					TabSelectedSeparator = "TabLineSel",
					TabFill = "TabLineFill",
					ControlNC = "Comment",
					ControlPlay = "Keyword",
					ControlPause = "Boolean",
					ControlStepInto = "Function",
					ControlStepOut = "Function",
					ControlStepOver = "Function",
					ControlStepBack = "Function",
					ControlRunLast = "Keyword",
					ControlTerminate = "DiagnosticError",
					ControlDisconnect = "DiagnosticError",
					WatchExpr = "Identifier",
					WatchError = "DiagnosticError",
					WatchPending = "DiagnosticHint",
					WatchUpdated = "DiagnosticVirtualTextWarn",
					Boolean = "Boolean",
					String = "String",
					Number = "Number",
					Float = "Float",
					Function = "Function",
					Constant = "Constant",
					VirtualText = "NonText",
					-- 也可用完整高亮组名覆写图标/tab 键颜色，例如：
					-- DapViewIconWatches = "#61afef",
					-- DapViewTabKey = "Special",
				},
				-- 各 section 的键位；字符串表示单个键，列表表示多个等价键
				keymaps = {
					-- 全局面板导航
					base = {
						next_view = { "]v", ">" },
						prev_view = { "[v", "<" },
						jump_to_first = "[V",
						jump_to_last = "]V",
						help = "g?",
					},
					-- 线程窗口
					threads = {
						jump_to_frame = { "<CR>", "<2-LeftMouse>" },
						exclude_caller = "x",
					},
					-- 作用域/变量窗口
					scopes = {
						toggle = { "<CR>", "<2-LeftMouse>" },
						set_value = "s",
						copy_value = "y",
						add_watch = "w",
					},
					-- 监视表达式窗口
					watches = {
						toggle = { "<CR>", "<2-LeftMouse>" },
						copy_value = "c",
						delete_expression = "d",
						append_expression = "a",
						insert_expression = "i",
						edit_expression = "e",
					},
					-- 异常窗口
					exceptions = {
						toggle_filter = { "<CR>", "<2-LeftMouse>" },
						set_condition = "s",
						clear_condition = "x",
					},
					-- 会话窗口
					sessions = {
						switch_session = { "<CR>", "<2-LeftMouse>" },
					},
					-- 断点窗口
					breakpoints = {
						delete_breakpoint = "d",
						toggle_breakpoint_enabled = "t",
						set_condition = "s",
						set_log_message = "m",
						edit_breakpoint = "e",
						jump_to_breakpoint = { "<CR>", "<2-LeftMouse>" },
					},
					-- Console 窗口
					console = {
						clear = "c",
						copy_value = "y",
						filter = "/",
					},
					-- 模块窗口
					modules = {
						toggle_mode = "s",
						open_module = { "<CR>", "<2-LeftMouse>" },
					},
					-- Stream 窗口
					streams = {
						open_stream = { "<CR>", "<2-LeftMouse>" },
						close_stream = "d",
					},
					-- Log 窗口
					log = {
						refresh = "r",
						clear = "c",
					},
				},
			},
		})

		-- 显式读取项目 .vscode/launch.json（用户自己决定是否自动发现）
		pcall(function()
			ui.load_launch_json()
		end)

		-- REPL 补全：优先 blink.cmp 菜单，其次原生 pum
		vim.api.nvim_create_autocmd("FileType", {
			pattern = { "dap-repl", "dap-stream" },
			group = vim.api.nvim_create_augroup("dap_ext_repl_keys", { clear = true }),
			desc = "dap repl/stream 的插入模式键位",
			callback = function(ev)
				if ev.match == "dap-stream" then
					return
				end
				-- Tab：菜单可见则选下一项，否则交给原生补全
				vim.keymap.set("i", "<tab>", function()
					local ok, cmp = pcall(require, "blink.cmp")
					if ok and cmp.is_menu_visible() then
						cmp.select_next()
						return ""
					end
					return vim.fn.pumvisible() == 1 and "<C-n>" or "<Tab>"
				end, { buffer = true, expr = true, desc = "Tab completion" })
				-- Shift-Tab：菜单可见则选上一项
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

		-- 命令 :DapCoreUI（plugin/dap-ui.lua 已自动注册；这里兜底，幂等）
		ui.commands()
		-- 个人键位：全部映射到 <cmd>DapCoreUI ...<CR>
		require("dap_ext.dap_keys").setup()
	end,
}
