-- https://github.com/windwp/nvim-ts-autotag
-- 基于 treesitter 自动补/改 HTML/JSX 标签：敲 <div> 补 </div>，改开标签同步改闭合标签。
-- 依赖对应语言的 parser（html / tsx / jsx / vue 等），见 lua/plugins/lang/treesitter.lua。

return {
	"windwp/nvim-ts-autotag",
	dependencies = { "nvim-treesitter/nvim-treesitter" },
	config = function()
		require("nvim-ts-autotag").setup({
			opts = {
				enable_close = true, -- 自动补闭合标签
				enable_rename = true, -- 改开标签同步改闭合标签
				enable_close_on_slash = false, -- </ 不自动补，避免误触发
			},
			-- 支持的语言由插件内置（html / jsx / tsx / vue / svelte / astro / xml ...），
			-- 需要对应 treesitter parser；个别 ft 要关掉某项时用 per_filetype
			per_filetype = {},
		})
	end,
}
