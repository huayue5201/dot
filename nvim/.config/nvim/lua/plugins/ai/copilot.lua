-- https://github.com/zbirenbaum/copilot.lua
-- AI 行内补全（ghost text），走 GitHub Copilot 官方 LSP（补全质量比 minuet 的
-- DeepSeek FIM 高一档，但需要 Copilot 订阅）。
--
-- 认证：首次启动后执行 :Copilot auth（浏览器 OAuth），凭据存在
-- ~/.config/github-copilot/auth.db；:Copilot auth info / signout 可查看/登出。
-- Language server：用 mason 的 @github/copilot-language-server（nodejs 模式），
-- 因为 copilot.lua 默认的原生二进制要从 GitHub Release 下载 zip，国内网络容易失败。
-- 首次使用前先 :MasonInstall copilot-language-server（已写进 mason 的 ensure_installed）。
--
-- 与 blink.cmp 的关系：copilot 不注册 blink source，ghost text 独立渲染；
-- blink 菜单展开时手动置 vim.b.copilot_suggestion_hidden，避免两层提示重叠
-- （copilot 只认原生 popupmenu，不认 blink 的自绘菜单）。

return {
	"zbirenbaum/copilot.lua",
	config = function()
		require("copilot").setup({
			-- 底部预览面板用得少，默认键位 [[ / ]] 又和现有配置冲突，关掉
			panel = { enabled = false },
			suggestion = {
				enabled = true,
				auto_trigger = true,
				hide_during_completion = true,
				debounce = 75, -- 停止输入多少 ms 后请求（默认 15 太急）
				trigger_on_accept = true,
				keymap = {
					accept = "<A-a>", -- 接受整个建议
					accept_word = "<A-w>", -- 只接受一个词
					accept_line = "<A-l>", -- 只接受一行
					next = "<A-]>", -- 下一个候选 / 手动触发
					prev = "<A-[>", -- 上一个候选
					dismiss = "<A-d>",
					toggle_auto_trigger = "<A-t>",
				},
			},
			logger = {
				file = vim.fn.stdpath("log") .. "/copilot-lua.log",
				file_log_level = vim.log.levels.WARN,
				print_log_level = vim.log.levels.WARN,
			},
			server = {
				type = "nodejs",
				-- 直接指到 mason 的 bin（不依赖 PATH，mason.setup 是第二波才跑）
				custom_server_filepath = vim.fs.joinpath(
					vim.fn.stdpath("data"),
					"mason",
					"bin",
					"copilot-language-server"
				),
			},
		})

		local group = vim.api.nvim_create_augroup("CopilotBlinkMenu", { clear = true })
		vim.api.nvim_create_autocmd("User", {
			group = group,
			pattern = "BlinkCmpMenuOpen",
			callback = function()
				vim.b.copilot_suggestion_hidden = true
			end,
		})
		vim.api.nvim_create_autocmd("User", {
			group = group,
			pattern = "BlinkCmpMenuClose",
			callback = function()
				vim.b.copilot_suggestion_hidden = false
			end,
		})
	end,
}
