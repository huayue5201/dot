-- 拼写检查：词典分层 / 文本 buffer 原生高亮 / 代码注释诊断
--
-- 分层（见各子模块顶部的「为什么」）：
--   dict.lua    词典：个人词 + 项目词（.nvim-spell/，可提交），add→spl 同步
--   diag.lua    找错：treesitter 的 @spell/@nospell 区间 → vim.spell.check → extmark 红线
--
-- 建议走原生 `z=`：`spellsuggest()` 约 30ms/次，只在按下时算一次，够用。
--
-- 两个关键点：
--   1. `cjk` 是 vim 内置的 «东亚洲字符不标红» 支持（:h spell-cjk），中文注释能忍全靠它；
--      光设 en_us 时「这是我的 neovim 配置」会整段标红。
--   2. 技术词（neovim / quicksort / DynamoDB）由 vim-dirtytalk 的词表补上，
--      见 lua/plugins/lang/dirtytalk.lua + M.build()（上游的 :DirtytalkUpdate 依赖 Vim 专有的
--      spellfile#WritableSpellDir()，Neovim 里没有这个函数，跑起来是 E117）。
--
-- 性能取舍（实测）：`vim.spell.check()` 约 0.3ms/行，可以随时跑；
-- `spellsuggest()` 约 30ms/次，绝不能绑到每个错词上（当年 spellwand.nvim 卡 2s 就是这么来的）。

local M = {}

local dict = require("feat.spell.dict")
local diag = require("feat.spell.diag")
local picker = require("ui.picker")

local SPELL_DIR = vim.fn.stdpath("config") .. "/spell"
local PROGRAMMING = "programming"
-- 超过这个行数不自动开原生高亮（整屏重绘时要按行检查）。
-- 不用字节数：中文一字 3 字节，按字节卡会把中文文档误伤成 5 万字就关。
-- 与 diag.MAX_LINES 同一个阈值：再大就连 extmark 那条路径也不跑了。
local AUTO_MAX_LINES = diag.MAX_LINES

-- 自动开 spell 的 filetype：写文档/提交信息才有意义
local TEXT_FT = {
	markdown = true,
	gitcommit = true,
	text = true,
	tex = true,
	asciidoc = true,
	rst = true,
	mail = true,
	norg = true,
}

-- dirtytalk 词表里不想要的（不写这些场景的文档）
M.blacklist = { "lorem-ipsum", "nerd-fonts" }

-- 首次建 en.utf-8.add 时的种子词。dirtytalk 只收大小写规范的形式（Neovim），
-- 而日常写的是小写 neovim，所以这些得单独加
local SEED_WORDS = {
	"neovim",
	"nvim",
	"lazyvim",
	"ripgrep",
	"telescope",
	"tokei",
	"tmux",
	"jujutsu",
	"jjlog",
	"nvimtree",
	"codecompanion",
	"yanky",
	"markdown",
	"codebase",
	"codeblock",
	"dotfiles",
	"runtimepath",
	"autocmd",
	"autocmds",
	"filetype",
	"filetypes",
	"keymap",
	"keymaps",
	"lspconfig",
	"treesitter",
	"which-key",
	"buffers",
	"subword",
	"visuals",
	"monorepo",
	"worktree",
	"worktrees",
}

---@param ft string
---@return boolean
function M.is_text(ft)
	return TEXT_FT[ft] == true
end

--- spelllang：programming 词典没生成前不要加，否则每个 buffer 报 E756
---@return string
function M.spelllang()
	local base = "en_us,cjk"
	if vim.fn.filereadable(SPELL_DIR .. "/" .. PROGRAMMING .. ".utf-8.spl") == 1 then
		return base .. "," .. PROGRAMMING
	end
	return base
end

