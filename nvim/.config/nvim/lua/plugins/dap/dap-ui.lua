-- dap-ui：调试 UI（复刻 nvim-dap-view 的 winbar 面板、断点标记、行内值、hover、REPL 等）
-- 依赖 dap-core；命令 :DapCoreUI 由插件自动注册，键位在 dap_ext.dap_keys 中映射。
return {
	dir = "~/neovim-plugins/dap-ui.nvim",
	name = "dap-ui",
	lazy = false,
	dependencies = { "dap-core" },
	config = function()
		local ui = require("dap-ui")

		ui.setup({
			-- 默认启动体验：读项目 .vscode/launch.json + 按 filetype 生成语言默认配置
			defaults = { enabled = true, discover = true, filetypes = true },
			-- 反汇编 / 内存 section
			views = { disasm = true, memory = true, count = 40, bytes = 256 },
			statusline = true,
			-- 排布：dapview（单窗口 winbar 标签页）| docked（dapview 多窗口并排）| panel（旧版）
			layout = "docked",
			enable = true,
			-- 旧 panel 布局配置（layout = "panel" 时生效）
			panel = { width = 60, auto_open = true, jump_to_frame = true },

			-- 断点渲染（sign / 行高亮 / 行尾虚拟文本）
			signs = {
				enabled = true,
				load_buffers = false,
				icons = {
					verified = "●",
					pending = "◐",
					rejected = "✕",
					error = "!",
					unsupported = "⊘",
					disabled = "○",
					kinds = { column = "▏", ["function"] = "ƒ", data = "◆", instruction = "⌁", exception = "!" },
				},
				priority = { verified = 20, pending = 10, rejected = 30, error = 40, unsupported = 50, disabled = 5 },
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
				line_highlight = { enabled = true, hl = "DapCoreBreakpointLine", priority = 10 },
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
			-- 程序停住那一行的独立高亮
			stopped = {
				enabled = true,
				jump = true,
				hl_group = "DapCoreStoppedLine",
				highlight = { bg = "#4C4C19" },
				priority = 200,
			},
			-- 行内值
			inline = { enabled = true, scope = "loc", max = 20, count = 100 },
			-- K 求值光标下表达式
			hover = { enabled = true, on_cursor_hold = false },
			-- runInTerminal：nvim 内置终端显示被调试程序输出
			terminal = { enabled = true, height = 10, split = "botright", auto_close = true, keep_focus = false },

			-- 复刻 nvim-dap-view 的单窗口 + winbar 布局
			dapview = {
				auto_open = true,
				windows = { position = "below", size = 0.25 },
				docked = {
					min_columns = 100,
					windows = {
						{ position = "left", size = 0.22, sections = { "scopes", "watches" }, default = "scopes" },
						{ position = "right", size = 0.25, sections = { "threads", "breakpoints" }, default = "threads" },
						{ position = "bottom", size = 0.25, sections = { "console", "repl" }, default = "console" },
					},
				},
				winbar = {
					show = true,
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
					},
					default_section = "watches",
					show_keymap_hints = true,
					-- 图标按钮条：play/pause、step_into、step_over、step_out、step_back、run_last、terminate、disconnect
					controls = { enabled = true, position = "right" },
				},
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
				highlights = {},
				-- 说明：高亮组默认按当前 colorscheme 自动挑可见的颜色并回退，
				-- 需要自定义时按 "逻辑名 -> #rrggbb / 组名 / { link = ... }" 覆写。
				keymaps = {
					base = { next_view = { "]v", ">" }, prev_view = { "[v", "<" }, jump_to_first = "[V", jump_to_last = "]V", help = "g?" },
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

		-- 命令 :DapCoreUI（plugin/dap-ui.lua 已自动注册；这里兜底，幂等）
		ui.commands()
		-- 个人键位：全部映射到 <cmd>DapCoreUI ...<CR>
		require("dap_ext.dap_keys").setup()
	end,
}
