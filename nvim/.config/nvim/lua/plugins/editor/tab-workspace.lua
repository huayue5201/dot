-- https://github.com/huayue5201/tab-workspace.nvim
-- 一个 tab 一个项目，工作空间是项目的分组：buffer 归属、cwd、多根、LSP 生命周期、本地配置、快照。
-- 插件本身不认识本仓库的 bufferline / lsp_ext，二者的差异都由这里的回调提供。

return {
	dir = "~/neovim-plugins/tab-workspace.nvim",
	config = function()
		-- 本仓库原来的 marker 列表（插件默认只留通用 marker）
		local root_markers = {
			".git",
			".hg",
			".emmyrc.json",
			".luarc.json",
			"stylua.toml",
			"selene.toml",
			".env.lua",
			"nvim-pack-lock.json",
			"pyproject.toml",
			"setup.py",
			"setup.cfg",
			"requirements.txt",
			"Cargo.toml",
			"go.mod",
			"package.json",
			"deno.json",
			"tsconfig.json",
			"Makefile",
			"CMakeLists.txt",
			"flake.nix",
			"compose.yaml",
			"docker-compose.yml",
			"Justfile",
		}

		--- bufferline 的重绘入口：插件只负责改 buflisted，怎么重绘由宿主决定。
		local function on_change()
			local bl = package.loaded["bufferline"]
			if type(bl) == "table" and type(bl.redraw) == "function" then
				bl.redraw()
				return
			end
			vim.schedule(function()
				pcall(vim.cmd, "redrawtabline")
			end)
		end

		--- lsp_ext.servers 的「按项目启停」；没装时退回 Neovim 全局判断。
		local function is_server_enabled(name, bufnr)
			local ok, servers = pcall(require, "lsp_ext.servers")
			if ok and type(servers.is_enabled) == "function" then
				local okk, enabled = pcall(servers.is_enabled, name, bufnr)
				if okk and enabled ~= nil then
					return enabled ~= false
				end
			end
			local okk, enabled = pcall(vim.lsp.is_enabled, name)
			return okk and enabled == true
		end

		require("tab_workspace").setup({
			auto_root = true,
			root_markers = root_markers,
			-- 本仓库依赖 .nvim.lua 的独占语义（exrc 只在启动时扫一次且不可回滚）
			takeover_exrc = true,
			is_server_enabled = is_server_enabled,
			on_change = on_change,
		})

		local store = require("tab_workspace.store")

		-- 会话键位：快照按 tab / 项目存，不再有「全局会话」概念
		vim.keymap.set("n", "<leader>lss", function()
			store.save_tab()
		end, { desc = "快照: 保存当前项目" })
		vim.keymap.set("n", "<leader>lst", function()
			require("tab_workspace").save_session()
		end, { desc = "会话: 保存全部工作空间" })
		vim.keymap.set("n", "<leader>lsd", function()
			require("tab_workspace").delete_session()
		end, { desc = "会话: 删除已存工作空间" })

		-- autosave（定时器 + VimLeavePre + 切 tab），不再需要归属校验：
		-- 每个项目一个快照文件，跨项目写不会互相覆盖。
		require("tab_workspace.session_guard").setup_autosave({ interval = 60, notify = false })

		-- 恢复快照后：确保 todo2 已 setup，并补渲染当前 tab 的 buffer。
		-- 恢复期间 eventignore 会吞掉 BufRead；tcd 又在 buffer 载入之后才生效，
		-- 所以必须等 post_load（各 tab cwd 已就位）再渲染，否则 store 会绑到错的目录。
		store.on_post_load(function()
			vim.schedule(function()
				local ok, todo2 = pcall(require, "todo2")
				if not ok then
					return
				end
				if not todo2.is_setup() then
					pcall(todo2.setup, vim.g.todo2_config or {})
				end
				local ok_render, autocmds = pcall(require, "todo2.autocmds")
				if not ok_render then
					return
				end
				for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
					local buf = vim.api.nvim_win_get_buf(win)
					if not vim.b[buf].todo2_rendered and vim.bo[buf].buftype == "" then
						pcall(autocmds.render_buffer, buf)
					end
				end
			end)
		end)
	end,
}