--- 由 wordlists/*.words 生成 spell/programming.utf-8.spl（config 目录在 rtp 里，能被 spelllang 找到）
--- @param dir string vim-dirtytalk 的插件目录（build 时由 pack 传入）
function M.build(dir)
	local list = {}
	for _, file in ipairs(vim.fn.glob(dir .. "/wordlists/*.words", false, true)) do
		local name = vim.fn.fnamemodify(file, ":t:r")
		if not vim.tbl_contains(M.blacklist, name) then
			vim.list_extend(list, vim.fn.readfile(file))
		end
	end
	if #list == 0 then
		return vim.notify("dirtytalk 词表为空，跳过 build", vim.log.levels.WARN)
	end
	vim.fn.mkdir(SPELL_DIR, "p")
	local out = SPELL_DIR .. "/" .. PROGRAMMING
	local tmp = vim.fn.tempname()
	vim.fn.writefile(list, tmp)
	local ok, err = pcall(vim.cmd, ("silent mkspell! %s %s"):format(vim.fn.fnameescape(out), vim.fn.fnameescape(tmp)))
	vim.fn.delete(tmp)
	if not ok then
		vim.notify("mkspell 失败: " .. tostring(err), vim.log.levels.ERROR)
	end
end

--- 收词前先确认它确实「不合法」——`:SpellAll`/`zG` 取的是光标下的词，
--- 在 `this` 上按下去就把 this 收进词表了（还写进了可提交的项目词表）
--- 校验/小写/写盘统一在 `dict.add_checked` 里，这里只管提示。
--- @param word string
--- @param scope "project"|"global"
--- @param buf integer
--- @return boolean added
local function add_word(word, scope, buf)
	local added, file, actual, reason = dict.add_checked(word, scope, buf)
	if not added then
		if reason == "empty" then
			vim.notify("光标下没有单词", vim.log.levels.WARN)
		elseif reason == "valid" then
			vim.notify(("%s 已经是合法单词"):format(word), vim.log.levels.INFO)
		elseif reason == "exists" then
			vim.notify(("%s 已在词典里\n%s"):format(word, file), vim.log.levels.INFO)
		end
		return false
	end
	diag.update(buf)
	local where = actual == "project" and "项目词典" or "个人词典"
	local note = (scope == "project" and actual == "global") and "（没有项目根，已收进个人词典）" or ""
	vim.notify(("%s → %s%s\n%s"):format(word, where, note, file), vim.log.levels.INFO)
	return true
end

----------------------------------------------------------------------
-- :SpellAll —— 全 buffer 错词列表（原生只能 ]s 一个个跳）
----------------------------------------------------------------------

---@param buf integer
---@param hit feat.spell.hit
local function jump_to(buf, hit)
	if vim.api.nvim_get_current_buf() ~= buf then
		vim.api.nvim_set_current_buf(buf)
	end
	vim.api.nvim_win_set_cursor(0, { hit.lnum, hit.col })
end

function M.all()
	local buf = vim.api.nvim_get_current_buf()
	local hits = diag.scan(buf)
	if #hits == 0 then
		vim.notify("这个 buffer 没有拼写问题", vim.log.levels.INFO)
		return
	end

	-- 按词聚合：先看有多少种错词，而不是一屏重复条目
	local order, by_word = {}, {}
	for _, h in ipairs(hits) do
		local key = h.word:lower()
		local item = by_word[key]
		if not item then
			item = { word = h.word, count = 0, first = h }
			by_word[key] = item
			order[#order + 1] = item
		end
		item.count = item.count + 1
	end

	picker.pick({
		title = ("拼写问题 %d 处 / %d 词"):format(#hits, #order),
		items = order,
		text = function(it)
			return ("%3d× %s"):format(it.count, it.word)
		end,
		actions = {
			{
				key = "<C-q>",
				desc = "送进 quickfix",
				fn = function(_, ctx)
					ctx.close()
					local items = {}
					for _, h in ipairs(hits) do
						items[#items + 1] = {
							bufnr = buf,
							lnum = h.lnum,
							col = h.col + 1,
							text = h.word,
						}
					end
					vim.fn.setqflist({}, "r", { title = "Spell: " .. #items .. " 处", items = items })
					vim.cmd("copen")
				end,
			},
			{
				key = "a",
				desc = "收进项目词典",
				fn = function(it, ctx)
					ctx.close()
					add_word(it.word, "project", buf)
				end,
			},
			{
				key = "A",
				desc = "收进个人词典",
				fn = function(it, ctx)
					ctx.close()
					add_word(it.word, "global", buf)
				end,
			},
			{
				key = "i",
				desc = "本次忽略",
				fn = function(it, ctx)
					ctx.close()
					dict.ignore_in_session(it.word, true, buf)
					diag.update(buf)
				end,
			},
		},
		on_choose = function(it)
			jump_to(buf, it.first)
		end,
	})
end

----------------------------------------------------------------------
-- setup
----------------------------------------------------------------------

local group = vim.api.nvim_create_augroup("Spell", { clear = true })

function M.setup()
	-- 原生 z= 的建议条数上限（第二项）。spellsuggest 约 30ms/次，只在按下时算
	vim.opt.spellsuggest = "best,12"
	vim.opt.spelllang = M.spelllang()
	vim.opt.spellfile = dict.GLOBAL
	vim.fn.mkdir(SPELL_DIR, "p")
	if vim.fn.filereadable(dict.GLOBAL) == 0 then
		vim.fn.writefile(SEED_WORDS, dict.GLOBAL)
	end
	-- 启动时补上「上次退出前没来得及重建」的 .add.spl：
	-- zg 在当前会话里立刻生效（进内存词表），重启后才依赖 .spl；
	-- 外部手改了 add 文件的话，用 :SpellSync 手动重建。
	dict.sync_all()

	-- 全自动开关：文本类 buffer 用原生高亮（只查可见行），代码 buffer 用 extmark
	-- 红线查注释。'spell' 是窗口局部选项（:split 会继承、:b 不会重算），所以
	-- 每次 FileType / 进窗口都按 buffer 的 filetype 重算一次，不依赖手动开关。
	local function apply_spell(buf)
		local want = TEXT_FT[vim.bo[buf].filetype] == true and vim.api.nvim_buf_line_count(buf) <= AUTO_MAX_LINES
		if vim.wo.spell ~= want then
			vim.wo.spell = want
		end
	end

	vim.api.nvim_create_autocmd("FileType", {
		group = group,
		callback = function(args)
			local buf = args.buf
			if vim.bo[buf].buftype ~= "" then
				return
			end
			-- 代码 buffer 也挂上词典：这样 z= / :SpellAll 里也能用项目词
			dict.attach(buf)
			vim.bo[buf].spelllang = M.spelllang()
			if TEXT_FT[vim.bo[buf].filetype] then
				-- camel：只在文档里拆驼峰（DynamicConfig → Dynamic + Config），代码里拆了反而更吵
				vim.bo[buf].spelloptions = "camel"
			end
			apply_spell(buf)
			diag.update(buf)
		end,
	})

	vim.api.nvim_create_autocmd({ "BufEnter", "WinEnter" }, {
		group = group,
		callback = function(args)
			local buf = args.buf
			if not vim.api.nvim_buf_is_valid(buf) or vim.bo[buf].buftype ~= "" then
				return
			end
			apply_spell(buf)
			-- 隐藏 buffer 没有窗口可问 'spell'，只有进窗口时才值得重画
			diag.schedule(buf)
		end,
	})

	vim.api.nvim_create_autocmd({ "TextChanged", "TextChangedI", "InsertLeave", "BufWritePost" }, {
		group = group,
		callback = function(args)
			if vim.bo[args.buf].buftype ~= "" then
				return
			end
			diag.schedule(args.buf)
		end,
	})

	-- 手动 :set spell / :set nospell（或别的模块改窗口选项）后立刻二选一，
	-- 否则会有一段时间原生高亮和 extmark 同时画同一条线
	vim.api.nvim_create_autocmd("OptionSet", {
		group = group,
		pattern = "spell",
		callback = function()
			diag.schedule(0)
		end,
	})

	vim.api.nvim_create_autocmd({ "BufDelete", "BufWipeout" }, {
		group = group,
		callback = function(args)
			diag.detach(args.buf)
		end,
	})

	vim.api.nvim_create_user_command("SpellAll", M.all, { desc = "列出本 buffer 的拼写问题" })
	vim.api.nvim_create_user_command("SpellSync", function()
		dict.sync(dict.GLOBAL, true)
		local proj = dict.project_file(0)
		if proj then
			dict.sync(proj, true)
		end
		vim.notify("词典已重建", vim.log.levels.INFO)
	end, { desc = "重建 .add.spl" })
	vim.api.nvim_create_user_command("SpellAdd", function(args)
		local word = args.args
		local scope = args.bang and "global" or "project"
		if word == "" then
			word = vim.fn.expand("<cword>")
		end
		add_word(word, scope, 0)
	end, { nargs = "?", bang = true, desc = "收词（默认项目词典，! 收个人词典）" })

	-- 覆盖原生 zg：它直接往 spellfile 追加，不校验、不小写，会和 dict.add 写出两种格式
	vim.keymap.set("n", "zg", function()
		add_word(vim.fn.expand("<cword>"), "project", 0)
	end, { desc = "收词进项目词典" })
	vim.keymap.set("n", "zG", function()
		add_word(vim.fn.expand("<cword>"), "global", 0)
	end, { desc = "收词进个人词典" })
	-- 原生 zw 会往 spellfile 追加 "#word"：项目词典还不存在时直接
	-- E484: Can't open file；光标不在词上时则是 E349。改为只影响本次会话。
	vim.keymap.set("n", "zw", function()
		local word = vim.fn.expand("<cword>")
		if word == "" then
			return vim.notify("光标下没有单词", vim.log.levels.WARN)
		end
		dict.ignore_in_session(word, false, 0)
		diag.update(0)
		vim.notify(("本次会话标记为错词：%s（不写词表）"):format(word), vim.log.levels.INFO)
	end, { desc = "本次会话标记为错词" })
	-- 不能用 <leader>za：feat/table_align.lua 后加载，会把它覆盖成 TableAlign
	vim.keymap.set("n", "<leader>zk", M.all, { desc = "拼写问题列表" })
end

M.dict = dict
M.diag = diag

return M
