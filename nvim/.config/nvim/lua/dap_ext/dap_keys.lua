-- lua/dap_ext/dap_keys.lua
-- 纯键位映射：所有功能由 dap-ui 插件通过 :DapCoreUI 命令提供，这里只负责绑定按键。
-- 分两层：
--   <leader>d*       高频：继续/停止/暂停、单步、切换断点、运行到光标、面板、帮助
--   <localleader>d*  低频：重启、特殊断点、断点管理、视图/日志/内存/求值等
local M = {}

local function map(lhs, rhs, desc, opts)
	vim.keymap.set("n", lhs, rhs, vim.tbl_extend("force", { desc = desc, silent = true }, opts or {}))
end

local function cmd(text)
	return "<cmd>DapCoreUI " .. text .. "<CR>"
end

local function with_project_init()
	require("dap_ext.project").init(0)
end

local function memory_prompt()
	vim.ui.input({ prompt = "Memory address (0x...): " }, function(input)
		if input and input ~= "" then
			vim.cmd("DapCoreUI memory " .. input)
		end
	end)
end

function M.setup()
	-- ── 高频层：<leader>d* ───────────────────────────────────────────────
	map("<leader>dr", cmd("continue"), "[D]ap continue / start")
	map("<leader>ds", cmd("stop"), "[D]ap terminate")
	map("<leader>dp", cmd("pause"), "[D]ap pause")
	map("<leader>dc", cmd("run-to-cursor"), "[D]ap run to cursor")
	map("<leader>du", cmd("panel"), "[D]ap UI toggle panel")
	map("<leader>dw", cmd("watch"), "[D]ap add watch expression")
	map("<leader>dm", cmd("menu"), "[D]ap UI menu")
	map("<leader>d?", cmd("help"), "[D]ap help")

	-- 单步与断点走 keymaps.apply 以支持 . 重复
	local km = require("dap-ui.keymaps")
	km.apply({
		defaults = false,
		mappings = {
			["<leader>db"] = { action = "toggle_breakpoint", desc = "[D]ap toggle breakpoint" },
			["<leader>dt"] = { action = "toggle_breakpoint_enabled", desc = "[D]ap enable/disable breakpoint" },
			["<leader>dB"] = { action = "breakpoint_menu", desc = "[D]ap breakpoint type menu" },
			["<leader>dn"] = { action = "step_over", desc = "[D]ap step over" },
			["<leader>di"] = { action = "step_into", desc = "[D]ap step into" },
			["<leader>do"] = { action = "step_out", desc = "[D]ap step out" },
		},
	})
	map("]B", cmd("next-breakpoint"), "[D]ap next breakpoint")
	map("[B", cmd("prev-breakpoint"), "[D]ap previous breakpoint")

	-- ── 低频层：<localleader>d* ──────────────────────────────────────────
	map("<localleader>dX", cmd("restart"), "[D]ap restart")
	map("<localleader>dL", cmd("launch-last"), "[D]ap last config")
	map("<localleader>dP", with_project_init, "[D]ap project config template")
	map("<localleader>dg", cmd("goto-line"), "[D]ap goto line")
	map("<localleader>dt", cmd("step-target"), "[D]ap step into target")
	map("<localleader>dvc", cmd("capabilities"), "[D]ap capabilities")

	-- 特殊断点：db* 子分组
	map("<localleader>dbc", cmd("breakpoint conditional"), "[D]ap conditional/log breakpoint")
	map("<localleader>dbi", cmd("breakpoint column-options"), "[D]ap column breakpoint (options)")
	map("<localleader>dbf", cmd("breakpoint function"), "[D]ap function breakpoint")
	map("<localleader>dbd", cmd("breakpoint data"), "[D]ap data breakpoint")
	map("<localleader>dbh", cmd("breakpoint hardware"), "[D]ap hardware breakpoint")
	map("<localleader>dbe", cmd("breakpoint exception"), "[D]ap exception breakpoint")
	map("<localleader>dbS", cmd("breakpoint select-delete"), "[D]ap select breakpoint to delete")
	map("<localleader>dbl", cmd("breakpoint list"), "[D]ap list breakpoints")
	map("<localleader>dbq", cmd("breakpoint quickfix"), "[D]ap breakpoints to quickfix")
	map("<localleader>dbC", cmd("breakpoint clear"), "[D]ap clear all breakpoints")
	km.apply({
		defaults = false,
		mappings = {
			["<localleader>dbx"] = { action = "delete_breakpoint", desc = "[D]ap delete breakpoint at line" },
		},
	})

	-- 求值 / 视图 / 日志 / 内存
	map("<localleader>da", cmd("eval"), "[D]ap evaluate expression")
	map("<localleader>dve", cmd("hover"), "[D]ap hover")
	map("<localleader>dvr", cmd("open repl"), "[D]ap REPL (dapview section)")
	map("<localleader>dvs", cmd("open scopes"), "[D]ap scopes panel")
	map("<localleader>dvt", cmd("open threads"), "[D]ap threads/frames panel")
	map("<localleader>dvS", cmd("sessions"), "[D]ap sessions")
	map("<localleader>dvl", cmd("log"), "[D]ap wire log section")
	map("<localleader>dvL", cmd("log-level"), "[D]ap log level")
	map("<localleader>dm", cmd("memory"), "[D]ap memory view (cursor expr)")
	map("<localleader>dM", memory_prompt, "[D]ap memory view (address)")

	-- 会话期间键位覆盖（K hover、[d/]d 切帧；单步默认用 dn/di/do，方向键不再覆盖）
	require("dap-ui.session_keys").setup({
		disable_lsp = true,
		on_activate = function()
			local ok, ctx = pcall(require, "lib.context")
			if ok and ctx.set_debug then
				ctx.set_debug(true)
			end
		end,
		on_release = function()
			local ok, ctx = pcall(require, "lib.context")
			if ok and ctx.set_debug then
				ctx.set_debug(false)
			end
			pcall(function()
				require("lsp_ext.autocmds").refresh()
			end)
		end,
	})
end

return M
