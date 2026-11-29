-- 拼写词典分层：个人词 + 项目词（可提交，团队共享）
--
-- 为什么不用插件：`'spellfile'` 本身就是**逗号分隔的列表**，Vim 会把列表里所有
-- add 文件叠加加载，而 `zg` 写入的是列表里第一个「可写」的文件（实测：第一项
-- 的目录存在但文件不存在时，Vim 会自动创建）。于是「项目词优先、个人词兜底」
-- 零成本到手：
--
--   <config>/spell/en.utf-8.add        个人长期词（跨项目）
--   <repo>/.nvim-spell/en.utf-8.add    项目词（建议进 git，全组受益）
--
-- 三个容易踩的点：
--   1. add 文件对拼写检查**不直接生效**，必须有同名 .spl（mkspell 产物），
--      并且要重新读一遍词典才进内存（`setlocal spelllang=` 同值重新赋值会触发）。
--      收词流程：写 add → mkspell → 重载，全部在 write_words 里同步完成。
--   2. 别再用 `:spellgood`/`:spellwrong` 收词：它们会**直接改写 'spellfile'**
--      （追加到第一个可写文件、绕过排序去重、global 词可能写进项目词典），
--      这就是「两个写盘路径打架」的根源。只在需要「本次会话生效」时用
--      M.ignore_in_session()（写进会话临时词表，不落盘）。
--   3. 词条只存小写（normalize）：`spelloptions=camel` 会把 DynamicConfig 拆成
--      Dynamic+Config 分别查，词典里塞 "DynamicConfig" 是不起作用的。

local M = {}

local SPELL_DIR = vim.fn.stdpath("config") .. "/spell"
M.GLOBAL = SPELL_DIR .. "/en.utf-8.add"
-- 项目词表目录：放仓库根下，和 .git 同级，方便提交
M.PROJECT_DIR = ".nvim-spell"
M.ADD_FILE = "en.utf-8.add"

-- 认项目根用的标记；只用最通用的几个，避免 monorepo 里认到奇怪的地方
local ROOT_MARKERS = { ".git", "package.json", "Cargo.toml", "pyproject.toml", "go.mod" }

---@type table<string, string|false>
local root_cache = {}

--- 当前 buffer 所属项目根（结果按目录缓存，含「没有」这个结论）
---@param buf? integer
---@return string|nil
function M.root(buf)
	local name = vim.api.nvim_buf_get_name(buf or 0)
	local dir = name ~= "" and vim.fs.dirname(name) or vim.fn.getcwd()
	if not dir or dir == "" then
		return nil
	end
	local cached = root_cache[dir]
	if cached ~= nil then
		return cached or nil
	end
	local ok, root = pcall(vim.fs.root, dir, ROOT_MARKERS)
	root = ok and root or nil
	root_cache[dir] = root or false
	return root
end

--- 项目词表路径（不一定存在，`zg` 时才创建）
---@param buf? integer
---@return string|nil
function M.project_file(buf)
	local root = M.root(buf)
	if not root then
		return nil
	end
	return root .. "/" .. M.PROJECT_DIR .. "/" .. M.ADD_FILE
end

