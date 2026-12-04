-- https://github.com/obsidian-nvim/obsidian.nvim
-- Obsidian vault 的 Neovim 前端（社区维护 fork，原 epwalsh 版已停更）。
-- 纯 Lua + in-process LSP：不做后台索引，打开文件时解析，搜索走 ripgrep。
--
-- 这里取代了原来的 mkdnflow：链接跳转/创建、待办勾选、heading 折叠、反链面板
-- 都由它提供（obsidian 的 <CR> smart_action 是 buffer-local，只在 vault 内的笔记里生效）。
-- 代价：mkdnflow 的表格对齐、列表重编号、死链检查、<localleader>n 那套键位没有了。
--
-- 键位：笔记组统一挂 <leader>N*（原本是 <leader>n*，和 jupynvim 的 notebook 组
-- 对调，见 lua/plugins/editor/jupyter.lua），所以 <leader>Nq 在任何 buffer 都能跳笔记。
--
-- 依赖：Neovim >= 0.11、ripgrep（已装）、macOS 插图片要 pngpaste（brew install pngpaste）。
-- 关键取舍：
--   * link.style = "wiki"  —— 和 Obsidian app 一致，写 [[文件名]] 而不是 [x](y.md)
--   * note_id_func = title_id —— 文件名就是标题（Obsidian 的默认行为）。
--     默认的 zettel_id 会生成 "1762345678-ABCD" 这种 ID，和 app 里看到的文件名对不上。
--   * statusline / ui 都关掉：状态栏是 lua/ui/statusline.lua 自己组装的；
--     markdown 不做原地渲染（原 render-markdown 已移除，表格走 lua/feat/table_align.lua
--     的源码对齐），两套同时开只会互相覆盖 conceal。
--   * picker 不设 name → 落回 vim.ui.select（本配置没装 telescope/fzf-lua/snacks/mini.pick）。
--
-- markdown 的 LSP 只有 obsidian-ls（vault 里）和任何按项目 :LspToggle 打开的 server。
-- marksman 已删：它的 [[ ]] 补全与 obsidian-ls 重名，且不给主线程带来收益。

local WORKSPACES = {
	{ name = "notes", path = "~/notes" },
	{
		name = "vault",
		-- iCloud 里那个 vault，路径含中文和 ’
		path = "~/Documents/文稿 - 李佳’s MacBook Pro/Obsidian Vault",
	},
}

return {
	"obsidian-nvim/obsidian.nvim",
	sem_version = "3.*",
	config = function()
		require("obsidian").setup({
			-- 新版子命令体系（:Obsidian new / today / backlinks …）
			legacy_commands = false,

			workspaces = WORKSPACES,

			link = {
				style = "wiki",
				format = "shortest",
				-- 重命名笔记时自动改全库引用（写文件，保守起见可设 false）
				auto_update = true,
			},

			note_id_func = require("obsidian.builtin").title_id,
			new_notes_location = "current_dir",

			daily_notes = {
				-- ~/notes/.obsidian/daily-notes.json: folder=daily, format=YYYY-MM-DD
				-- 里面写的 template "templates/daily" 实际不存在（只有 templates/note.md），故不设 template
				enabled = true,
				folder = "daily",
				date_format = "YYYY-MM-DD",
				workdays_only = false, -- today/yesterday/tomorrow 不跳周末
				default_tags = {}, -- 不在 frontmatter 里塞 daily-notes
			},

			templates = {
				-- ~/notes/.obsidian/templates.json: folder=templates
				folder = "templates",
			},

			completion = {
				min_chars = 1, -- 打一个字符就出 [[ 链接候选
				create_new = true, -- 补全里没有的标题 → 允许直接建新笔记
			},

			-- 关掉自带的这两套 UI，理由见文件头
			statusline = { enabled = false },
			ui = { enable = false },

			attachments = { folder = "attachments" },

			-- 不索引 Obsidian 自己的元数据目录和回收站
			file = {
				ignore_filters = { ".obsidian", ".trash" },
			},
		})

		-- <leader>N = 笔记（which-key 里已有这个分组，见 lua/plugins/tools/which-key.lua）
		-- 两档：
		--   全局档  —— 不依赖当前 buffer 的命令（新建/日记/快切/全库搜索/tag/切 vault），
		--               写代码时也能直接 <leader>Nq 跳进笔记，这是插件本来就支持的行为
		--               （:Obsidian 命令是全局的，只有它自带的 5 个键是 buffer-local）。
		--   笔记档  —— 只对当前笔记有意义的命令（跟链接/反链/勾选/重命名/toc…），
		--               走 ObsidianNoteEnter 装成 buffer-local，不污染普通 markdown。
		local function g(lhs, cmd, desc)
			vim.keymap.set("n", lhs, "<cmd>Obsidian " .. cmd .. "<cr>", { desc = desc })
		end

		-- 全局：日记
		g("<leader>Nd", "today", "今天的日记")
		g("<leader>Ny", "yesterday", "昨天的日记")
		g("<leader>NY", "tomorrow", "明天的日记")
		g("<leader>ND", "dailies", "日记列表")
		-- 全局：新建
		g("<leader>Nn", "new", "新建笔记")
		g("<leader>NN", "new_from_template", "从模板新建笔记")
		g("<leader>Nu", "unique_note", "新建唯一命名笔记")
		-- 全局：找笔记
		g("<leader>Nq", "quick_switch", "快速切换笔记")
		g("<leader>Ns", "search", "搜索笔记（rg）")
		g("<leader>Nt", "tags", "标签")
		g("<leader>Nw", "workspace", "切换 workspace")

		vim.api.nvim_create_autocmd("User", {
			group = vim.api.nvim_create_augroup("obsidian_leader_notes", { clear = true }),
			pattern = "ObsidianNoteEnter",
			callback = function(ev)
				local buf = ev.buf
				local function n(lhs, cmd, desc)
					vim.keymap.set("n", lhs, "<cmd>Obsidian " .. cmd .. "<cr>", { buffer = buf, desc = desc })
				end
				local function v(lhs, cmd, desc)
					vim.keymap.set("x", lhs, ":Obsidian " .. cmd .. "<cr>", { buffer = buf, desc = desc })
				end

				-- 链接
				n("<leader>Nf", "follow_link", "跟随链接")
				n("<leader>Nl", "link", "插入链接")
				n("<leader>NL", "links", "本文档的链接")
				n("<leader>Nb", "backlinks", "反向链接")
				-- 内容
				n("<leader>Nc", "toggle_checkbox", "切换 checkbox")
				n("<leader>Np", "properties", "属性")
				n("<leader>NT", "toc", "目录")
				n("<leader>Nk", "footnotes", "脚注")
				n("<leader>Nm", "bookmarks", "书签")
				-- 编辑当前笔记
				n("<leader>Nr", "rename", "重命名笔记")
				n("<leader>Ni", "paste_img", "粘贴图片")
				n("<leader>No", "open", "在 Obsidian 中打开")

				-- visual：选中文字 → 抽成新笔记 / 链接到已有笔记
				v("<leader>Nx", "extract_note", "把选中内容抽成笔记")
				v("<leader>Nl", "link", "把选中内容插入为链接")
			end,
		})
	end,
}
