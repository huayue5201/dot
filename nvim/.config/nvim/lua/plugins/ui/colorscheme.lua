-- 配色插件：这里只负责「装 + 进 rtp」，一个都不激活。
-- 激活 / 切换 / 记住上次选择由 lua/feat/theme 负责（:Theme）。
-- 千万别在 config 里调 :colorscheme，否则每次启动都会固定成那一个主题，
-- 也会让后面注册的 ColorScheme 钩子（blink / code_lens / ui2 ...）错过首次事件。
--
-- 新增主题：这里加 spec 保证安装，再到 lua/feat/theme/themes.lua 登记可切换条目。
-- https://github.com/bytebeast/kissaten.nvim
-- https://github.com/thesimonho/kanagawa-paper
-- https://github.com/huayue5201/night-owl.nvim （上游 oxfist/night-owl.nvim 的本地 fork）
-- https://github.com/EdenEast/nightfox.nvim
-- https://github.com/askfiy/visual_studio_code
return {
	{ "bytebeast/kissaten.nvim", priority = 1000 },
	{ "thesimonho/kanagawa-paper", branch = "neovim", priority = 1000 },
	{ "askfiy/visual_studio_code", priority = 1000 },
	{ dir = "~/neovim-plugins/night-owl.nvim", priority = 1000 },
	-- https://github.com/alibi85/blade-runner.nvim
	{ "alibi85/blade-runner.nvim", priority = 1000 },
}
