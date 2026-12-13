-- https://github.com/bennypowers/nvim-regexplainer
--
-- graphical 模式：python 生成铁路图 PNG（railroad-diagrams + Pillow + cairosvg），
-- 再用 hologram.nvim 通过 Kitty graphics 协议贴进 popup。
-- venv 显式放到 stdpath("data") 下，避免插件目录被更新/清理时丢失。

return {
	"bennypowers/nvim-regexplainer",
	dependencies = { "edluffy/hologram.nvim" },
	config = function()
		require("regexplainer").setup({
			-- 'narrative'（叙述模式）, 'graphical'（图形模式，需 python 依赖）
			mode = "narrative",

			-- 当光标进入正则表达式时自动显示解释器
			auto = true,

			-- 激活 regexplainer 的文件类型
			-- 插件只提供 c_sharp / ecma / go / java / javascript / php / python /
			-- ruby / rust / typescript 的 treesitter query；lua、html 没有 query，
			-- 配了也不会命中（lua 的 pattern 不是 regex 语法树）。
			filetypes = {
				"javascript",
				"javascriptreact",
				"typescript",
				"typescriptreact",
				"ruby",
				"python",
				"go",
				"rust",
				"php",
				"java",
				"cs",
			},

			-- 是否记录调试日志
			debug = false,

			-- 'split'（分屏模式）, 'popup'（弹出窗口模式）
			display = "popup",

			mappings = {
				toggle = "gR", -- 切换显示/隐藏
			},

			narrative = {
				indentation_string = "> ",
			},

			graphical = {
				generation_width = 1200,
				generation_height = 800,
			},

			deps = {
				auto_install = true,
				venv_path = vim.fn.stdpath("data") .. "/regexplainer-venv",
			},
		})
	end,
}
