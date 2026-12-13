-- https://github.com/dmtrKovalenko/fff

return {
	"dmtrKovalenko/fff", -- 上游已从 fff.nvim 改名为 fff
	build = function()
		-- downloads a prebuilt binary or falls back to cargo build
		require("fff.download").download_or_build_binary()
	end,
	config = function()
		require("fff").setup({
			debug = {
				enabled = false,
				show_scores = false,
			},
			keymaps = {
				-- 默认插入模式只有 <Up>/<Down>/<C-p>/<C-n>；j/k 只在 normal 模式生效。
				-- 列表是「多键绑同一动作」。<C-j> 在个别终端会与 <CR>（选中）混淆。
				move_up = { "<Up>", "<C-p>", "<C-k>" },
				move_down = { "<Down>", "<C-n>", "<C-j>" },
			},
		})

		-- === Keymaps: ===
		vim.keymap.set("n", "<leader>ff", function()
			require("fff").find_files()
		end, { desc = "FFFind files" })

		vim.keymap.set("n", "<leader>fg", function()
			require("fff").live_grep()
		end, { desc = "LiFFFe grep" })

		vim.keymap.set("n", "<leader>fz", function()
			require("fff").live_grep({ grep = { modes = { "fuzzy", "plain" } } })
		end, { desc = "Live fffuzy grep" })

		vim.keymap.set("n", "<leader>fc", function()
			require("fff").live_grep({ query = vim.fn.expand("<cword>") })
		end, { desc = "Search current word" })
	end,
}
