-- https://github.com/stevearc/overseer.nvim
-- 任务框架：构建/测试/lint/一次性命令与常驻进程（:OverseerShell / builtin cargo 模板），
-- 输出落在 terminal buffer。曾由 procman 分担「常驻多服务」，因本项目没有多服务工程、
-- 自动发现对 Rust 只给一条 cargo run，已移除。
-- 模板：builtin（make/npm/cargo/just/vscode tasks.json…）+ 本配置 lua/overseer/template/user/*
--       + 工作区声明的 w.task()（见 ~/neovim-plugins/tab-workspace.nvim/lua/tab_workspace/local_settings.lua:251）。
-- dap = true 是 overseer 默认值（lua/overseer/config.lua:3），配合 nvim-dap 可一键调试任务。

return {
	"stevearc/overseer.nvim",
	config = function()
		require("overseer").setup({
			-- 交互式/长驻命令要 TTY；纯构建模板想省 buffer 可在 builder 里单独写 jobstart
			output = { use_terminal = true },
			task_list = {
				-- 左侧留给 neo-tree，任务列表放底部
				direction = "bottom",
				min_height = 10,
				max_height = 0.3,
				-- 默认键全部保留，只补高频动作（<CR> 仍是 action 菜单，? 看全部键位）
				keymaps = {
					["r"] = { "keymap.run_action", opts = { action = "restart" }, desc = "重启任务" },
					["x"] = { "keymap.run_action", opts = { action = "stop" }, desc = "停止任务" },
					["P"] = { "keymap.open", opts = { dir = "float" }, desc = "浮窗看输出" },
				},
			},
			-- 模板输入框 / 任务编辑框
			form = { border = "rounded" },
		})

		-- overseer 的终端不是我们的终端：默认策略用 nvim_open_term() 画在普通
		-- scratch buffer 上（ft=OverseerOutput），本就不会触发 TermOpen；这里再注册
		-- 一条规则，防止以后 overseer/自定义模板改用 termopen 时被误收编。
		require("tab_terminal").register_foreign_rule({
			name = "overseer-output",
			desc = "overseer 任务的输出终端",
			match = function(ctx)
				return ctx.ft == "OverseerOutput" or ctx.name:find("^%[Overseer%]") ~= nil
			end,
		})

		vim.keymap.set("n", "<leader>ru", "<cmd>OverseerRun<CR>", { desc = "运行任务（模板）" })
		vim.keymap.set("n", "<leader>rc", "<cmd>OverseerShell<CR>", { desc = "临时 shell 命令" })
		vim.keymap.set("n", "<leader>ro", "<cmd>OverseerToggle<CR>", { desc = "打开任务列表" })
		vim.keymap.set("n", "<leader>rb", "<cmd>OverseerTaskAction<CR>", { desc = "对任务执行操作" })

		-- :ProbeRsDetectChip / :ProbeRsChip（probe-rs 芯片自动识别与缓存）
		require("lib.probe_rs").setup()
		-- 手动从 probe-rs chip list 挑芯片（不依赖硬件识别）；只在嵌入式项目的
		-- rust/c/cpp 文件里出现，桌面 Rust 项目里没有意义
		require("dap-ui.keymaps").apply({
			defaults = false,
			mappings = {
				["<leader>rC"] = {
					fn = "<cmd>ProbeRsPickChip<CR>",
					filetypes = { "rust", "c", "cpp" },
					desc = "probe-rs: 手动选择芯片",
					cond = function(bufnr)
						return require("dap_ext.project").kind(bufnr, { quiet = true }) == "embedded"
					end,
				},
			},
		})
	end,
}
