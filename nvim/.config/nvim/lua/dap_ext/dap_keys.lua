-- lua/dap_ext/dap_keys.lua
-- 纯键位映射：所有功能由 dap-ui 插件通过 :DapCoreUI 命令提供，这里只负责绑定按键。
-- 想换键位只需要改这个文件，或删掉它自己在配置里映射同样的命令。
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
	-- 控制
	map("<leader>dr", cmd("continue"), "[D]ap continue / start")
	map("<leader>ds", cmd("stop"), "[D]ap terminate")
	map("<leader>dp", cmd("pause"), "[D]ap pause")
	map("<leader>dX", cmd("restart"), "[D]ap restart")
	map("<leader>dL", cmd("launch-last"), "[D]ap last config")
	map("<leader>dP", with_project_init, "[D]ap project config template")
	map("<leader>dg", cmd("goto-line"), "[D]ap goto line")
	map("<leader>dR", cmd("run-to-cursor"), "[D]ap run to cursor")

	-- 断点
	-- 以下光标相关的断点/单步键位走 keymaps.apply 以支持 . 重复
	local km = require("dap-ui.keymaps")
	km.apply({
		defaults = false,
		mappings = {
			["<leader>db"] = { action = "toggle_breakpoint", desc = "[D]ap toggle breakpoint" },
			["<leader>di"] = { action = "toggle_column_breakpoint", desc = "[D]ap toggle column breakpoint at cursor" },
			["<leader>dt"] = { action = "toggle_breakpoint_enabled", desc = "[D]ap toggle breakpoint enabled" },
			["<leader>dD"] = { action = "delete_breakpoint", desc = "[D]ap delete breakpoint at line" },
			["<F9>"] = { action = "toggle_breakpoint", desc = "[D]ap toggle breakpoint" },
			["<F10>"] = { action = "step_over", desc = "[D]ap step over" },
			["<leader>d]"] = { action = "step_into", desc = "[D]ap step into" },
			["<leader>d["] = { action = "step_out", desc = "[D]ap step out" },
		},
	})
	map("<leader>dI", cmd("breakpoint column-options"), "[D]ap column breakpoint (options)")
	map("<leader>do", cmd("breakpoint conditional"), "[D]ap conditional/log breakpoint")
	map("<leader>df", cmd("breakpoint function"), "[D]ap function breakpoint")
	map("<leader>dd", cmd("breakpoint data"), "[D]ap data breakpoint")
	map("<leader>dh", cmd("breakpoint hardware"), "[D]ap hardware breakpoint")
	map("<leader>de", cmd("breakpoint exception"), "[D]ap exception breakpoint")
	map("<leader>dS", cmd("breakpoint select-delete"), "[D]ap select breakpoint to delete")
	map("<leader>dla", cmd("breakpoint list"), "[D]ap list breakpoints")
	map("<leader>dq", cmd("breakpoint quickfix"), "[D]ap breakpoints to quickfix")
	map("]B", cmd("next-breakpoint"), "[D]ap next breakpoint")
	map("[B", cmd("prev-breakpoint"), "[D]ap previous breakpoint")
	map("<leader>dC", cmd("breakpoint clear"), "[D]ap clear all breakpoints")
	map("<leader>dvc", cmd("capabilities"), "[D]ap capabilities")
	map("<leader>dti", cmd("step-target"), "[D]ap step into target")

	-- 评估 / UI
	map("<leader>da", cmd("eval"), "[D]ap evaluate expression")
	map("<leader>dve", cmd("hover"), "[D]ap hover")
	map("<leader>dvr", cmd("open repl"), "[D]ap REPL (dapview section)")
	map("<leader>dvs", cmd("open scopes"), "[D]ap scopes panel")
	map("<leader>du", cmd("panel"), "[D]ap UI toggle panel")
	map("<leader>dvt", cmd("open threads"), "[D]ap threads/frames panel")
	map("<leader>dvS", cmd("sessions"), "[D]ap sessions")
	map("<leader>dvl", cmd("log"), "[D]ap log window")
	map("<leader>dvL", cmd("log-level"), "[D]ap log level")
	map("<leader>dw", cmd("watch"), "[D]ap add watch expression")
	map("<leader>dm", cmd("memory"), "[D]ap memory view (cursor expr)")
	map("<leader>dM", memory_prompt, "[D]ap memory view (address)")
	map("<leader>d?", cmd("help"), "[D]ap help")

	-- 标准功能键
	map("<F5>", cmd("continue"), "[D]ap continue / start")
	map("<S-F5>", cmd("stop"), "[D]ap terminate")
	map("<F6>", cmd("pause"), "[D]ap pause")

	-- 会话期间键位覆盖（K hover、[d/]d 切帧；单步默认用 F10/F11/<S-F11>，方向键不再覆盖）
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
