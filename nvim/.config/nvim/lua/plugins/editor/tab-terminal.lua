-- https://github.com/huayue5201/tab-terminal.nvim
-- 一个 tab 一组终端：底部 panel + winbar 标签 + 右侧全局终端侧栏。
-- 插件本身不认识 tab_workspace：工作区名 / 新终端目录都由这里的回调提供。
return {
	dir = "~/neovim-plugins/tab-terminal.nvim",
	config = function()
		--- 新终端目录：当前 buffer 所属的根（多根工作区里可能是辅助根）；
		--- 没有文件时返回 nil，插件回落到该 tab 的 cwd。
		local function term_cwd(tab)
			local ok, ws = pcall(require, "tab_workspace")
			if not ok then
				return nil
			end
			local name = vim.api.nvim_buf_get_name(vim.api.nvim_get_current_buf())
			if name == "" then
				return nil
			end
			local ok_root, dir = pcall(ws.find_root, tab, name)
			return ok_root and dir or nil
		end

		--- 侧栏组头：工作区名。
		local function workspace_name(tab)
			local ok_ws, ws = pcall(require, "tab_workspace")
			if not ok_ws then
				return nil
			end
			local ok_name, name = pcall(ws.workspace_name, tab)
			if not (ok_name and type(name) == "string" and name ~= "") then
				return nil
			end
			return name
		end

		require("tab_terminal").setup({
			cwd = term_cwd,
			workspace_name = workspace_name,
			keys = {
				toggle = { "<C-;>", "<leader>To" },
				new = "<leader>Tn",
				select = "<leader>Ts",
				rename = "<leader>Tr",
				tabs = "<leader>Tt",
				kill = "<leader>Tq",
				kill_all = "<leader>TQ",
				prev = "<",
				next = ">",
			},
			quick_shell = { key = "<leader>Tu", cmd = { "nu" }, desc = "终端: 新建 nushell" },
		})

		-- lib.nushell.run 的运行 / 测试输出终端不是「用户 shell 终端」：不能收编。
		-- 不注册的话它会在 TermOpen 后被改成 Term (N)、ft=tab_terminal，成为本 tab
		-- 的活动终端，按 <C-;> 时把这个输出窗口就地变成终端面板（还会被 winfix_guard
		-- 当面板维持高度、q 被重映射成 toggle）。判定看 lib/nushell.lua 打的标记。
		require("tab_terminal").register_foreign_rule({
			name = "local-run-output",
			desc = "lib.nushell.run 的运行/测试输出终端",
			match = function(ctx)
				return vim.b[ctx.bufnr].run_output == true or ctx.ft == "run-output"
			end,
		})

		-- dap-ui 的 runInTerminal 终端由 dap-ui 自己管（auto_close/keep_focus/高度），
		-- 不能收编成用户终端；匹配 TermOpen 前打的 buffer 标记和 filetype/bufname 兜底。
		require("tab_terminal").register_foreign_rule({
			name = "dap-ui-terminal",
			desc = "dap-ui runInTerminal 调试终端",
			match = function(ctx)
				return vim.b[ctx.bufnr].dap_terminal == true
					or ctx.ft == "dap-terminal"
					or ctx.name:match("^dap://term/") ~= nil
			end,
		})
	end,
}
