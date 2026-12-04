-- https://github.com/huayue5201/bufferline.nvim

return {
	dir = "~/neovim-plugins/bufferline.nvim",
	-- eager 加载发生在首帧渲染前,否则会先画出内置 tabline 再被 bufferline 替换(启动闪烁)
	dependencies = {
		"nvim-tree/nvim-web-devicons",
	},
	config = function()
		local bufferline = require("bufferline")

		-- bufferline 默认把分隔线画成 tabline 填充色(tint(normal_bg,-45)),
		-- 在非当前 tab 上几乎不可见,看起来只有当前 tab 有分隔。这里改用主题的
		-- gutter 色,让每个 tab 之间都有清晰的分隔线。
		-- 传函数而非颜色字符串:bufferline 在 ColorScheme 重新应用高亮时会重新求值,
		-- 分隔线颜色可跟随主题切换(修复上游 #1030)。
		local function sep_fg()
			local hl = vim.api.nvim_get_hl(0, { name = "LineNr" })
			if hl and hl.fg then
				return string.format("#%06x", hl.fg)
			end
			return "#4f5258"
		end

		-- 关闭按钮/右键：先判断是否被其他 tab 共享，共享则只移除不删除
		local function close_buffer(bufnr)
			require("tab_workspace").close_buffer(bufnr)
		end

		-- bufferline.setup(require("real-icons.integrations.bufferline").opts({
		bufferline.setup({
			options = {
				-- ========== 基础设置 ==========
				-- 模式：buffers（显示缓冲区）或 tabs（显示标签页）
				mode = "buffers",

				-- 样式预设：default, minimal, no_italic, no_bold
				style_preset = bufferline.style_preset.default,

				-- 是否允许主题覆盖高亮组
				themable = true,

				-- 是否始终显示缓冲区栏
				always_show_bufferline = true,

				-- 当只有一个缓冲区时自动隐藏
				auto_toggle_bufferline = false,

				-- ========== 编号显示 ==========
				-- 编号显示方式：none, ordinal, buffer_id, both, 或自定义函数
				numbers = "both",

				-- ========== 图标设置 ==========
				-- 是否显示缓冲区图标
				show_buffer_icons = true,

				-- 是否显示关闭图标
				show_close_icon = true,

				-- 是否显示缓冲区关闭按钮
				show_buffer_close_icons = true,

				-- 是否显示标签页指示器
				show_tab_indicators = true,

				-- 是否启用彩色图标
				color_icons = true,

				-- ========== 图标样式 ==========
				buffer_close_icon = " ", -- 关闭按钮图标
				modified_icon = "●", -- 修改标记图标
				close_icon = "", -- 关闭图标
				left_trunc_marker = "", -- 左侧截断标记
				right_trunc_marker = "", -- 右侧截断标记

				-- ========== 分隔符样式 ==========
				-- 可选：slant, slope, thick, thin, 或自定义 {"left", "right"}
				separator_style = "slope",

				-- 指示器样式
				indicator = {
					-- icon = "▎", -- 指示器图标（underline 样式下不使用）
					style = "underline", -- icon, underline, none
				},

				-- ========== 名称设置 ==========
				-- 最大名称长度
				max_name_length = 20,

				-- 重复前缀最大长度
				max_prefix_length = 15,

				-- 是否截断名称
				truncate_names = true,

				-- 标签页大小（"auto" 自动按窗口宽度均分铺满）
				tab_size = "auto",

				-- 是否显示重复前缀
				show_duplicate_prefix = true,

				-- 跨组是否视为重复
				duplicates_across_groups = true,

				-- ========== 诊断设置 ==========
				-- 诊断来源：false, "nvim_lsp", "coc"
				diagnostics = "nvim_lsp",

				-- 插入模式下是否更新诊断
				diagnostics_update_in_insert = false,

				-- 是否使用事件更新诊断
				diagnostics_update_on_event = true,

				-- 诊断指示器显示函数
				diagnostics_indicator = function(count, level, diagnostics_dict, context)
					-- 只在非当前缓冲区显示
					if context.buffer:current() then
						return ""
					end
					local icon = level:match("error") and " " or " "
					return icon .. count
				end,

				-- ========== 鼠标操作 ==========
				-- 左键点击命令（%d 会被缓冲区编号替换）
				left_mouse_command = "buffer %d",

				-- 右键点击命令
				right_mouse_command = close_buffer,

				-- 中键点击命令
				middle_mouse_command = nil,

				-- 关闭按钮命令（CloseOthers/CloseLeft/CloseRight/PickClose 也会走这里）
				close_command = close_buffer,

				-- ========== 悬停设置（需要 Neovim 0.8+）==========
				hover = {
					enabled = true, -- 启用悬停效果
					delay = 200, -- 悬停延迟（毫秒）
					reveal = { "close" }, -- 悬停时显示的元素
				},

				-- ========== 排序设置 ==========
				-- 排序方式：insert_after_current, insert_at_end, id, extension,
				--          relative_directory, directory, tabs, 或自定义函数
				sort_by = "insert_after_current",

				-- 是否持久化缓冲区排序
				persist_buffer_sort = true,

				-- 移动时是否在两端环绕
				move_wraps_at_ends = true,

				-- ========== 其他设置 ==========
				-- 是否强制统一标签页大小
				enforce_regular_tabs = true,

				-- buffer 来源：当前 tab 该显示哪些 buffer 完全由 tab_workspace 决定
				-- （渲染口径只有一处：归属表 ∪ 当前 tab 窗口里显示的 buffer）。
				-- 用 buffer_source 而不是 custom_filter：后者对每个 buffer 调一次，
				-- 这里每次渲染只调一次。
				buffer_source = function()
					return require("tab_workspace").visible_buffers()
				end,

				-- 名称格式化函数
				name_formatter = function(buf)
					-- buf 包含：name, path, bufnr, buffers(tabs only), tabnr(tabs only)
					return buf.name
				end,

				-- 自定义获取图标函数
				get_element_icon = nil,

				-- ========== 侧边栏偏移 ==========
				offsets = {
					{
						filetype = "neo-tree",
						text = "File Explorer", -- 显示文本
						text_align = "center",
						separator = true,
						highlight = "Directory",
					},
					{
						-- sqmeow 抽屉是真正的右侧 vsplit（filetype=sqmeow-drawer）。
						-- 宽度由 bufferline 从窗口实际宽度读取，这里只声明 filetype；
						-- 抽屉关掉后 offset 自动消失，不用手写 42。
						filetype = "sqmeow-drawer",
						text = "Database",
						text_align = "center",
						separator = true,
						highlight = "SqmeowHeader",
					},
					{
						-- todo2 抽屉同样是右侧 vsplit（filetype=todo2drawer），
						-- 宽度同样由 bufferline 读取窗口实际宽度；关掉抽屉后 offset 自动消失。
						filetype = "todo2drawer",
						text = "Tasks",
						text_align = "center",
						separator = true,
						highlight = "TodoDrawerFileHeader",
					},
					{
						-- ask-agent 控制面侧边栏（filetype=ask-agent-dashboard，右侧 vsplit）。
						-- 宽度同样由 bufferline 读取窗口实际宽度；面板关掉后 offset 自动消失。
						filetype = "ask-agent-dashboard",
						text = "Agents",
						text_align = "center",
						separator = true,
						highlight = "AskAgentHelpKey",
					},
					{
						-- CodeCompanion 聊天窗口（默认 vertical 布局，filetype=codecompanion）。
						-- 窗口在右侧 vsplit 时 bufferline 自动读取实际宽度；聊天关掉后 offset 消失。
						filetype = "codecompanion",
						text = "AI Chat",
						text_align = "center",
						separator = true,
						highlight = "CodeCompanionChatHeader",
					},
					{
						-- neotest 测试摘要（config.summary.open = "botright vsplit | vertical resize 50"，
						-- filetype=neotest-summary）。bufferline 自动按窗口实际宽度画 offset，
						-- 摘要关掉后 offset 自动消失。
						filetype = "neotest-summary",
						text = "Tests",
						text_align = "center",
						separator = true,
						highlight = "NeotestAdapterName",
					},
				},

				-- ========== 选择模式设置 ==========
				pick = {
					-- 选择字符集
					alphabet = "asdfjkl;ghnmxcvbziowerutyqpASDFJKLGHNMXCVBZIOWERUTYQP",
				},

				-- ========== 分组设置 ==========
				groups = {
					options = {
						-- 进入时是否自动打开隐藏的分组
						toggle_hidden_on_enter = true,
					},
					items = {
						-- 固定缓冲区分组（内置）
						require("bufferline.groups").builtin.pinned:with({
							icon = " ",
						}),
						-- 未分组缓冲区（内置）
						require("bufferline.groups").builtin.ungrouped,
						-- 自定义分组示例（按需取消注释）
						-- {
						--     name = "Tests",
						--     icon = " ",
						--     priority = 2,
						--     matcher = function(buf)
						--         return buf.filename:match("%_test") or buf.filename:match("%_spec")
						--     end,
						-- },
					},
				},

				-- ========== 自定义区域 ==========
				-- 在缓冲区栏右侧添加自定义内容
				custom_areas = {
					-- 右侧区域示例（显示 LSP 诊断统计）
					-- right = function()
					--     local result = {}
					--     local seve = vim.diagnostic.severity
					--     local errors = #vim.diagnostic.get(0, { severity = seve.ERROR })
					--     local warnings = #vim.diagnostic.get(0, { severity = seve.WARN })
					--
					--     if errors > 0 then
					--         table.insert(result, { text = "  " .. errors, link = "DiagnosticError" })
					--     end
					--     if warnings > 0 then
					--         table.insert(result, { text = "  " .. warnings, link = "DiagnosticWarn" })
					--     end
					--     return result
					-- end,
				},
			},
			highlights = {
				separator = { fg = sep_fg },
				separator_selected = { fg = sep_fg },
				separator_visible = { fg = sep_fg },
			},
		})

		-- ========== 按键映射（匹配你原有的 barbar 习惯）==========
		local map = vim.keymap.set
		local opts = { silent = true }

		-- 移动到上一个/下一个缓冲区
		map("n", "[b", "<Cmd>BufferLineCyclePrev<CR>", vim.tbl_extend("force", opts, { desc = "上一个缓冲区" }))
		map("n", "]b", "<Cmd>BufferLineCycleNext<CR>", vim.tbl_extend("force", opts, { desc = "下一个缓冲区" }))

		-- 移动缓冲区位置
		map(
			"n",
			"<leader>b<",
			"<Cmd>BufferLineMovePrev<CR>",
			vim.tbl_extend("force", opts, { desc = "向左移动缓冲区" })
		)
		map(
			"n",
			"<leader>b>",
			"<Cmd>BufferLineMoveNext<CR>",
			vim.tbl_extend("force", opts, { desc = "向右移动缓冲区" })
		)

		-- 跳转到指定序号的缓冲区（当前 tab 内可见序号；工作区隔离后只显示本 tab 的 buffer）
		--
		-- 只挂在「真实文件 buffer」上，且是 buffer-local 映射。
		-- 原因：全局 g1..g9 会污染 codecompanion chat / picker / 侧栏等特殊 buffer，
		-- 在那些 buffer 里按 g1 就会把「当前 window 的 buffer」换成文件，看起来是
		-- 聊天窗口被顶掉（BufferLineGoToBuffer 的语义是把 N 号 buffer 换到当前窗口，
		-- 不是跳到 N 号 buffer 所在的窗口）。
		-- buftype 非空（nofile/help/terminal/qf…）一律跳过；少数插件用 buftype 为空的
		-- 普通 buffer 承载 UI，按 filetype 兜底排除，遇到新情况往这里加即可。
		local skip_ft = {
			codecompanion = true,
			codecompanion_input = true,
			snacks_picker = true,
			snacks_picker_input = true,
			snacks_picker_list = true,
			snacks_picker_preview = true,
			noice = true,
			prompt = true,
		}
		local attached = {}
		local function attach_goto_maps(bufnr)
			if attached[bufnr] or not vim.api.nvim_buf_is_valid(bufnr) then
				return
			end
			-- buftype 非空（nofile/help/terminal/qf…）一律跳过；例外：acwrite + 有文件名
			-- 是「真文件 + 自定义写入钩子」（jupynvim 的 .ipynb、加密文件），要继续挂
			-- g1..g9，否则 notebook 里跳号键全失效。
			local bt = vim.bo[bufnr].buftype
			local file_like = bt == "" or (bt == "acwrite" and vim.api.nvim_buf_get_name(bufnr) ~= "")
			if not file_like or skip_ft[vim.bo[bufnr].filetype] then
				return
			end
			attached[bufnr] = true
			for i = 1, 9 do
				map(
					"n",
					"g" .. i,
					"<Cmd>BufferLineGoToBuffer " .. i .. "<CR>",
					vim.tbl_extend("force", opts, { desc = "跳转到缓冲区 " .. i, buffer = bufnr })
				)
			end
		end
		vim.api.nvim_create_autocmd({ "FileType", "BufWinEnter" }, {
			group = vim.api.nvim_create_augroup("BufferlineGotoBuffer", { clear = true }),
			callback = function(ev)
				attach_goto_maps(ev.buf)
			end,
		})
		-- 已经打开/已加载的 buffer 补挂一次
		for _, bufnr in ipairs(vim.api.nvim_list_bufs()) do
			if vim.api.nvim_buf_is_loaded(bufnr) then
				attach_goto_maps(bufnr)
			end
		end

		-- 固定/取消固定
		map(
			"n",
			"<leader>bp",
			"<Cmd>BufferLineTogglePin<CR>",
			vim.tbl_extend("force", opts, { desc = "固定/取消固定当前缓冲区" })
		)

		-- 关闭其他缓冲区
		map(
			"n",
			"<leader>bo",
			"<Cmd>BufferLineCloseOthers<CR>",
			vim.tbl_extend("force", opts, { desc = "关闭除当前外所有缓冲区" })
		)

		-- 关闭左侧/右侧缓冲区
		map(
			"n",
			"<leader>bl",
			"<Cmd>BufferLineCloseLeft<CR>",
			vim.tbl_extend("force", opts, { desc = "关闭左侧所有缓冲区" })
		)
		map(
			"n",
			"<leader>br",
			"<Cmd>BufferLineCloseRight<CR>",
			vim.tbl_extend("force", opts, { desc = "关闭右侧所有缓冲区" })
		)

		-- 缓冲区选择模式
		map(
			"n",
			"<leader>bb",
			"<Cmd>BufferLinePick<CR>",
			vim.tbl_extend("force", opts, { desc = "缓冲区选择模式" })
		)
		map(
			"n",
			"<leader>bQ",
			"<Cmd>BufferLinePickClose<CR>",
			vim.tbl_extend("force", opts, { desc = "选择并关闭缓冲区" })
		)

		-- 排序命令（本地 fork 只提供 SortByExtension / SortByDirectory /
		-- SortByRelativeDirectory / SortByTabs，没有按编号/按名称的那种）
		map(
			"n",
			"<leader>bsn",
			"<Cmd>BufferLineSortByTabs<CR>",
			vim.tbl_extend("force", opts, { desc = "按标签页排序" })
		)
		map(
			"n",
			"<leader>bsd",
			"<Cmd>BufferLineSortByDirectory<CR>",
			vim.tbl_extend("force", opts, { desc = "按目录排序" })
		)
		map(
			"n",
			"<leader>bse",
			"<Cmd>BufferLineSortByExtension<CR>",
			vim.tbl_extend("force", opts, { desc = "按扩展名排序" })
		)
	end,
}
