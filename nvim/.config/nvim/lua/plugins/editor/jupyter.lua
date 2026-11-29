-- https://github.com/sheng-tse/jupynvim
--
-- 直接在 Neovim 里开 .ipynb：cells 渲染成带边框的块、输出内联（文本/错误/PNG/GIF）、
-- 真 Jupyter kernel 走 ZMQ wire protocol（Rust 后端，不需要 pynvim / jupyter_client）、
-- LSP 按 code cell 行范围收窄诊断。图片走 Kitty graphics 的 Unicode placeholder，
-- 所以需要 Ghostty 1.3+ / kitty 这类终端；nvim 0.12 才保证图像写入跟屏幕刷新同序。
--
-- 二进制：jupynvim-core + libjupynvim 从 GitHub release 下载（SHA256 校验）。
-- 这里挂 build 钩子，首次安装 / 版本变了自动跑 install.lua；也可以手动 :JupynvimInstall。
-- 国内网络可用 JUPYNVIM_RELEASE_BASE 指到镜像（<base>/<tag>/<asset>）。
-- 远程（SSH）相关的键位借用在没连远端时是纯噪音，全部关掉（各给个空表）。
--
-- 中文 desc：setup 的 keymaps 表只能改 Keymaps.attach 注册的那批（<leader>n* /
-- <S-CR> / ]c …）。cell 命令模式（Esc 之后那一层：j/k/dd/gg/G/o/a/b/p/yy/i …）
-- 的 desc 是插件源码里写死的英文，这里不动源码，等 buffer 挂完再说一遍中文
-- desc（复用原 callback，行为不变），见文件末尾的 retitle。
return {
	"sheng-tse/jupynvim",
	-- 本地 fork（上游 7f35c22 + 诊断映射修复）：~/neovim-plugins/jupynvim。
	-- dir 优先于仓库名，dev 目录直接进 rtp，改完重启即生效。
	dir = "~/neovim-plugins/jupynvim",
	-- 只补二进制，不做版本同步：本地 fork 的 build 若无条件跑 install.lua，
	-- 每次源码变更都会重新尝试从 GitHub release 下载（离线时还会转 cargo 编译）。
	build = function(plugin)
		local rel = plugin.dir .. "/core/target/release"
		local has_core = vim.uv.fs_stat(rel .. "/jupynvim-core") ~= nil
		local has_lib = #vim.fs.find(function(name)
			return name:match("^libjupynvim%.")
		end, { path = rel, type = "file" }) > 0
		if has_core and has_lib then
			return
		end
		dofile(plugin.dir .. "/lua/jupynvim/install.lua").run({ dir = plugin.dir })
	end,
	config = function()
		require("jupynvim").setup({
			log_level = "info",
			-- placeholder：图锚定在 buffer 文本上，滚动时跟着走（GIF 也靠它）
			image_renderer = "placeholder",
			image_rows = 16,
			image_cols = 48,

			keymaps = {
				-- 这些默认键位只改中文描述（lhs/mode 不动）
				run_advance = { desc = "运行 cell 并选中下一个" }, -- <S-CR>
				run_stay = { desc = "运行 cell（停留）" }, -- <C-CR>
				next_cell = { desc = "下一个 cell" }, -- ]c
				prev_cell = { desc = "上一个 cell" }, -- [c
				next_image = { desc = "下一张图" }, -- ]i
				prev_image = { desc = "上一张图" }, -- [i
				enter_output_dn = { desc = "跳到下方输出" }, -- <C-j>
				enter_output_up = { desc = "跳回上方源代码" }, -- <C-k>
				open_link = { desc = "打开链接" }, -- gx
				-- 执行
				run_advance_alt = { lhs = "<leader>nr", desc = "跑 cell 并选中下一个" },
				run_all = { lhs = "<leader>nR", desc = "运行全部 cell" },
				run_above = { lhs = "<leader>nA", desc = "运行上方全部 cell" },
				run_below = { lhs = "<leader>nB", desc = "运行下方全部 cell" },
				-- cell 编辑
				add_above = { lhs = "<leader>na", desc = "在上方插入 cell" },
				add_below = { lhs = "<leader>nb", desc = "在下方插入 cell" },
				delete_cell = { lhs = "<leader>nd", desc = "删除 cell" },
				move_up = { lhs = "<leader>nk", desc = "上移 cell" },
				move_down = { lhs = "<leader>nj", desc = "下移 cell" },
				to_markdown = { lhs = "<leader>nm", desc = "转为 markdown cell" },
				to_code = { lhs = "<leader>ny", desc = "转为 code cell" },
				-- 输出
				expand_output = { lhs = "<leader>no", desc = "展开/折叠截断的输出" },
				hide_output = { lhs = "<leader>nO", desc = "显示/隐藏 cell 输出" },
				limit_output = { lhs = "<leader>nl", desc = "限制输出显示行数" },
				clear_output = { lhs = "<leader>nc", desc = "清除当前 cell 输出" },
				clear_all = { lhs = "<leader>nC", desc = "清除全部输出" },
				-- 图片
				save_image = { lhs = "<leader>nI", desc = "保存 cell 图片" },
				delete_image = { lhs = "<leader>nD", desc = "删除 cell 图片" },
				refresh = { lhs = "<leader>nL", desc = "刷新 notebook 显示" },
				-- kernel
				pick_kernel = { lhs = "<leader>nK", desc = "选择 kernel" },
				start_kernel = { lhs = "<leader>ns", desc = "启动 kernel" },
				stop_kernel = { lhs = "<leader>nS", desc = "停止 kernel" },
				interrupt_kernel = { lhs = "<leader>ni", desc = "中断 kernel" },
				restart_kernel = { lhs = "<leader>nx", desc = "重启 kernel" },
			},

			-- 不连远端，就别让插件借这几个键（<c-/> 是 cash 的，<leader>e/E 是资源管理器）
			explorer_keys = {},
			explorer_cwd_keys = {},
			terminal_keys = {},
			pick_keys = { files = {}, grep = {} },
		})

		-- ── cell 命令模式的中文 desc ──────────────────────────────────
		-- 这批映射由 jupynvim/notebook/cellmode.lua 在 attach 时注册，desc 写死在
		-- 源码里（"jupynvim: next cell" …），setup 的 keymaps 表改不到。
		-- 做法：attach（在 BufReadCmd 里）跑完、BufEnter 时，用 maparg 取回原
		-- callback 原样重注册一遍，只换 desc。不改插件源码，也不改任何行为。
		local cell_desc = {
			j = "下一个 cell",
			k = "上一个 cell",
			["<Down>"] = "下一个 cell",
			["<Up>"] = "上一个 cell",
			gg = "第一个 cell",
			G = "最后一个 cell",
			dd = "删除 cell（u 可撤销）",
			u = "撤销删除的 cell",
			U = "撤销上次修改（输出插行后慎用）",
			yy = "复制整个 cell",
			p = "粘贴到下方",
			P = "粘贴到上方",
			a = "上方插入 cell",
			b = "下方插入 cell",
			["<CR>"] = "编辑 cell",
			i = "编辑 cell",
			I = "编辑 cell（行首）",
			A = "编辑 cell（行尾）",
			o = "编辑 cell（下方新行）",
			O = "编辑 cell（上方新行）",
			["<Esc>"] = "回 cell 命令模式 / 清搜索高亮",
			["<LeftRelease>"] = "打开鼠标下的链接",
			["}"] = "cell 内跳过段落",
			["{"] = "cell 内回退段落",
			[")"] = "cell 内跳过句子",
			["("] = "cell 内回退句子",
		}

		local function retitle(buf)
			if not vim.api.nvim_buf_is_valid(buf) then
				return
			end
			-- 用 nvim_buf_get_keymap（maparg 的 buffer 字段不是 bufnr）；它会把全局映射
			-- 也算进来，所以按 buf 字段过滤，只改插件在这个 buffer 里注册的那些
			local live = {}
			for _, m in ipairs(vim.api.nvim_buf_get_keymap(buf, "n")) do
				if m.buf == buf and (m.callback or (m.rhs and m.rhs ~= "")) then
					live[m.lhs] = m
				end
			end
			for lhs, text in pairs(cell_desc) do
				local m = live[lhs]
				if m and m.desc ~= text then
					vim.keymap.set("n", lhs, m.callback or m.rhs, {
						buffer = buf,
						silent = m.silent == 1,
						nowait = m.nowait == 1,
						expr = m.expr == 1,
						remap = m.noremap == 0,
						desc = text,
					})
				end
			end
		end

		-- retitle 的时机：BufEnter 不可靠（实测早于 attach），所以在配置端把
		-- cellmode.attach 包一层：映射一注完就立刻改 desc。只动运行时的函数引用，
		-- 不碰插件源码。拿不到模块时退回 BufEnter。
		local hooked = false
		do
			local ok, cellmode = pcall(require, "jupynvim.notebook.cellmode")
			if ok and type(cellmode) == "table" and type(cellmode.attach) == "function" then
				local attach = cellmode.attach
				cellmode.attach = function(buf, ...)
					local r = attach(buf, ...)
					retitle(buf)
					return r
				end
				hooked = true
			end
		end

		if not hooked then
			vim.api.nvim_create_autocmd("BufEnter", {
				group = vim.api.nvim_create_augroup("jupynvim_desc_zh", { clear = true }),
				pattern = "*.ipynb",
				callback = function(ev)
					vim.schedule(function()
						retitle(ev.buf)
					end)
				end,
			})
		end
	end,
}
