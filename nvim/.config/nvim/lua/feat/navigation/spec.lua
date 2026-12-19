-- 窗口/按键声明表。纯数据，无副作用。
--
-- 一个 filetype（或 buftype）一条记录，取代以前分散在 settings（buffer 设置 + 尺寸）、
-- buf_keymaps（按键）、redirect（状态窗口清单）三处维护同一类窗口的做法。
--
-- 字段：
--   opts    buffer 局部选项（vim.bo）
--   global  全局选项（vim.o），如 'confirm'
--   wo      窗口局部选项（vim.wo），如 'winfixbuf'
--   size    期望尺寸 { width?, height? }，或返回该表的函数（懒求值，避免写死尺寸）
--   keys    按键 -> 动作：vim.cmd 字符串 / 语义 token（smart_close、next_error、prev_error）/ 函数
--   focus   "redirect" = 插件状态窗口：打开文件 / LSP 跳转要改道到编辑区
local adapters = require("feat.navigation.adapters")

local M = {}

---@class NavWindow
---@field opts? table<string, any>
---@field global? table<string, any>
---@field wo? table<string, any>
---@field size? table|fun():table
---@field keys? table<string, string|fun()>
---@field focus? "redirect"

---@type table<string, NavWindow>
M.windows = {
	-- ===== 帮助 / 只读面板：关窗即可 =====
	help = { keys = { q = "quit" } },
	man = { keys = { q = "quit" } },
	msgmore = { keys = { q = "quit" } },
	FunctionReferences = { keys = { q = "quit" } },
	checkhealth = { keys = { q = "close" } },
	["nvim-pack"] = { keys = { q = "close" } },
	["nvim-undotree"] = { keys = { q = "close" } },
	["run-output"] = { keys = { q = "close" } },

	-- ===== 终端 / 搜索替换：关掉 buffer 本体 =====
	terminal = { keys = { q = "bdelete" } },
	better_term = {
		keys = {
			q = "close",
			["]d"] = "next_error",
			["[d"] = "prev_error",
		},
	},
	["grug-far"] = { keys = { q = "bdelete" } },
	["gitsigns-blame"] = { keys = { q = "bdelete!" } },
	tab_terminal = {
		size = adapters.tab_terminal_panel,
		keys = {
			q = function()
				require("tab_terminal").toggle()
			end,
		},
	},
	["tab_term_sidebar"] = { size = adapters.tab_terminal_sidebar },

	-- ===== DAP =====
	["dap-repl"] = {
		-- 'confirm' 是全局选项，'buflisted' 是 buffer 选项
		global = { confirm = false },
		opts = { buflisted = false },
		keys = { q = "close" },
	},
	["dap-float"] = { keys = { q = "close" } },
	["dap-view-term"] = { keys = { q = "close" } },
	["dap-terminal"] = { keys = { q = "close" } },
	["dap-view"] = { keys = { q = function() require("dap-ui.dapview").close() end } },

	-- ===== overseer / neotest =====
	OverseerList = {
		size = adapters.overseer_list,
		keys = { q = "close" },
	},
	OverseerOutput = {
		-- 输出窗与列表同处一行，只随行高管；宽度是剩余空间，不能声明
		size = function()
			return { height = adapters.overseer_list().height }
		end,
		keys = { q = "close" },
	},
	["neotest-summary"] = { keys = { q = "close" } },
	["neotest-output"] = {
		wo = { winfixbuf = true },
		opts = { buflisted = false },
		keys = {
			q = "close",
			["]d"] = "next_error",
			["[d"] = "prev_error",
		},
	},
	["neotest-output-panel"] = {
		opts = { buflisted = false },
		keys = {
			q = "close",
			["]d"] = "next_error",
			["[d"] = "prev_error",
		},
	},

	-- ===== 状态窗口：跳转要改道，别被顶掉 =====
	["sqmeow-drawer"] = {
		size = adapters.sqmeow_drawer,
		focus = "redirect",
	},
	["sqmeow-result"] = {
		size = adapters.sqmeow_result,
		focus = "redirect",
	},
	["sqmeow-help"] = { focus = "redirect" },
	["neo-tree"] = { focus = "redirect" },
	NvimTree = { focus = "redirect" },
}

--- 取某 buffer 的声明：filetype 优先，其次 buftype；dap-repl 的 buffer 名兜底。
---@param buf integer
---@return NavWindow|nil
function M.of_buf(buf)
	local ft = vim.bo[buf].filetype
	local key = ft ~= "" and ft or vim.bo[buf].buftype
	local entry = M.windows[key]
	if not entry and vim.fn.bufname(buf):match("dap%-repl") then
		entry = M.windows["dap-repl"]
	end
	return entry
end

--- 是否是需要保护的插件状态窗口。
---@param buf integer
---@return boolean
function M.is_state_buf(buf)
	local entry = M.of_buf(buf)
	return entry ~= nil and entry.focus == "redirect"
end

--- 按键表的 q 动作（smart_close 用它决定怎么关）。
---@param buf integer
---@return string|fun()|nil
function M.close_action(buf)
	local entry = M.of_buf(buf)
	return entry and entry.keys and entry.keys.q or nil
end

return M