--- 'spellfile' 用的文件列表：项目（可写在前）→ 个人
---@param buf? integer
---@return string[] files
---@return string joined
function M.files(buf)
	local files = {}
	local proj = M.project_file(buf)
	if proj then
		files[#files + 1] = proj
	end
	files[#files + 1] = M.GLOBAL
	return files, table.concat(files, ",")
end

--- 读一个 add 文件的词（小写化后的集合）
---@param file string
---@return table<string, true>
function M.words(file)
	local set = {}
	if vim.fn.filereadable(file) == 0 then
		return set
	end
	for _, line in ipairs(vim.fn.readfile(file)) do
		local w = vim.trim(line)
		if w ~= "" then
			set[w:lower()] = true
		end
	end
	return set
end

--- 项目词 + 个人词的合集（判断「这词我已经收过了吗」）
---@param buf? integer
---@return table<string, true>
function M.known(buf)
	local set = M.words(M.GLOBAL)
	local proj = M.project_file(buf)
	if proj then
		for w in pairs(M.words(proj)) do
			set[w] = true
		end
	end
	return set
end

--- 词条归一化：只存小写。Vim 允许首字母大写匹配小写词条，camel 拆出来的
--- 子词也全是小写 —— 存原样只会让「词典认识 Dynamic 但不认识 DynamicConfig」
--- 这类半吊子状态出现。
---@param word string
---@return string
local function normalize(word)
	return vim.trim(word or ""):lower()
end

--- 这个词 Vim 认为已经合法吗（不是 bad/rare）
---@param word string
---@return boolean
function M.valid(word)
	local ok, res = pcall(vim.spell.check, normalize(word))
	return ok and (#res == 0 or (res[1][2] ~= "bad" and res[1][2] ~= "rare"))
end

--- mkspell 的产物只有重新读一遍词典才会进内存。`:spellgood`/`:spellwrong`
--- 也能立刻生效，但它们会**直接改写 spellfile**（追加到第一个可写的 add 文件、
--- 绕过排序去重、global 词也可能写进项目词典）—— 那才是两个写盘路径打架的根源。
local function reload_spell()
	for _, win in ipairs(vim.api.nvim_list_wins()) do
		vim.api.nvim_win_call(win, function()
			if vim.wo.spell and vim.o.spelllang ~= "" then
				-- 重新赋值就算值没变也会重读 spellfile
				vim.cmd("silent! noautocmd setlocal spelllang=" .. vim.o.spelllang)
			end
		end)
	end
end

--- 一次 writefile 收一批词：去重、排序、按 mtime 重建 .spl、重新加载词典
--- @param list string[]
--- @param scope "project"|"global"
--- @param buf? integer
--- @return integer added 真正新写入的条数（已存在的词不算）
--- @return string file
--- @return "project"|"global" actual 实际写入的词典（无项目根时降级为个人词典）
local function write_words(list, scope, buf)
	local file, actual = M.GLOBAL, "global"
	if scope == "project" then
		local proj = M.project_file(buf or 0)
		if proj then
			file, actual = proj, "project"
		end
	end
	vim.fn.mkdir(vim.fs.dirname(file), "p")

	local lines = vim.fn.filereadable(file) == 1 and vim.fn.readfile(file) or {}
	local seen = {}
	for _, line in ipairs(lines) do
		seen[normalize(line)] = true
	end
	local fresh = {}
	for _, word in ipairs(list) do
		word = normalize(word)
		if word ~= "" and not seen[word] then
			seen[word] = true
			lines[#lines + 1] = word
			fresh[#fresh + 1] = word
		end
	end
	if #fresh == 0 then
		return 0, file, actual
	end
	table.sort(lines, function(a, b)
		return a:lower() < b:lower()
	end)
	local ok, err = pcall(vim.fn.writefile, lines, file)
	if not ok then
		vim.notify("写词典失败: " .. tostring(err), vim.log.levels.ERROR)
		return 0, file, actual
	end
	-- add 文件本身不会立刻被读：重建 .spl 后重新加载词典
	M.sync(file)
	reload_spell()
	return #fresh, file, actual
end

--- 往 add 文件里加词（去重；文件按字母序维护，diff 好看、合并冲突少）
---@param word string
---@param scope "project"|"global"
---@param buf? integer
---@return boolean added 这次真的写进去了（已存在返回 false）
---@return string file
function M.add(word, scope, buf)
	local n, file = write_words({ word }, scope, buf)
	return n > 0, file
end

--- 手动收词的统一入口：校验（别把 this 收进可提交的词表）→ 小写 → 写盘
---@param word string
---@param scope "project"|"global"
---@param buf? integer
---@return boolean added
---@return string|nil file
---@return "project"|"global" actual
---@return "valid"|"exists"|"empty"|nil reason 没加进去时的原因
function M.add_checked(word, scope, buf)
	word = normalize(word)
	local actual = (scope == "project" and M.project_file(buf or 0)) and "project" or "global"
	if word == "" then
		return false, nil, actual, "empty"
	end
	-- 先查「收过没有」：spell.check 走的是已加载的词典（可能还没重载），
	-- 用它判断会把「已在词典里」误报成「合法单词」或干脆漏判
	if M.known(buf)[word] then
		return false, nil, actual, "exists"
	end
	if M.valid(word) then
		return false, nil, actual, "valid"
	end
	local n, file, written = write_words({ word }, scope, buf)
	if n == 0 then
		return false, file, written, "exists"
	end
	return true, file, written
end

--- `:spellgood`/`:spellwrong` 会写盘的替身：把词塞进内存词表，不碰用户词典
--- 两个坑：
---   1. 'spellfile' 是 **buffer 局部**选项，改 `vim.o.spellfile` 只动全局默认值，
---      buffer 自己的值还在，spellgood 照样写项目词典。
---   2. 项目词典还不存在时（`.nvim-spell` 尚未创建），spellgood 打开文件失败直接
---      `E484: Can't open file`。
--- 所以：临时把本 buffer 的 'spellfile' 指到一个**已存在**的会话临时文件上，
--- 让 Vim 把词写进那个丢弃文件（内存词表同时更新），再恢复原值。
local SESSION_FILE = vim.fn.stdpath("cache") .. "/spell-session/en.utf-8.add"

local function session_file()
	if vim.fn.filereadable(SESSION_FILE) == 0 then
		vim.fn.mkdir(vim.fs.dirname(SESSION_FILE), "p")
		vim.fn.writefile({}, SESSION_FILE)
	end
	return SESSION_FILE
end

--- 让一个词在**本次会话**里生效/失效，不落盘到真实词典
---@param word string
---@param good boolean true=当作合法词，false=当作错词
---@param buf? integer
---@return boolean ok
function M.ignore_in_session(word, good, buf)
	buf = (buf and buf > 0) and buf or vim.api.nvim_get_current_buf()
	local saved = vim.bo[buf].spellfile
	vim.bo[buf].spellfile = session_file()
	local ok = pcall(vim.cmd, (good and "silent! spellgood " or "silent! spellwrong ") .. vim.fn.fnameescape(word))
	vim.bo[buf].spellfile = saved
	return ok
end

--- add 文件 → .spl（过 mtime 检查；force 时强制重建）
--- mkspell 是同步命令，但 add 文件通常只有几百行（<10ms），不值得为它上异步。
---@param file string
---@param force? boolean
---@return boolean rebuilt
function M.sync(file, force)
	if vim.fn.filereadable(file) == 0 or vim.fn.getfsize(file) <= 0 then
		return false
	end
	local spl = file .. ".spl"
	if not force then
		local add_mtime, spl_mtime = vim.fn.getftime(file), vim.fn.getftime(spl)
		if spl_mtime ~= -1 and add_mtime <= spl_mtime then
			return false
		end
	end
	local ok, err = pcall(vim.cmd, ("silent! mkspell! %s %s"):format(vim.fn.fnameescape(spl), vim.fn.fnameescape(file)))
	if not ok then
		vim.notify("mkspell 失败: " .. tostring(err), vim.log.levels.WARN)
		return false
	end
	return true
end

--- 所有已知 add 文件（个人 + 缓存里出现过的项目词表）都同步一遍
function M.sync_all()
	M.sync(M.GLOBAL)
	for _, root in pairs(root_cache) do
		if root then
			M.sync(root .. "/" .. M.PROJECT_DIR .. "/" .. M.ADD_FILE)
		end
	end
end

--- 把词典路径挂到 buffer 上（spelllang 由 init 统一管）
---@param buf integer
function M.attach(buf)
	local _, joined = M.files(buf)
	vim.bo[buf].spellfile = joined
end

return M
