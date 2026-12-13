-- File: nvim/.config/nvim/lua/boot/autocmds.lua

-- 进入真实文件时，清理残留的空 [No Name] buffer（nvim 无参启动/旧 tab 留下的）
local function is_empty_scratch(b)
	return vim.api.nvim_buf_is_valid(b)
		and vim.api.nvim_buf_get_name(b) == ""
		and vim.bo[b].buftype == ""
		and not vim.bo[b].modified
		and vim.api.nvim_buf_line_count(b) == 1
		and vim.api.nvim_buf_get_lines(b, 0, -1, false)[1] == ""
end

-- 白名单：这些是侧栏/UI buffer，进入它们绝不能触发清理。
-- 否则在侧栏开分屏的过程中删掉空 buffer，会把侧栏挤成全窗口
-- （实测 <leader>ef 打开 neo-tree 时会发生）。
local cleanup_skip_filetypes = {
	"alpha",
	"dashboard",
	"grug-far",
	"help",
	"neo-tree",
	"NvimTree",
	"sqmeow-drawer",
	"todo2drawer",
	"Trouble",
}

-- buffer 是否正在某个窗口里显示；正在显示的空 buffer 不删，避免窗口布局被破坏
local function is_buffer_visible(b)
	for _, win in ipairs(vim.api.nvim_list_wins()) do
		if vim.api.nvim_win_get_buf(win) == b then
			return true
		end
	end
	return false
end

vim.api.nvim_create_autocmd("BufEnter", {
	group = vim.api.nvim_create_augroup("DropEmptyBuffers", { clear = true }),
	desc = "进入命名文件后删除残留的无名空 buffer",
	callback = function(args)
		-- 会话恢复中（mksession / `:restart`）：session 脚本自己在 prologue 末尾执行
		-- `bwipe <启动空 buffer>`，这里抢先删掉它会让那句 bwipe 报 E517。
		if vim.g.SessionLoad == 1 then
			return
		end
		-- 只对「真实文件」触发：无名、特殊 buftype、白名单侧栏一律跳过
		if
			vim.api.nvim_buf_get_name(args.buf) == ""
			or vim.bo[args.buf].buftype ~= ""
			or vim.tbl_contains(cleanup_skip_filetypes, vim.bo[args.buf].filetype)
		then
			return
		end
		for _, b in ipairs(vim.api.nvim_list_bufs()) do
			if b ~= args.buf and not is_buffer_visible(b) and is_empty_scratch(b) then
				vim.api.nvim_buf_delete(b, { force = false })
			end
		end
	end,
})

-- 拼写词典的 .add → .add.spl 同步见 lua/feat/spell/init.lua（启动时 sync_all，其余用 :SpellSync）

-- Scale windows with the screen, which Nvim only offers as `wincmd =`.

local aug = vim.api.nvim_create_augroup("Resize", { clear = true })

---@type table<integer, table<integer, [number, number]>>
local tab_ratios = {}
local cols, lines = vim.o.columns, vim.o.lines
local applying = false

---@param tab integer
---@return integer[] wins, integer width, integer height
local function layout(tab)
	local wins = {}
	local top, left = math.huge, math.huge
	local bottom, right = 0, 0

	for _, win in ipairs(vim.api.nvim_tabpage_list_wins(tab)) do
		if vim.api.nvim_win_get_config(win).relative == "" then
			local pos = vim.api.nvim_win_get_position(win)
			wins[#wins + 1] = win
			top = math.min(top, pos[1])
			left = math.min(left, pos[2])
			bottom = math.max(bottom, pos[1] + vim.api.nvim_win_get_height(win))
			right = math.max(right, pos[2] + vim.api.nvim_win_get_width(win))
		end
	end

	return wins, math.max(1, right - left), math.max(1, bottom - top)
end

local function capture_ratios()
	if applying or vim.o.columns ~= cols or vim.o.lines ~= lines then
		return
	end

	local tab = vim.api.nvim_get_current_tabpage()
	local wins, width, height = layout(tab)
	local ratios = {}
	for _, win in ipairs(wins) do
		ratios[win] = {
			vim.api.nvim_win_get_width(win) / width,
			vim.api.nvim_win_get_height(win) / height,
		}
	end
	tab_ratios[tab] = ratios
end

capture_ratios()

vim.api.nvim_create_autocmd({ "WinResized", "TabEnter" }, {
	group = aug,
	callback = capture_ratios,
})

vim.api.nvim_create_autocmd("VimResized", {
	group = aug,
	callback = function()
		applying = true
		for tab, ratios in pairs(tab_ratios) do
			if vim.api.nvim_tabpage_is_valid(tab) then
				local wins, width, height = layout(tab)
				for _, win in ipairs(wins) do
					local ratio = ratios[win]
					if ratio then
						pcall(
							vim.api.nvim_win_resize,
							win,
							math.max(1, math.floor(ratio[1] * width + 0.5)),
							math.max(1, math.floor(ratio[2] * height + 0.5))
						)
					end
				end
			else
				tab_ratios[tab] = nil
			end
		end
		cols, lines = vim.o.columns, vim.o.lines
		vim.schedule(function()
			applying = false
		end)
	end,
})

vim.cmd([[
		function! YankShift()
		for i in range(9, 1, -1)
		call setreg(i, getreg(i - 1))
		endfor
		endfunction

		autocmd TextYankPost * if v:event.operator == 'y' | call YankShift() | endif
		autocmd TextYankPost * silent! lua vim.hl.hl_op {higroup='Visual', timeout=300}
		autocmd TextPutPost  * silent! lua vim.hl.hl_op {higroup='Visual', timeout=300}
]])

vim.api.nvim_create_autocmd("InsertEnter", {
	callback = function()
		if vim.v.hlsearch == 1 then
			vim.v.hlsearch = 0
		end
	end,
})

-- 新建文件时套用配置目录下的模板：<config>/templates/skeleton.<ext>
-- （即 ~/.config/nvim/templates/，随 dotfiles 一起管理，换机器无需额外同步）
-- 同时写入 .html 时刷新模板里的 Last modified
do
	local tpl_dir = vim.fn.stdpath("config") .. "/templates"
	local aug = vim.api.nvim_create_augroup("FileSkeleton", { clear = true })
	vim.api.nvim_create_autocmd("BufNewFile", {
		group = aug,
		pattern = "*",
		callback = function(args)
			local ext = vim.fn.fnamemodify(args.file, ":e")
			if ext == "" then
				return
			end
			local tpl = tpl_dir .. "/skeleton." .. ext
			if vim.fn.filereadable(tpl) == 1 then
				vim.cmd("silent 0read " .. vim.fn.fnameescape(tpl))
			end
		end,
	})
	vim.api.nvim_create_autocmd({ "BufWritePre", "FileWritePre" }, {
		group = aug,
		pattern = "*.html",
		callback = function()
			local l = math.min(vim.api.nvim_buf_line_count(0), 20)
			local stamp = os.date("%Y %b %d %H:%M")
			for i = 1, l do
				local line = vim.api.nvim_buf_get_lines(0, i - 1, i, false)[1]
				if line:find("Last modified: ", 1, true) then
					-- 只替换时间戳，保留行尾的 "-->"; 没有注释尾就整段替换
					local new, n = line:gsub("(Last modified: ).-%-%->", "%1" .. stamp .. " -->")
					if n == 0 then
						new = (line:gsub("(Last modified: ).*", "%1" .. stamp))
					end
					vim.api.nvim_buf_set_lines(0, i - 1, i, false, { new })
				end
			end
		end,
	})
end
