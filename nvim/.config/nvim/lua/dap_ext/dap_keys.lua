-- lua/dap_ext/dap_keys.lua
-- 调试键位（全部走 dap-core 的意图 / dap-ui 的公开入口，不依赖 nvim-dap）
local M = {}

local function core()
	return require("dap-core")
end

local function ui()
	return require("dap-ui")
end

local function keymaps()
	return require("dap-ui.keymaps")
end

local function notify_err(err, prefix)
	if type(err) == "table" then
		vim.notify((prefix or "dap") .. ": " .. tostring(err.message or err.code or "error"), vim.log.levels.WARN)
	elseif err ~= nil then
		vim.notify((prefix or "dap") .. ": " .. tostring(err), vim.log.levels.WARN)
	end
end

local function apply(intent, prefix)
	local res, err = core().apply(intent)
	if err then
		notify_err(err, prefix)
		return nil
	end
	return res
end

local function buf_path()
	return vim.api.nvim_buf_get_name(0)
end

local function cur_line()
	return vim.api.nvim_win_get_cursor(0)[1]
end

local function snapshot()
	return core().snapshot()
end

--- 当前行上的所有断点（source/column 等带位置的类型）
local function bps_at(path, line)
	local out = {}
	for _, bp in ipairs(snapshot().breakpoints.list or {}) do
		local p = bp.payload or {}
		if p.source and p.source.path == path and p.line == line then
			out[#out + 1] = bp
		end
	end
	return out
end

--- 同上，但只认行断点（source）
local function source_bp_at(path, line)
	for _, bp in ipairs(bps_at(path, line)) do
		if bp.kind == "source" then
			return bp
		end
	end
	return nil
end

local function prompt(opts)
	require("dap-ui.prompt").open(opts)
end

--- 条件/命中/日志断点：光标行已有行断点时改写，否则新建
local function set_conditional_breakpoint()
	local path, line = buf_path(), cur_line()
	if path == "" then
		vim.notify("buffer 没有文件名，无法下断点", vim.log.levels.WARN)
		return
	end
	local existing = source_bp_at(path, line)
	local p = existing and existing.payload or {}
	prompt({
		title = "断点：" .. vim.fn.fnamemodify(path, ":t") .. ":" .. line,
		fields = {
			{ key = "condition", label = "条件(可选)", default = p.condition or "" },
			{ key = "hit_condition", label = "命中次数(可选)", default = p.hit_condition or "" },
			{ key = "log_message", label = "日志消息(可选)", default = p.log_message or "" },
		},
		on_submit = function(v)
			local condition = v.condition ~= "" and v.condition or nil
			local hit = v.hit_condition ~= "" and v.hit_condition or nil
			if hit and not tonumber(hit) then
				vim.notify("命中次数必须为数字", vim.log.levels.ERROR)
				return
			end
			local log = v.log_message ~= "" and v.log_message or nil
			if existing then
				local unset = {}
				if condition == nil then
					unset[#unset + 1] = "condition"
				end
				if hit == nil then
					unset[#unset + 1] = "hit_condition"
				end
				if log == nil then
					unset[#unset + 1] = "log_message"
				end
				apply({
					type = "breakpoint.patch",
					id = existing.id,
					payload = { condition = condition, hit_condition = hit, log_message = log },
					unset = unset,
				}, "断点")
			else
				apply({
					type = "breakpoint.add",
					kind = "source",
					payload = {
						source = { path = path },
						line = line,
						condition = condition,
						hit_condition = hit,
						log_message = log,
					},
				}, "断点")
			end
		end,
	})
end

--- 列断点：输入列号（默认光标列）
local function add_column_breakpoint(quick)
	local path, line = buf_path(), cur_line()
	if path == "" then
		vim.notify("buffer 没有文件名，无法下断点", vim.log.levels.WARN)
		return
	end
	if quick then
		local col = vim.fn.col(".")
		apply({
			type = "breakpoint.add_at",
			kind = "column",
			anchor = { path = path, line = line, column = col },
		}, "列断点")
		return
	end
	prompt({
		title = "列断点：" .. vim.fn.fnamemodify(path, ":t") .. ":" .. line,
		fields = {
			{ key = "column", label = "列号(必填)", default = tostring(vim.fn.col(".")) },
			{ key = "condition", label = "条件(可选)", default = "" },
			{ key = "hit_condition", label = "命中次数(可选)", default = "" },
		},
		on_submit = function(v)
			local col = tonumber(v.column)
			if not col or col < 1 then
				vim.notify("列号必须 >= 1", vim.log.levels.ERROR)
				return
			end
			apply({
				type = "breakpoint.add_at",
				kind = "column",
				anchor = { path = path, line = line, column = col },
				payload = {
					condition = v.condition ~= "" and v.condition or nil,
					hit_condition = v.hit_condition ~= "" and v.hit_condition or nil,
				},
			}, "列断点")
		end,
	})
end

local function add_function_breakpoint()
	prompt({
		title = "函数断点",
		fields = {
			{ key = "name", label = "函数名(必填)", default = "" },
			{ key = "condition", label = "条件(可选)", default = "" },
			{ key = "hit_condition", label = "命中次数(可选)", default = "" },
		},
		on_submit = function(v)
			if v.name == "" then
				vim.notify("函数名不能为空", vim.log.levels.ERROR)
				return
			end
			apply({
				type = "breakpoint.add",
				kind = "function",
				payload = {
					name = v.name,
					condition = v.condition ~= "" and v.condition or nil,
					hit_condition = v.hit_condition ~= "" and v.hit_condition or nil,
				},
			}, "函数断点")
		end,
	})
end

local function add_data_breakpoint()
	prompt({
		title = "数据断点（写 watch）",
		fields = {
			{ key = "name", label = "变量/表达式(必填)", default = "" },
			{ key = "access_type", label = "访问类型(write/read/readWrite)", default = "write" },
			{ key = "condition", label = "条件(可选)", default = "" },
			{ key = "hit_condition", label = "命中次数(可选)", default = "" },
		},
		on_submit = function(v)
			if v.name == "" then
				vim.notify("变量名不能为空", vim.log.levels.ERROR)
				return
			end
			local function add(data_id, label)
				apply({
					type = "breakpoint.add",
					kind = "data",
					payload = {
						data_id = data_id,
						access_type = v.access_type ~= "" and v.access_type or "write",
						condition = v.condition ~= "" and v.condition or nil,
						hit_condition = v.hit_condition ~= "" and v.hit_condition or nil,
						label = label,
					},
				}, "数据断点")
			end
			local ok, res, err = pcall(function()
				return core().query(
					"data_breakpoint_info",
					{ variables_reference = 0, name = v.name },
					function(e, body)
						if e then
							notify_err(e, "数据断点")
							return
						end
						if not (body and body.dataId) then
							vim.notify("数据断点: adapter 未返回 dataId", vim.log.levels.WARN)
							return
						end
						add(body.dataId, body.description or v.name)
					end
				)
			end)
			if not ok then
				notify_err(res, "数据断点")
			elseif err then
				notify_err(err, "数据断点")
			end
		end,
	})
end

local function add_hardware_breakpoint()
	prompt({
		title = "硬件断点",
		fields = {
			{ key = "address", label = "地址/表达式(必填)", default = "" },
			{ key = "access", label = "类型(execute/read/write/readWrite)", default = "execute" },
			{ key = "offset", label = "偏移(可选)", default = "0" },
			{ key = "condition", label = "条件(可选)", default = "" },
			{ key = "hit_condition", label = "命中次数(可选)", default = "" },
		},
		on_submit = function(v)
			if v.address == "" then
				vim.notify("地址不能为空", vim.log.levels.ERROR)
				return
			end
			local payload = {
				instruction_reference = v.address,
				access_type = v.access ~= "" and v.access or "execute",
				condition = v.condition ~= "" and v.condition or nil,
				hit_condition = v.hit_condition ~= "" and v.hit_condition or nil,
			}
			local off = tonumber(v.offset)
			if off and off ~= 0 then
				payload.offset = off
			end
			apply({ type = "breakpoint.add", kind = "instruction", payload = payload }, "硬件断点")
		end,
	})
end

local function delete_at_cursor()
	local path, line = buf_path(), cur_line()
	local list = bps_at(path, line)
	if #list == 0 then
		vim.notify("当前行没有断点", vim.log.levels.INFO)
		return
	end
	for _, bp in ipairs(list) do
		apply({ type = "breakpoint.remove", id = bp.id }, "断点")
	end
end

local function toggle_enabled_at_cursor()
	local path, line = buf_path(), cur_line()
	local list = bps_at(path, line)
	if #list == 0 then
		vim.notify("当前行没有断点", vim.log.levels.INFO)
		return
	end
	apply({ type = "breakpoint.toggle", id = list[1].id }, "断点")
end

local function select_delete()
	local list = snapshot().breakpoints.list or {}
	if #list == 0 then
		vim.notify("没有断点", vim.log.levels.INFO)
		return
	end
	local items = {}
	for _, bp in ipairs(list) do
		local p = bp.payload or {}
		local loc = p.source and (p.source.path .. ":" .. tostring(p.line or ""))
			or (p.name or p.data_id or p.instruction_reference or p.filter or p.label or bp.id)
		items[#items + 1] =
			{ id = bp.id, label = ("[%s] %s %s"):format(bp.kind or "?", loc, bp.enabled == false and "(禁用)" or "") }
	end
	vim.ui.select(items, {
		prompt = "删除哪个断点:",
		format_item = function(item)
			return item.label
		end,
	}, function(choice)
		if choice then
			apply({ type = "breakpoint.remove", id = choice.id }, "断点")
		end
	end)
end

local function list_breakpoints_panel()
	local panel = require("dap-ui.panel")
	if not panel.is_open() then
		panel.open()
	end
	local model = panel.model()
	if model then
		model:set_section("breakpoints")
		model:_changed()
	end
end

local function quickfix_breakpoints()
	local list = snapshot().breakpoints.list or {}
	local qf = {}
	for _, bp in ipairs(list) do
		local p = bp.payload or {}
		local path = p.source and p.source.path
		if path then
			qf[#qf + 1] = {
				filename = path,
				lnum = p.line or 1,
				text = ("%s %s"):format(bp.kind or "bp", bp.hit_count and ("×" .. bp.hit_count) or ""),
			}
		end
	end
	vim.fn.setqflist(qf, " ")
	if #qf == 0 then
		vim.notify("没有断点", vim.log.levels.INFO)
		return
	end
	vim.cmd("copen")
end

local function show_capabilities()
	local caps = snapshot().capabilities or {}
	local lines = {}
	for k, v in pairs(caps) do
		if type(v) ~= "table" then
			lines[#lines + 1] = ("%s = %s"):format(k, tostring(v))
		end
	end
	table.sort(lines)
	print(#lines == 0 and "尚无会话能力信息" or table.concat(lines, "\n"))
end

local function eval_expression()
	local expr
	if vim.fn.mode() == "v" or vim.fn.mode() == "V" then
		expr = table.concat(vim.fn.getregion(vim.fn.getpos("."), vim.fn.getpos("v")), "\n")
	else
		expr = vim.fn.expand("<cexpr>")
	end
	if expr and expr ~= "" then
		ui().repl(expr)
	else
		list_breakpoints_panel()
	end
end

local function goto_line()
	vim.ui.input({ prompt = "行号: " }, function(input)
		if not input or input == "" then
			return
		end
		local line = tonumber(input)
		if not line then
			vim.notify("无效的行号", vim.log.levels.ERROR)
			return
		end
		local path = buf_path()
		apply({ type = "session.goto", line = line, path = path ~= "" and path or nil }, "goto")
	end)
end

--- 帧上下移动：通过面板 model 选帧（若面板已创建）
local function step_frame(delta)
	local model = require("dap-ui.panel").model()
	if not model or not model.frames or #model.frames == 0 then
		vim.notify("没有栈帧（先停住再切换）", vim.log.levels.INFO)
		return
	end
	local cur = model.selected_frame and model.selected_frame.id
	local idx = 1
	for i, f in ipairs(model.frames) do
		if f.id == cur then
			idx = i
			break
		end
	end
	idx = math.min(math.max(idx + delta, 1), #model.frames)
	model:select_frame(model.frames[idx])
	model:_changed()
end

local function set_log_level()
	local desc = {
		error = "错误",
		warn = "警告",
		info = "信息（默认）",
		debug = "调试",
	}
	vim.ui.select({ "error", "warn", "info", "debug" }, {
		prompt = "dap-core 日志级别:",
		format_item = function(item)
			return ("%-6s %s"):format(item, desc[item] or "")
		end,
	}, function(choice)
		if choice then
			require("dap-core.log").configure({ level = choice })
			vim.notify("日志级别 = " .. choice)
		end
	end)
end

--- 会话期间的键位覆盖（K hover、[d/]d 切帧、方向键单步）
local function setup_session_keys()
	local override_keys = { "K", "[d", "]d" }
	local step_keys = { "<Right>", "<Left>", "<Down>", "<Up>", "<S-Right>" }
	local hover_desc = "[D]ap [H]over"
	local saved_globals = {}
	local saved_buffers = {}
	local active = {}
	local overridden = false

	local function restore_map(map)
		local opts = {
			silent = map.silent == 1,
			expr = map.expr == 1,
			nowait = map.nowait == 1,
		}
		if map.desc and map.desc ~= "" then
			opts.desc = map.desc
		end
		if map.buffer and map.buffer > 0 then
			opts.buffer = map.buffer
		end
		if map.callback then
			pcall(vim.keymap.set, map.mode, map.lhs, map.callback, opts)
		elseif map.rhs then
			pcall(vim.keymap.set, map.mode, map.lhs, map.rhs, opts)
		end
	end

	local function save_global(key)
		for _, map in ipairs(vim.api.nvim_get_keymap("n")) do
			if map.lhs == key then
				saved_globals[key] = map
				pcall(vim.keymap.del, "n", key)
				break
			end
		end
	end

	local function save_buffers(key)
		for _, buf in ipairs(vim.api.nvim_list_bufs()) do
			for _, map in ipairs(vim.api.nvim_buf_get_keymap(buf, "n")) do
				if map.lhs == key then
					table.insert(saved_buffers, map)
					pcall(vim.api.nvim_buf_del_keymap, buf, "n", key)
				end
			end
		end
	end

	local function restore_all()
		for _, map in ipairs(saved_buffers) do
			restore_map(map)
		end
		saved_buffers = {}
		for _, map in pairs(saved_globals) do
			restore_map(map)
		end
		saved_globals = {}
	end

	local function set_dap_keys()
		vim.keymap.set("n", "K", function()
			ui().hover()
		end, { silent = true, desc = hover_desc })
		vim.keymap.set("n", "[d", function()
			step_frame(-1)
		end, { silent = true, desc = "[D]ap up frame" })
		vim.keymap.set("n", "]d", function()
			step_frame(1)
		end, { silent = true, desc = "[D]ap down frame" })
		local arrows = {
			{ "<Right>", "stepIn", "[D]ap into →" },
			{ "<Left>", "stepOut", "[D]ap out ←" },
			{ "<Down>", "next", "[D]ap over ↓" },
			{ "<Up>", "stepBack", "[D]ap back ↑" },
		}
		for _, item in ipairs(arrows) do
			local key, kind, desc = item[1], item[2], item[3]
			vim.keymap.set("n", key, function()
				apply({ type = "session.step", kind = kind })
			end, { silent = true, desc = desc })
		end
		vim.keymap.set("n", "<S-Right>", function()
			ui().run_to_cursor()
		end, { silent = true, desc = "[D]ap run to cursor ⇧→" })
	end

	local function activate(id)
		if active[id] then
			return
		end
		local first = next(active) == nil
		active[id] = true
		if not first then
			return
		end
		vim.g.dap_active = true
		local ok, ctx = pcall(require, "lib.context")
		if ok and ctx.set_debug then
			ctx.set_debug(true)
		end
		pcall(vim.lsp.inlay_hint.enable, false)
		pcall(vim.diagnostic.enable, false)
		if overridden then
			return
		end
		overridden = true
		for _, key in ipairs(override_keys) do
			save_global(key)
			save_buffers(key)
		end
		for _, key in ipairs(step_keys) do
			save_global(key)
		end
		set_dap_keys()
	end

	local function release(id)
		if id then
			active[id] = nil
		end
		if next(active) ~= nil then
			return
		end
		if not overridden then
			return
		end
		overridden = false
		for _, key in ipairs(override_keys) do
			pcall(vim.keymap.del, "n", key)
		end
		for _, key in ipairs(step_keys) do
			pcall(vim.keymap.del, "n", key)
		end
		for _, buf in ipairs(vim.api.nvim_list_bufs()) do
			for _, map in ipairs(vim.api.nvim_buf_get_keymap(buf, "n")) do
				if map.lhs == "K" and map.desc == hover_desc then
					pcall(vim.api.nvim_buf_del_keymap, buf, "n", "K")
				end
			end
		end
		restore_all()
		vim.g.dap_active = false
		local ok, ctx = pcall(require, "lib.context")
		if ok and ctx.set_debug then
			ctx.set_debug(false)
		end
		pcall(function()
			require("lsp_ext.autocmds").refresh()
		end)
	end

	-- 事件来自 socket 回调（fast event context）：里面不能调 vimscript（inlay_hint /
	-- diagnostic / mkdir 都会抛 E5560），所以整段切到主循环再执行。
	local function schedule(fn)
		if vim.in_fast_event() then
			vim.schedule(fn)
		else
			fn()
		end
	end
	core().on("session.running", function(p)
		local id = p and p.session_id or "unknown"
		schedule(function()
			activate(id)
		end)
	end)
	core().on("session.closed", function(p)
		local id = p and p.session_id
		schedule(function()
			release(id)
		end)
	end)
	-- terminate / 进程结束不一定立刻走 closed（adapter 可能等 disconnect）
	core().on("session.terminated", function(p)
		local id = p and p.session_id
		schedule(function()
			release(id)
		end)
	end)
	core().on("session.exited", function(p)
		local id = p and p.session_id
		schedule(function()
			release(id)
		end)
	end)
end

function M.setup()
	local function map(lhs, fn, desc, opts)
		vim.keymap.set("n", lhs, function()
			local ok, err = pcall(fn)
			if not ok then
				vim.notify("dap: " .. tostring(err), vim.log.levels.ERROR)
			end
		end, vim.tbl_extend("force", { desc = desc, silent = true }, opts or {}))
	end

	-- 控制
	map("<leader>dr", function()
		keymaps().actions.continue_or_launch()
	end, "[D]ap continue / start")
	map("<leader>ds", function()
		keymaps().actions.stop()
		require("dap-ui.repl").close()
	end, "[D]ap terminate")
	map("<leader>dp", function()
		keymaps().actions.pause()
	end, "[D]ap pause")
	map("<leader>dL", function()
		ui().launch_last()
	end, "[D]ap last config")
	map("<leader>dP", function()
		require("dap_ext.project").init(0)
	end, "[D]ap project config template")
	map("<leader>dg", goto_line, "[D]ap goto line")
	map("<leader>dR", function()
		keymaps().actions.run_to_cursor()
	end, "[D]ap run to cursor")

	-- 断点
	map("<leader>db", function()
		keymaps().actions.toggle_breakpoint()
	end, "[D]ap toggle breakpoint")
	map("<leader>di", function()
		add_column_breakpoint(false)
	end, "[D]ap column breakpoint")
	map("<leader>dI", function()
		add_column_breakpoint(true)
	end, "[D]ap column breakpoint (quick)")
	map("<leader>do", set_conditional_breakpoint, "[D]ap conditional/log breakpoint")
	map("<leader>df", add_function_breakpoint, "[D]ap function breakpoint")
	map("<leader>dd", add_data_breakpoint, "[D]ap data breakpoint")
	map("<leader>dh", add_hardware_breakpoint, "[D]ap hardware breakpoint")
	map("<leader>dt", toggle_enabled_at_cursor, "[D]ap toggle breakpoint enabled")
	map("<leader>dD", delete_at_cursor, "[D]ap delete breakpoint at line")
	map("<leader>dS", select_delete, "[D]ap select breakpoint to delete")
	map("<leader>dla", list_breakpoints_panel, "[D]ap list breakpoints")
	map("<leader>dq", quickfix_breakpoints, "[D]ap breakpoints to quickfix")
	map("<leader>dC", function()
		apply({ type = "breakpoint.clear" }, "断点")
	end, "[D]ap clear all breakpoints")
	map("<leader>dvc", show_capabilities, "[D]ap capabilities")
	map("<leader>dti", function()
		ui().step_into_target()
	end, "[D]ap step into target")

	-- 评估 / 日志
	map("<leader>da", eval_expression, "[D]ap evaluate expression")
	map("<leader>dve", function()
		ui().hover()
	end, "[D]ap hover")
	map("<leader>dvr", function()
		require("dap-ui.repl").toggle()
	end, "[D]ap REPL buffer")
	map("<leader>dvs", function()
		require("dap-ui.panel").focus()
	end, "[D]ap scopes/stack panel")
	map("<leader>dvf", function()
		require("dap-ui.panel").focus()
	end, "[D]ap frames (stack panel)")
	map("<leader>dvt", function()
		require("dap-ui.panel").focus()
	end, "[D]ap threads (stack panel)")
	map("<leader>dvS", function()
		local panel = require("dap-ui.panel")
		if not panel.is_open() then
			panel.open()
		end
		local model = panel.model()
		if model then
			model:set_section("sessions")
			model:_changed()
		end
	end, "[D]ap sessions")
	map("<leader>dvl", function()
		require("dap-ui.logview").toggle()
	end, "[D]ap log window")
	map("<leader>dvL", set_log_level, "[D]ap log level")
	map("<leader>dvE", function()
		prompt({
			title = "添加到监视",
			fields = { { key = "expression", label = "表达式", default = vim.fn.expand("<cexpr>") } },
			on_submit = function(v)
				if v.expression ~= "" then
					apply({ type = "watch.add", expression = v.expression }, "监视")
				end
			end,
		})
	end, "[D]ap add watch expression")

	-- 内存视图（dap-ui.views.memory）
	map("<leader>dm", function()
		local expr = vim.fn.expand("<cexpr>")
		ui().memory_refresh({ expression = expr })
		require("dap-ui.panel").open()
		local model = require("dap-ui.panel").model()
		if model then
			model:set_section("memory")
			model:_changed()
		end
	end, "[D]ap memory view (cursor expr)")
	map("<leader>dM", function()
		vim.ui.input({ prompt = "内存地址 (0x...): " }, function(input)
			if input and input ~= "" then
				ui().memory_refresh({ address = input })
				require("dap-ui.panel").open()
				local model = require("dap-ui.panel").model()
				if model then
					model:set_section("memory")
					model:_changed()
				end
			end
		end)
	end, "[D]ap memory view (address)")

	-- 跳断点 / 面板 / 终止等通用
	map("]B", function()
		keymaps().actions.next_breakpoint()
	end, "下一个断点（跨文件）")
	map("[B", function()
		keymaps().actions.prev_breakpoint()
	end, "上一个断点（跨文件）")

	-- 标准功能键（只取 F 键与面板开关，leader 键位由本文件全权定义）
	keymaps().apply({
		defaults = false,
		mappings = {
			["<F5>"] = { action = "continue_or_launch", desc = "dap: 继续 / 启动" },
			["<S-F5>"] = { action = "stop", desc = "dap: 停止" },
			["<F9>"] = { action = "toggle_breakpoint", desc = "dap: 切换断点" },
			["<F10>"] = { action = "step_over", desc = "dap: 单步跳过" },
			["<F11>"] = { action = "step_into", desc = "dap: 单步进入" },
			["<S-F11>"] = { action = "step_out", desc = "dap: 单步跳出" },
			["<F6>"] = { action = "pause", desc = "dap: 暂停" },
			["<leader>du"] = { action = "toggle_panel", desc = "dap: 面板开关" },
		},
	})

	setup_session_keys()
end

return M
