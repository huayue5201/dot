-- https://github.com/huayue5201/todo2

return {
	dir = "~/neovim-plugins/todo2",
	dependencies = { { dir = "~/neovim-plugins/nvim-store3" } },
	name = "todo2",
	-- setup 由插件端 plugin/todo2.lua 惰性触发；加载器没有 lazy 字段，无需配置
	init = function()
		-- 可选：自定义配置（以下均为顶层键，均有默认值，按需覆盖）
		-- 唯一完整参考：:h todo2（:Todo help 打开）
		vim.g.todo2_config = {
			-- 核心开关
			conceal_enable = true, -- TODO 文件 conceal 渲染（状态 checkbox → 图标；@created 默认隐藏）

			-- 解析器行为
			parser = {
				indent_width = 2, -- 缩进宽度（空格数）
				empty_line_reset = 1, -- 空行重置
				context_split = false, -- 上下文拆分
			},

			-- 启动时对项目内全部 TODO 文件做一次全量对账（自愈漏事件造成的漂移）
			sync = {
				reconcile_on_start = true,
			},

			-- 任务正文（任务行下方的缩进续行）
			description = {
				fold = true, -- TODO 文件里默认折叠正文
				format_on_save = true, -- 保存时把正文缩进规整到列表项内容列
			},

			-- 代码文件里的任务渲染（默认：任务标签画在代码行上方的虚拟行）
			code_render = {
				position = "above", -- "above" | "below" | "inline"
				max_lines = 3, -- 同一代码行最多展示几个任务，超出折叠为「代表任务 + +N」
				virt_lines_overflow = "trunc", -- "trunc" | "scroll" | "auto" | "wrap"
			},

			-- 到期日输入：true = 三格日期面板，false = 一行表达式输入（:h todo2-date-panel）
			due = {
				panel = true,
			},

			-- 智能预览（:TodoView preview）同一锚点最多平铺几个窗口
			preview = {
				max_blocks = 20,
			},

			-- 进度条样式（字形在 icons.progress，这里只管长度和高亮组）
			progress_bar = {
				style = "full",
				length = { min = 5, max = 20 },
				highlights = {
					done = "Todo2ProgressDone",
					todo = "Todo2ProgressTodo",
				},
			},

			-- 视图（viewer）显示配置
			viewer_show_icons = true,
			viewer_show_child_count = true,
			viewer_file_header_style = "─ %s ──[ %d tasks ]",

			-- 所有字形都在这里：任意项设 "" 即不显示（状态图标见下方 status）
			-- 详见 :h todo2-icons；没有 Nerd Font 也可全换成 ASCII
			icons = {
				time = "󰑥 ", -- 行尾「最近改动时间」前缀（终态不加）
				separator = "·", -- 时间与到期日之间的分隔
				body = " ", -- 正文折叠后的占位
				warning = "⚠", -- 正文末尾疑似元数据时的提醒
				unknown_status = "●", -- 状态没有配 icon 时的兜底
				-- 树形缩进（抽屉 / 视图 / 代码侧分组共用）
				tree = {
					top = "│ ",
					middle = "│ ",
					last = "  ",
					ws = "  ",
				},
				-- 子任务进度条
				progress = {
					filled = "▰",
					empty = "▱",
				},
				-- 代码文件里的任务标记
				code = {
					above = "󱞡 ", -- 组内上方分组箭头
					below = "󱞽 ", -- 组内下方分组箭头
					branch = "└ ", -- 缩进分支
					bar = " │ ", -- 组内竖线
				},
				-- 抽屉
				drawer = {
					fold_open = "▾",
					fold_closed = "▸",
					cut = "󰆐 ",
					code_link = "󰦼 ", -- 任务自己的代码锚点
					code_link_inherited = "󰮵", -- 仅继承自父任务的锚点
				},
				file = "📁", -- 文件分组标题（归档组用 archived 状态的图标）
				-- 月历徽章
				calendar = {
					commitment = "●", -- 承诺层（有 @due / @start）
					mark = "○", -- 活动层（无日期，按最后修改时间）
				},
			},

			-- 任务树抽屉（:TodoDrawer / :Todo）
			drawer = {
				position = "right", -- "right" | "bottom"（bottom 上下拆分可展示更多）
				width = 60, -- position = "right" 时的宽度
				height = 12, -- position = "bottom" 时的高度
				focus_on_jump = false, -- true 时 <CR> 跳转后焦点跟到代码窗口
				expand_lines = true, -- 光标行超出宽度时用浮窗补全完整内容
			},

			-- 项目月历（:TodoCalendar）：只收录带 @due / @start 的活动任务
			calendar = {
				first_day_of_week = "monday", -- "monday" | "sunday"
				winblend = 0, -- 浮层透明度（0 = 不透明）
				show_completed = true, -- false 时已完成任务不计数、不上格
			},

			-- 状态：状态全部编码进 checkbox，文件是唯一真相源
			-- `- [ ]` 第一个活跃状态、`- [d]` doing、`- [b]` blocked、`- [x]` 完成、`- [>]` 归档
			-- checkbox 省略时：第一个状态用空格，其余取 label 里第一个没被占用的字母
			-- （空格 / x / X / > 永远留给终态）；type = incomplete（默认）/ complete / inactive
			-- 状态色不写 color 时自动跟随主题（默认按 DiagnosticOk / Special / DiagnosticError 取色）
			status = {
				cycle = {
					{ label = "todo", icon = "󰃶 " },
					{ label = "doing", icon = " ", checkbox = "d" },
					{ label = "blocked", icon = "󱠱 ", checkbox = "b" },
				},
				-- 终态只允许改显示，语义（完成 / 归档）不变
				terminal = {
					completed = { icon = "✔ " },
					archived = { icon = " " },
				},
			},

			-- 命名筛选（:TodoFilter save NAME 写入本表，:TodoFilter @NAME 应用）
			filters = {},

			-- 归档区域标题前缀（归档任务存在文件内 `## Archived (YYYY-MM)` 段）
			archive_section = {
				title_prefix = "## Archived",
			},

			-- 归档（:TodoArchive / :TodoUnarchive；归档只是移入归档段，可逆）
			archive = {
				allow_unfinished = true, -- 是否允许归档含未完成任务的组（<leader>mA! 可强制）
				include_in_render = false, -- 抽屉初次打开是否并入归档任务（抽屉内 A 可切换）
				auto_after_days = 0, -- 整棵子树完成后自动归档的天数（0 = 关闭）
			},

			-- 孤儿任务回收（任务行被手删后，store 记录先隔离再清理）
			orphan = {
				enabled = true,
				retention_days = 30, -- 隔离超过该天数仍无文件恢复即清除（0 = 永不清除）
			},

			-- 项目级回收（项目从磁盘删掉 / 改名后遗留的 TODO 目录）
			-- 只在项目根确实不存在（ENOENT）且超过该天数时才移动，绝不删除
			projects = {
				retention_days = 30, -- 0 = 永不自动移动，平时只报告；:TodoGc! 才动手
			},

			-- 过期回收（两处只增不减的账本：删除墓碑与项目隔离区）
			-- 到期直接删除；TODO 文件永不在此列（md 是真源）
			expire = {
				enabled = true, -- false = 什么都不删
				days = 180, -- 超过该天数即删除（0 = 永不删除）
			},

			-- 性能观测：关闭时插桩零开销，开启后用 :TodoProfile 看 count/avg/max
			profile = {
				enabled = false,
			},

			-- TODO 文件识别（可扩展任意格式）
			todo_files = {
				extensions = { ".todo.md", ".todo", ".todo.txt" }, -- 后缀匹配
				filenames = { "todo.txt" }, -- 精确文件名
				globs = { "*.todo.md", "*.todo", "*.todo.txt", "todo.txt" }, -- 搜索 glob
				default_ext = ".todo.md", -- 新建默认后缀
			},

			-- 新文件模板
			file_template = {
				default_content = { "## Active" },
			},

			-- MCP 接入点：publish = true 时 setup 阶段就把本实例的 RPC 地址给 MCP 桥
			mcp = {
				publish = true,
			},

			-- 任务上下文（供 AI / MCP；:TodoContext 随时可用，不受 mcp.publish 影响）
			ai = {
				include_code = true, -- 是否附带代码块正文
				include_ancestors = true, -- 是否附带祖先链
				include_children = 1, -- 子树层数：true = 全部，数字 = 层数
				max_code_lines = 200, -- 代码正文最多取多少行（0 = 不限）
			},

			-- Git 集成（提交消息关单 / 锚点历史 / 提交前自查）
			git = {
				enable = true, -- 总开关（:TodoGit sync! 可临时绕过）
				trigger = "manual", -- "manual" | "on_open"（on_open 时打开 TODO 自动增量同步）
				show_metadata = true, -- 在查看器 / 抽屉显示关联提交
				refs = {
					-- 提交消息里出现 todo:<id> 时把该任务标为完成
					{ pattern = "[Tt]odo[:：]%s*([0-9a-z]+)", status = "completed" },
				},
			},
		}
	end,
	config = function()
		------------------------------------------------------------------
		-- 映射（场景约束）
		-- 约定：<leader>m<组> 是纯分组前缀（本身不映射，杜绝超时歧义），
		--       具体动作一律 <leader>m<组><动作>，语义 = 组 + 动作。
		-- 用 todo2.keymaps.map 而不是裸 vim.keymap.set：
		--   global —— 任何 buffer（入口 / 视图 / 文件 / git / 维护）
		--   edit   —— 需要「光标处任务」（TODO 行或代码锚点行）
		--   todo   —— 只在 TODO 文件里（筛选 / 同步当前文件）
		--   code   —— 只在代码/文本文件里（从代码行建任务 / 绑锚点）
		-- 规则：抽屉单键 == 这个动作字母（大小写一致）。
		--   组字母 = 语义域：t 任务 / f 文件 / v 视图 / a 归档 / l 链接 / g git。
		--   例：抽屉里 D 设到期日 ↔ <leader>mtD；抽屉里 o 预览 ↔ <leader>mvo。
		------------------------------------------------------------------
		local kmap = require("todo2.keymaps")

		local function map(lhs, rhs, desc)
			kmap.map(lhs, rhs, { desc = "TODO: " .. desc })
		end
		local function edit(lhs, rhs, desc)
			kmap.map(lhs, rhs, { desc = "TODO: " .. desc, scope = "edit" })
		end
		local function todo(lhs, rhs, desc)
			kmap.map(lhs, rhs, { desc = "TODO: " .. desc, scope = "todo" })
		end
		local function code(lhs, rhs, desc)
			kmap.map(lhs, rhs, { desc = "TODO: " .. desc, scope = "code" })
		end

		-- 入口 / 维护（任何 buffer）
		map("<leader>md", "<cmd>Todo<cr>", "入口（任务抽屉）")
		map("<leader>mh", "<cmd>Todo help<cr>", "完整帮助 :h todo2")

		-- 从代码行出发（只在代码/文本文件里）
		code("<leader>mc", "<cmd>TodoAdd<cr>", "从当前代码行建任务")
		code("<leader>mtl", "<cmd>TodoLink<cr>", "把代码位置关联到任务")

		-- 「光标处任务」组（TODO 行与代码锚点行通用；末位 == 抽屉键）
		edit("<leader>mts", "<cmd>TodoStatus<cr>", "选择任务状态（抽屉 s）")
		edit("<leader>mtt", "<cmd>TodoTag<cr>", "编辑标签（抽屉 t）")
		edit("<leader>mtD", "<cmd>TodoDue<cr>", "设/清到期日（抽屉 D）")
		edit("<leader>mtS", "<cmd>TodoStart<cr>", "设/清开始日（抽屉 S）")
		edit("<leader>mti", "<cmd>TodoSet<cr>", "属性面板 状态/标签/开始/到期（抽屉 i）")
		edit("<leader>mte", "<cmd>TodoTask rename<cr>", "改任务标题（抽屉 e）")
		edit("<leader>mtE", "<cmd>TodoTask desc<cr>", "编辑任务正文（抽屉 E）")
		edit("<leader>mtc", "<cmd>TodoContext<cr>", "复制任务上下文 Markdown（抽屉 c）")
		edit("<leader>mj", "<cmd>TodoJump<cr>", "TODO ↔ 代码跳转")
		edit("<leader>max", "<cmd>TodoArchive<cr>", "归档任务组（抽屉 x）")
		edit("<leader>mlL", "<cmd>TodoRel<cr>", "关联其它项目的任务（抽屉 L）")

		-- TODO 文件专属（不在 TODO 文件里就不注册）
		todo("<leader>mtf", "<cmd>TodoFilter<cr>", "筛选（抽屉 f）")
		todo("<leader>mtF", "<cmd>TodoFilter!<cr>", "清除筛选（抽屉 F）")
		todo("<leader>mtw", "<cmd>TodoFilter due:week<cr>", "预设筛选：本周到期")
		todo("<leader>mto", "<cmd>TodoFilter due:overdue<cr>", "预设筛选：已过期")
		todo("<leader>mS", "<cmd>TodoSync<cr>", "同步当前 TODO 文件")
		-- 排序只影响抽屉，用抽屉里的 O；不占全局序列。

		-- 视图组（末位 == 抽屉键；任何 buffer）
		map("<leader>mvo", "<cmd>TodoView float<cr>", "浮窗预览 TODO 文件（抽屉 o）")
		map("<leader>mvP", "<cmd>TodoView preview<cr>", "智能预览 TODO/代码（抽屉 P）")
		map("<leader>mvs", "<cmd>TodoView split<cr>", "水平分割打开")
		map("<leader>mvv", "<cmd>TodoView vsplit<cr>", "垂直分割打开")
		map("<leader>mve", "<cmd>TodoView edit<cr>", "编辑模式打开")
		map("<leader>mvc", "<cmd>TodoCalendar<cr>", "项目月历（时间维度视图）")
		map("<leader>mvg", "<cmd>TodoGlobal<cr>", "全局视图：跨项目活跃任务")

		-- 文件组（末位 == 抽屉键；文件头上的 a/r/d）
		map("<leader>mfa", "<cmd>TodoFile new<cr>", "新建 TODO 文件（抽屉 a）")
		map("<leader>mfr", "<cmd>TodoFile rename<cr>", "重命名文件（抽屉 r）")
		map("<leader>mfd", "<cmd>TodoFile delete<cr>", "删除文件（抽屉在文件头按 d）")

		-- 归档组（恢复 / 浏览不需要光标任务）
		map("<leader>mau", "<cmd>TodoUnarchive<cr>", "恢复归档任务")
		map("<leader>mav", "<cmd>TodoArchiveView<cr>", "归档任务树 (QF)")
		map("<leader>maq", "<cmd>TodoArchiveView!<cr>", "归档任务平铺 (QF)")

		-- 链接组（任何 buffer；mlb 取当前 buffer 的标记）
		map("<leader>mla", "<cmd>TodoLinks<cr>", "全部双链标记 (QF)")
		map("<leader>mlb", "<cmd>TodoLinks!<cr>", "当前缓冲区双链标记 (LocList)")

		-- git 组（抽屉内 gs/gr/gb 同字母；任何 buffer）
		map("<leader>mgs", "<cmd>TodoGit sync<cr>", "增量同步提交里的任务引用（抽屉 gs）")
		map("<leader>mgr", "<cmd>TodoGit review<cr>", "提交前自查脏文件里的锚点（抽屉 gr）")
		map("<leader>mgb", "<cmd>TodoGit blame<cr>", "查任务锚点的提交历史（抽屉 gb）")
	end,
}
