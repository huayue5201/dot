-- lua/dap_ext/dap_setup.lua
-- dap-core / dap-ui / dap-ext 的总配置入口（替代旧的 nvim-dap 系列插件）
local M = {}

-- 每个语言一个文件：lua/dap_ext/configs/<lang>.lua
--   M.adapters(core)?  注册该语言的自定义 adapter 描述符
--   M.configs()        返回该语言的 launch/attach 配置列表
-- 新增语言只需在这里加一行。
local LANGS = { "lua", "python", "go", "rust", "ccpp", "js" }

local function each_lang(fn)
	for _, name in ipairs(LANGS) do
		fn(require("dap_ext.configs." .. name), name)
	end
end

local function register_adapters(core)
	each_lang(function(mod)
		if mod.adapters then
			mod.adapters(core)
		end
	end)
end

local function build_configs()
	local out = {}
	each_lang(function(mod)
		for _, cfg in ipairs(mod.configs and mod.configs() or {}) do
			out[#out + 1] = cfg
		end
	end)
	return out
end

function M.setup()
	local core = require("dap-core")
	local ui = require("dap-ui")

	-- 高亮：沿用旧配色（dap-ui 认这些组名）
	vim.api.nvim_set_hl(0, "DapCoreBreakpointVerified", { fg = "#FF0000" })
	vim.api.nvim_set_hl(0, "DapCoreBreakpointLine", { bg = "#5a3c3c" })
	vim.api.nvim_set_hl(0, "DapCoreBreakpointPending", { fg = "#9370DB" })
	vim.api.nvim_set_hl(0, "DapCoreBreakpointRejected", { fg = "#8B8B7A" })
	vim.api.nvim_set_hl(0, "DapCoreStoppedLine", { bg = "#4C4C19" })
	vim.api.nvim_set_hl(0, "YellowCursor", { fg = "#FFCC00", bg = "" })
	vim.api.nvim_set_hl(0, "YellowBack", { bg = "#4C4C19" })

	core.setup({
		configurations = build_configs(),
		path_mappings = {},
	})
	register_adapters(core)

	ui.setup({
		signs = { enabled = true, load_buffers = false },
		stopped = { enabled = true, jump = false },
		statusline = true,
		panel = { width = 60, auto_open = true, jump_to_frame = true },
		-- 复刻 nvim-dap-view 的单窗口 + winbar 标签页布局
		layout = "dapview",
		dapview = {
			winbar = {
				sections = {
					"watches",
					"scopes",
					"exceptions",
					"breakpoints",
					"threads",
					"repl",
					"sessions",
					"console",
				},
				default_section = "watches",
				show_keymap_hints = true,
			},
			windows = { size = 0.25, position = "below" },
		},
		inline = { enabled = true, scope = "loc", max = 20 },
		hover = { enabled = true, on_cursor_hold = false },
		terminal = { enabled = true, split = "botright", auto_close = true },
	})

	-- REPL 补全：blink 菜单 / 原生 pum
	vim.api.nvim_create_autocmd("FileType", {
		pattern = { "dap-repl", "dap-stream" },
		group = vim.api.nvim_create_augroup("dap_ext_repl_keys", { clear = true }),
		desc = "dap repl/stream 的插入模式键位",
		callback = function(ev)
			if ev.match == "dap-stream" then
				return
			end
			vim.keymap.set("i", "<tab>", function()
				local ok, cmp = pcall(require, "blink.cmp")
				if ok and cmp.is_menu_visible() then
					cmp.select_next()
					return ""
				end
				return vim.fn.pumvisible() == 1 and "<C-n>" or "<Tab>"
			end, { buffer = true, expr = true, desc = "Tab completion" })
			vim.keymap.set("i", "<S-Tab>", function()
				local ok, cmp = pcall(require, "blink.cmp")
				if ok and cmp.is_menu_visible() then
					cmp.select_prev()
					return ""
				end
				return vim.fn.pumvisible() == 1 and "<C-p>" or "<S-Tab>"
			end, { buffer = true, expr = true, desc = "Reverse tab completion" })
		end,
	})

	require("dap_ext.dap_keys").setup()
	require("dap-ext.breakpoint_state").setup()
	require("dap_ext.probe_rs").setup()

	-- Lua 调试服务端（osv）：只在 lua 文件里映射
	require("dap_ext.ft_keys").map("<leader>rl", function()
		require("osv").launch({ port = 8086 })
	end, { filetypes = { "lua" }, desc = "[R]un [L]ua: 启动 osv（Lua 调试服务端）" })
end

return M
