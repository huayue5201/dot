-- rimel.nvim：自研的 rime 中文补全（替代 liubianshi/cmp-lsp-rimels）。
-- 本地目录开发：源码在 ~/neovim-plugins/rimel.nvim。
-- 依赖：~/.local/bin/rime_ls（本地 fork，支持 rime-ls.page 服务端翻页）、blink.cmp。
-- 行为：<C-Space> 开关中文；开启后标点自动中文、<M-j>/<M-k> 翻页、
-- <Space> 按上一个字符自动切中英、删掉那个空格自动切回中文；
-- markdown 代码块/行内代码里自动临时关闭（离开自动恢复）。
return {
	dir = vim.fs.joinpath(vim.env.HOME, "neovim-plugins/rimel.nvim"),
	lazy = false,
	config = function(_, opts)
		require("rimel").setup(opts)
	end,
	opts = {
		max_candidates = 30,
	},
}
