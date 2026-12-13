-- lua/dap_ext/dap_keys.lua
-- DAP 键位 + 键位直接触发的一次性动作（条件断点面板、日志级别选择）
--
-- dap_ext 目录分工：
--   dap_keys.lua           键位与其直接触发的交互（本文件）
--   ft_keys.lua            按 filetype/project kind 收窄的 buffer-local 键位
--   breakpoint_state.lua   断点状态同步（原生断点 + dap-extensions 自定义断点）
--   project.lua            项目类型判定 + <root>/.nvim/dap.lua 本地配置
--   persist.lua            项目级「上次运行配置」记忆
--   debug-file-picker.lua  无配置时的文件/函数选择器
--   adapters/              各调试适配器的 dap.adapters / dap.configurations
local M = {}

-- 断点设置后同步扩展断点状态（原生断点的变更不会自动通知 dap-extensions）
local function sync_after_set()
	vim.defer_fn(function()
		require("dap_ext.breakpoint_state").sync_breakpoints()
	end, 10)
end

--- 用新的条件重建 dap-extensions 自定义断点
--- 自定义断点只存在 dap-extensions 的注册表里，manager 没有 update API，
--- 只能按原参数删掉重建（先建后删，避免创建失败时连原断点一起丢掉）。
---@param bp table list_breakpoints() 返回的断点
---@param condition string?
---@param hit string? 命中次数（DAP 协议是字符串）
---@return boolean ok
local function recreate_custom_breakpoint(bp, condition, hit)
	local manager = require("dap-extensions.manager")
	local cfg = bp.config or {}
	local new_bp

	if bp.type == "function" then
		new_bp = manager.add_function_breakpoint(cfg.function_name, {
			condition = condition,
			hitCondition = hit,
			bufnr = cfg.bufnr,
			line = cfg.line,
		})
	elseif bp.type == "data" then
		new_bp = manager.add_data_breakpoint(cfg.expression, {
			accessType = cfg.accessType,
			condition = condition,
			hitCondition = hit,
			bufnr = cfg.bufnr,
			line = cfg.line,
		})
	elseif bp.type == "instruction" then
		local access = cfg.accessType or "execute"
		local addr = cfg.instruction_reference
		local opts = { condition = condition, hitCondition = hit, offset = cfg.offset }
		if access == "execute" then
			new_bp = manager.add_hardware_execute_breakpoint(addr, opts)
		elseif access == "read" then
			new_bp = manager.add_hardware_read_breakpoint(addr, cfg.size or 1, opts)
		elseif access == "write" then
			new_bp = manager.add_hardware_write_breakpoint(addr, cfg.size or 1, opts)
		elseif access == "readWrite" then
			new_bp = manager.add_hardware_access_breakpoint(addr, cfg.size or 1, opts)
		end
	elseif bp.type == "column" then
		new_bp = manager.add_column_breakpoint(cfg.line, cfg.column, {
			condition = condition,
			hitCondition = hit,
			bufnr = cfg.bufnr,
		})
	end

	if not new_bp then
		return false
	end

	manager.remove_breakpoint(bp.id)
	if bp.enabled == false then
		manager.set_breakpoint_enabled(new_bp.id, false)
	end
	return true
end

--- 条件/命中次数/日志断点输入面板（dap-extensions popup）
--- 光标行上已有断点时预填其现有配置；原生断点直接改写，自定义断点则重建。
local function set_conditional_breakpoint()
	local popup = require("dap-extensions.ui.popup")

	-- 必须在打开弹窗之前捕获目标位置：popup.open 会创建浮窗并把当前 buffer/光标
	-- 切到输入框上，之后再取 nvim_get_current_buf() 拿到的是弹窗的缓冲区。
	local bufnr = vim.api.nvim_get_current_buf()
	local lnum = vim.api.nvim_win_get_cursor(0)[1]

	-- 原生断点在 nvim-dap 的 sign group 里，自定义断点在 dap-extensions 里，两边都要查
	local existing = require("dap_ext.breakpoint_state").breakpoint_at_line(bufnr, lnum)
	local defaults = { condition = "", hit = "", log = "" }
	local custom_bp = nil

	if existing and existing.kind == "native" then
		local bp = existing.bp
		-- get() 返回的是 camelCase：logMessage / hitCondition
		defaults.condition = bp.condition or ""
		defaults.hit = bp.hitCondition or ""
		defaults.log = bp.logMessage or ""
	elseif existing and existing.kind == "custom" then
		custom_bp = existing.bp
		local cfg = custom_bp.config or {}
		defaults.condition = cfg.condition or ""
		defaults.hit = cfg.hitCondition or ""
	end

	popup.open({
		fields = {
			{ key = "condition", label = "条件(可选)", default = defaults.condition },
			{ key = "hit", label = "命中次数(可选)", default = defaults.hit },
			{ key = "log", label = "日志消息(可选)", default = defaults.log },
		},
		on_submit = function(values)
			local condition = values.condition ~= "" and values.condition or nil
			-- 注意：dap.toggle_breakpoint 的 hit_condition 必须是字符串（内部有 assert），
			-- 这里保留原始字符串，tonumber 的数值只用于校验和展示。
			local hit_str = values.hit ~= "" and values.hit or nil
			local hit = hit_str and tonumber(hit_str) or nil
			local log = values.log ~= "" and values.log or nil

			if hit_str and not hit then
				vim.notify("⚠️ 命中次数必须为数字！", vim.log.levels.ERROR)
				return
			end

			if custom_bp then
				-- 自定义断点（函数/数据/硬件/列）不支持日志消息，只有条件与命中次数
				if log then
					vim.notify(
						("ℹ️ %s 断点不支持日志消息，已忽略"):format(custom_bp.type),
						vim.log.levels.WARN
					)
				end
				if not recreate_custom_breakpoint(custom_bp, condition, hit_str) then
					vim.notify("❌ 自定义断点重建失败，原断点未修改", vim.log.levels.ERROR)
					return
				end
				print(
					("✔️ %s 断点已更新：条件=%s 次数=%s"):format(
						custom_bp.type,
						condition or "无",
						hit or "无"
					)
				)
				sync_after_set()
				return
			end

			-- 用 breakpoints.toggle 而不是 dap.toggle_breakpoint：后者没有 bufnr/lnum
			-- 参数，会作用在当前缓冲区（即弹窗）上。
			-- replace：不加的话 toggle 语义是「已有断点就删掉」，不会写入新条件。
			require("dap.breakpoints").toggle({
				condition = condition,
				hit_condition = hit_str,
				log_message = log,
				replace = existing ~= nil and existing.kind == "native" or false,
			}, bufnr, lnum)
			print(
				("✔️ 断点已设置：条件=%s 次数=%s 日志=%s"):format(
					condition or "无",
					hit or "无",
					log or "无"
				)
			)
			sync_after_set()
		end,
	})
end

--- 选择 DAP 日志级别
local function set_debuglog()
	local dap = require("dap")
	local desc = {
		TRACE = "追踪：最详细的日志信息",
		DEBUG = "调试：调试信息",
		INFO = "信息：一般信息，默认级别",
		WARN = "警告：警告信息",
		ERROR = "错误：错误信息",
	}
	vim.ui.select({ "TRACE", "DEBUG", "INFO", "WARN", "ERROR" }, {
		prompt = "📊 选择 DAP 日志级别:",
		format_item = function(item)
			return string.format("📝 %-10s . %s", item, desc[item])
		end,
	}, function(choice)
		if choice then
			dap.set_log_level(choice)
			print(string.format("✔️ DAP 日志级别设置为: %s", choice))
		else
			print("❌ 未选择日志级别，操作已取消")
		end
	end)
end

--- 当前 buffer 上所有断点的行号（原生断点 + dap-extensions 自定义断点），升序去重。
--- 全项目所有断点（原生断点 + dap-extensions 自定义断点），按文件路径、行号排序。
--- 同一文件的断点按行号相邻，所以「先把当前文件跳完，再跨文件」是排序的自然结果。
---@return { bufnr: integer, line: integer, path: string }[]
function M.all_breakpoints()
	local seen, entries = {}, {}

	local function add(bufnr, line)
		if type(bufnr) ~= "number" or bufnr == 0 or type(line) ~= "number" then
			return
		end
		local key = bufnr .. ":" .. line
		if seen[key] then
			return
		end
		seen[key] = true
		entries[#entries + 1] = {
			bufnr = bufnr,
			line = line,
			path = vim.api.nvim_buf_get_name(bufnr),
		}
	end

	local ok, bps = pcall(function()
		return require("dap.breakpoints").get()
	end)
	if ok and type(bps) == "table" then
		for bufnr, list in pairs(bps) do
			for _, bp in ipairs(list) do
				add(bufnr, bp.line)
			end
		end
	end

	-- 函数/数据/硬件/列断点只存在 dap-extensions 的注册表中；
	-- 函数/数据断点没有 bufnr，不参与文件跳转。
	local ok_mgr, manager = pcall(require, "dap-extensions.manager")
	if ok_mgr and type(manager.list_breakpoints) == "function" then
		local ok_list, list = pcall(manager.list_breakpoints)
		if ok_list and type(list) == "table" then
			for _, bp in ipairs(list) do
				local cfg = bp.config or {}
				add(cfg.bufnr, cfg.line)
			end
		end
	end

	table.sort(entries, function(a, b)
		if a.path ~= b.path then
			return a.path < b.path
		end
		return a.line < b.line
	end)
	return entries
end

--- 当前 buffer 上所有断点的行号（原生断点 + dap-extensions 自定义断点），升序去重。
---@param bufnr? integer
---@return integer[]
function M.buffer_breakpoint_lines(bufnr)
	bufnr = (bufnr and bufnr ~= 0) and bufnr or vim.api.nvim_get_current_buf()
	local lines = {}
	for _, bp in ipairs(M.all_breakpoints()) do
		if bp.bufnr == bufnr then
			lines[#lines + 1] = bp.line
		end
	end
	return lines
end

--- 跳到下一个 / 上一个断点：先跳完当前文件，再跨 buffer，越界回绕。
---@param direction integer 1=下一个，-1=上一个
---@return boolean moved
function M.jump_breakpoint(direction)
	local entries = M.all_breakpoints()
	if #entries == 0 then
		vim.notify("没有任何断点", vim.log.levels.INFO)
		return false
	end

	local cur = {
		path = vim.api.nvim_buf_get_name(0),
		line = vim.api.nvim_win_get_cursor(0)[1],
	}

	local function before(a, b)
		if a.path ~= b.path then
			return a.path < b.path
		end
		return a.line < b.line
	end

	local target
	if direction > 0 then
		for _, e in ipairs(entries) do
			if before(cur, e) then
				target = e
				break
			end
		end
		target = target or entries[1]
	else
		for i = #entries, 1, -1 do
			if before(entries[i], cur) then
				target = entries[i]
				break
			end
		end
		target = target or entries[#entries]
	end

	-- 目标 buffer 已在当前 tab 的其它窗口显示就切过去，否则在当前窗口换 buffer
	local win = vim.fn.bufwinid(target.bufnr)
	if win ~= -1 and win ~= vim.api.nvim_get_current_win() then
		vim.api.nvim_set_current_win(win)
	elseif target.bufnr ~= vim.api.nvim_get_current_buf() then
		vim.api.nvim_win_set_buf(0, target.bufnr)
	end

	vim.api.nvim_win_set_cursor(0, { target.line, 0 })
	pcall(vim.cmd, "normal! zv")
	return true
end

function M.setup()
	local dap = require("dap")
	local dap_ext = require("dap-extensions")
	local breakpoint_state = require("dap_ext.breakpoint_state")
	local widgets = require("dap.ui.widgets")
	local sidebar = nil

	-- ▶ 控制
	vim.keymap.set("n", "<leader>dr", dap.continue, { desc = "[D]ap [C]ontinue / [S]tart" })

	-- 运行本项目上次使用的调试配置（无 picker；无记录时回退到选择器）
	vim.keymap.set("n", "<leader>dL", function()
		require("dap_ext.persist").continue_last(0)
	end, { desc = "[D]ap [L]ast config" })

	-- 生成项目调试配置模板 .nvim/dap.lua
	vim.keymap.set("n", "<leader>dP", function()
		require("dap_ext.project").init(0)
	end, { desc = "[D]ap [P]roject config template" })

	vim.keymap.set("n", "<leader>ds", function()
		dap.terminate({
			on_done = function()
				dap.repl.close()
			end,
		})
		require("dap-view").virtual_text_disable()
		require("dap-extensions.ui.virtual_text").clear_all()
	end, { desc = "[D]ap [T]erminate" })

	vim.keymap.set("n", "<leader>dp", dap.pause, { desc = "[D]ap [P]ause" })

	-- 运行到光标：会话内 <S-Right>，见下方 step_keys / arrows
	-- 跳到指定行需要输入行号，不是“移动一步”，所以保留命令式 <leader>dg
	local function goto_line()
		vim.ui.input({ prompt = " 󰙎 输入行号: " }, function(input)
			if input then
				local line = tonumber(input)
				if line then
					dap.goto_(line)
				else
					print("无效的行号")
				end
			end
		end)
	end

	vim.keymap.set("n", "<leader>dg", goto_line, { desc = "[D]ap [G]oto line" })

	--- 高级断点键位的失效保护：不满足条件时只给一条 WARN，绝不抛 Lua 错误。
	---@param label string 中文名，用于提示
	---@param cap string? DAP capability 字段名（如 "supportsFunctionBreakpoints"）
	---@param need_session boolean 是否必须有活动会话（列断点靠实测能力，必须有）
	---@param fn function 真正执行的命令
	local function guard(label, cap, need_session, fn)
		return function()
			local session = dap.session()
			if need_session and not session then
				vim.notify(label .. "：需要先启动调试会话（<F5>）", vim.log.levels.WARN)
				return
			end
			if session and cap and session.capabilities and session.capabilities[cap] ~= true then
				vim.notify(
					("%s：当前调试器不支持（%s = false），已忽略"):format(label, cap),
					vim.log.levels.WARN
				)
				return
			end
			local ok, err = pcall(fn)
			if not ok then
				vim.notify(("%s失败：%s"):format(label, err), vim.log.levels.WARN)
			end
		end
	end

	-- 💡 断点管理
	vim.keymap.set("n", "<leader>db", function()
		local bufnr = vim.api.nvim_get_current_buf()
		local line = vim.api.nvim_win_get_cursor(0)[1]

		local bps = dap_ext.list_breakpoints()
		local ext_bp = nil

		for _, bp in ipairs(bps) do
			if bp.config.bufnr == bufnr and bp.config.line == line then
				ext_bp = bp
				break
			end
		end

		if ext_bp then
			-- 有扩展断点，删除它
			local bp_type = ext_bp.type == "column" and "column" or ext_bp.type
			dap_ext.delete_breakpoint_at_current_line()
			vim.notify(string.format("✓ Deleted %s breakpoint at line %d", bp_type, line), "info")
		else
			-- 没有扩展断点，使用原生行断点
			local old_count = #dap_ext.list_breakpoints()
			dap.toggle_breakpoint()
			breakpoint_state.sync_breakpoints()
			local new_count = #dap_ext.list_breakpoints()

			if new_count > old_count then
				vim.notify(string.format("✓ Added line breakpoint at line %d", line), "info")
			else
				vim.notify(string.format("✓ Removed line breakpoint at line %d", line), "info")
			end
		end
	end, { desc = "[D]ap 断点开关（智能）" })

	-- 列断点：adapter 需要实测 setBreakpoints 才知是否支持 → 必须先有会话
	vim.keymap.set(
		"n",
		"<leader>di",
		guard("列断点", nil, true, dap_ext.commands.add_column_breakpoint),
		{ desc = "[D]ap [C]olumn breakpoint (with conditions)" }
	)

	vim.keymap.set(
		"n",
		"<leader>dI",
		guard("列断点", nil, true, dap_ext.commands.quick_column_breakpoint),
		{ desc = "[D]ap [C]olumn breakpoint (quick)" }
	)

	vim.keymap.set("n", "<leader>do", function()
		set_conditional_breakpoint()
		breakpoint_state.sync_breakpoints()
	end, { desc = "[D]ap [C]onditional breakpoint" })

	-- 函数 / 数据 / 硬件断点：无会话时可以作为 pending 先建着（nvim-dap 的惯例），
	-- 有会话时先看 adapter 能力，不支持就只 WARN 一条，不弹报错栈
	vim.keymap.set(
		"n",
		"<leader>df",
		guard("函数断点", "supportsFunctionBreakpoints", false, dap_ext.commands.add_function_breakpoint),
		{ desc = "[D]ap [F]unction breakpoint" }
	)

	vim.keymap.set(
		"n",
		"<leader>dd",
		guard("数据断点", "supportsDataBreakpoints", false, dap_ext.commands.add_data_breakpoint),
		{ desc = "[D]ap [D]ata breakpoint" }
	)

	vim.keymap.set(
		"n",
		"<leader>dh",
		guard("硬件断点", "supportsInstructionBreakpoints", false, dap_ext.commands.add_hardware_breakpoint),
		{ desc = "[D]ap [H]ardware breakpoint" }
	)

	-- 启用/禁用断点
	vim.keymap.set("n", "<leader>dt", function()
		dap_ext.commands.toggle_breakpoint_enabled()
	end, { desc = "[D]ap 启用 / 禁用断点" })

	-- 删除当前行断点
	vim.keymap.set("n", "<leader>dD", function()
		dap_ext.delete_breakpoint_at_current_line()
	end, { desc = "[D]ap [D]elete breakpoint at current line" })

	-- 选择删除断点
	vim.keymap.set("n", "<leader>dS", function()
		dap_ext.toggle_breakpoint_deletion()
	end, { desc = "[D]ap [S]elect breakpoint to delete" })

	-- 查看所有断点（扩展断点）
	vim.keymap.set("n", "<leader>dla", function()
		dap_ext.commands.list_breakpoints()
	end, { desc = "[D]ap List all breakpoints" })

	-- 查询并显示调试器能力
	vim.keymap.set("n", "<leader>dvc", function()
		require("dap-extensions.capabilities").show()
	end, { desc = "[D]ap Show [C]a[P]abilities" })

	-- 清除所有断点
	vim.keymap.set("n", "<leader>dC", function()
		dap_ext.clear_breakpoints()
		dap.clear_breakpoints()
		breakpoint_state.clear_all_breakpoints()
		print("Cleared all breakpoints")
	end, { desc = "[D]ap [C]lear all breakpoints" })

	-- 🔍 评估 / 日志
	vim.keymap.set("n", "<leader>da", function()
		if vim.fn.mode() == "v" then
			local lines = vim.fn.getregion(vim.fn.getpos("."), vim.fn.getpos("v"))
			dap.repl.open()
			dap.repl.execute(table.concat(lines, "\n"))
		else
			dap.repl.open()
			dap.repl.execute(vim.fn.expand("<cexpr>"))
		end
	end, { desc = "[D]ap [E]valuate expression" })

	-- 查看所有断点（quickfix）
	vim.keymap.set("n", "<leader>dq", function()
		dap.list_breakpoints()
		vim.cmd("copen")
	end, { desc = "[D]ap [L]ist breakpoints (quickfix)" })

	-- 在所有 buffer 的断点之间跳转（含 dap-extensions 自定义断点），先当前文件再跨文件
	-- 注: ]b / [b 已被 bufferline 占用（切换 buffer），断点用大写 ]B / [B
	vim.keymap.set("n", "]B", function()
		M.jump_breakpoint(1)
	end, { desc = "下一个断点（跨 buffer）" })
	vim.keymap.set("n", "[B", function()
		M.jump_breakpoint(-1)
	end, { desc = "上一个断点（跨 buffer）" })

	-- REPL / Eval 相关映射
	vim.keymap.set("n", "<leader>dve", "<cmd>DapEval<cr>", { desc = "[D]ap [E]val expression" })
	vim.keymap.set("n", "<leader>dvr", function()
		dap.repl.toggle()
	end, { desc = "[D]ap [R]EPL toggle" })

	-- 🔧 作用域 / 堆栈 / 会话 / 线程
	vim.keymap.set("n", "<leader>dvs", function()
		if not sidebar then
			sidebar = widgets.sidebar(widgets.scopes, { width = 40, winblend = 15, signcolumn = "no" })
		end
		sidebar.toggle()
	end, { desc = "[D]ap [S]copes sidebar" })

	vim.keymap.set("n", "<leader>dvf", function()
		widgets.cursor_float(widgets.frames, { border = "rounded" })
	end, { desc = "[D]ap [F]rames float" })

	vim.keymap.set("n", "<leader>dvt", function()
		widgets.cursor_float(widgets.threads, { border = "rounded" })
	end, { desc = "[D]ap [T]hreads float" })

	vim.keymap.set("n", "<leader>dvS", function()
		widgets.cursor_float(widgets.sessions, { border = "rounded" })
	end, { desc = "[D]ap [S]essions float" })

	-- 日志相关
	vim.keymap.set("n", "<leader>dvl", "<cmd>DapShowLog<cr>", { desc = "[D]ap [L]og show" })
	vim.keymap.set("n", "<leader>dvL", set_debuglog, { desc = "[D]ap [L]og level set" })

	-- 查看光标下变量 / 自动刷新表达式
	vim.keymap.set("n", "<leader>dvE", function()
		widgets.preview(nil, {
			listener = {
				"event_stopped",
				"event_continued",
				"event_terminated",
				"event_initialized",
				"event_thread",
				"event_breakpoint",
			},
		})
	end, { desc = "[D]ap [E]xpressions preview" })

	vim.api.nvim_create_autocmd("FileType", {
		pattern = { "dap-repl", "dap-view-term", "dap-view", "" },
		group = vim.api.nvim_create_augroup("dapui_keymaps", { clear = true }),
		desc = "Fix and add insert-mode keymaps for dap-repl",
		callback = function()
			vim.opt.signcolumn = "no"
			-- 向下浏览补全项：blink 菜单优先（tab 已被改成 select_next），
			-- 其次原生 pum（dap-repl 的 omnifunc 走这个），最后退回缩进。
			-- 注意 blink 用浮动窗而非 pum，所以 pumvisible() 不能当 "补全是否可见" 用。
			vim.keymap.set("i", "<tab>", function()
				local ok, cmp = pcall(require, "blink.cmp")
				if ok and cmp.is_menu_visible() then
					cmp.select_next()
					return ""
				end
				return vim.fn.pumvisible() == 1 and "<C-n>" or "<Tab>"
			end, { buffer = true, expr = true, desc = "Tab Completion in dap-repl" })
			-- 向上浏览补全项
			vim.keymap.set("i", "<S-Tab>", function()
				local ok, cmp = pcall(require, "blink.cmp")
				if ok and cmp.is_menu_visible() then
					cmp.select_prev()
					return ""
				end
				return vim.fn.pumvisible() == 1 and "<C-p>" or "<S-Tab>"
			end, { buffer = true, expr = true, desc = "Reverse Tab Completion in dap-repl" })
			-- 选择补全项：blink 菜单优先（<CR> 在 enter preset 里是 accept），
			-- 其次原生 pum，最后保持普通换行
			vim.keymap.set("i", "<CR>", function()
				local ok, cmp = pcall(require, "blink.cmp")
				if ok and cmp.is_menu_visible() then
					cmp.accept()
					return ""
				end
				return vim.fn.pumvisible() == 1 and "<C-y>" or "<CR>"
			end, { buffer = true, expr = true, desc = "Confirm completion or Insert newline in dap-repl" })
			vim.keymap.set("n", "<CR>", function()
				return vim.fn.pumvisible() == 1 and "<C-y>" or "<CR>"
			end, { buffer = true, expr = true, desc = "Confirm completion or Insert newline in dap-repl" })
		end,
	})

	do
		-- 处理 K（DAP hover）与 [d / ]d（frame up/down）的覆盖与恢复。
		-- active_sessions 记录仍在调试的会话 id：多会话 / restart 时只保存一次原始映射，
		-- 只在最后一个会话结束时恢复，避免误删或把 DAP 映射当作原始映射。
		-- 释放挂在 event_terminated 和 on_session 两处：terminate / disconnect / 进程被杀
		-- 时适配器不一定发 terminated 事件，只靠 terminated 会残留 DAP 键位。
		local override_keys = { "K", "[d", "]d" }
		-- 单步用方向键表达语义：→ 进入、← 退出、↓ 步过、↑ 步回。
		-- `Shift+←` 是“继续跑到光标处”（run to cursor），和单步同属“移动执行位置”。
		-- 归一化模式下方向键是内建行为而不是映射，调试结束后删掉覆盖就自动还原默认功能。
		local step_keys = { "<Right>", "<Left>", "<Down>", "<Up>", "<S-Right>" }
		local hover_desc = "[D]ap [H]over"
		local saved_globals = {} -- lhs -> map（全局映射）
		local saved_buffers = {} -- 各 buffer 的局部映射
		local active_sessions = {} -- session id -> true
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

		local function save_global_keymap(key)
			for _, map in ipairs(vim.api.nvim_get_keymap("n")) do
				if map.lhs == key then
					saved_globals[key] = map
					pcall(vim.keymap.del, "n", key)
					break
				end
			end
		end

		local function save_buffer_keymaps(key)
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
				require("dap.ui.widgets").hover()
			end, { silent = true, desc = hover_desc })

			vim.keymap.set("n", "[d", function()
				require("dap").up()
			end, { silent = true, desc = "[D]ap [U]p frame" })

			vim.keymap.set("n", "]d", function()
				require("dap").down()
			end, { silent = true, desc = "[D]ap [D]own frame" })

			local arrows = {
				{ "<Right>", "step_into", "[D]ap [I]nto →" },
				{ "<Left>", "step_out", "[D]ap [O]ut ←" },
				{ "<Down>", "step_over", "[D]ap [O]ver ↓" },
				{ "<Up>", "step_back", "[D]ap [B]ack ↑" },
				{ "<S-Right>", "run_to_cursor", "[D]ap [R]un to [C]ursor ⇧→" },
			}
			for _, item in ipairs(arrows) do
				local key, action, desc = item[1], item[2], item[3]
				vim.keymap.set("n", key, function()
					require("dap")[action]()
				end, { silent = true, desc = desc })
			end
		end

		--- 会话开始：第一个会话负责切换编辑器状态并覆盖键位
		local function activate(session)
			local id = session and session.id or "unknown"
			if active_sessions[id] then
				return
			end
			local first = next(active_sessions) == nil
			active_sessions[id] = true
			if not first then
				return
			end

			vim.g.dap_active = true
			require("lib.context").set_debug(true)
			pcall(vim.lsp.inlay_hint.enable, false)
			pcall(vim.diagnostic.enable, false)
			pcall(function()
				require("dap-view").virtual_text_enable()
			end)

			if overridden then
				return
			end
			overridden = true
			for _, key in ipairs(override_keys) do
				save_global_keymap(key)
				save_buffer_keymaps(key)
			end
			-- 方向键只覆盖全局映射，不动各 buffer 的局部键位
			for _, key in ipairs(step_keys) do
				save_global_keymap(key)
			end
			set_dap_keys()
		end

		--- 会话结束：最后一个会话结束时恢复键位与编辑器状态
		local function release(session_id)
			if session_id then
				active_sessions[session_id] = nil
			end
			if next(active_sessions) ~= nil then
				return
			end
			-- 没配对过 activate（适配器未初始化就退出）时不删任何映射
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
			-- 兜底：会话期间新建 buffer 上设的 DAP hover 局部映射不在 saved_buffers 里，
			-- 按 desc 精确清掉，避免残留 K
			for _, buf in ipairs(vim.api.nvim_list_bufs()) do
				for _, map in ipairs(vim.api.nvim_buf_get_keymap(buf, "n")) do
					if map.lhs == "K" and map.desc == hover_desc then
						pcall(vim.api.nvim_buf_del_keymap, buf, "n", "K")
					end
				end
			end
			restore_all()

			vim.g.dap_active = false
			require("lib.context").set_debug(false)
			-- 不要全局 enable(true)：会绕过 per-project/per-buffer 的设置。交回
			-- lsp_ext 按状态重算（state.get("lsp.diagnostics"/"lsp.inlay_hints")）
			pcall(function()
				require("lsp_ext.autocmds").refresh()
			end)
			pcall(function()
				require("dap-view").virtual_text_disable()
			end)
		end

		dap.listeners.after["event_initialized"]["me"] = function(session)
			activate(session)
		end

		dap.listeners.after["event_terminated"]["me"] = function(session)
			release(session and session.id)
		end

		-- 兜底：terminate / disconnect / 调试进程被杀时不一定会收到 terminated 事件，
		-- 但会话关闭一定会走 set_session(nil)，借此释放键位
		dap.listeners.on_session["me_keys"] = function(old, new)
			if old and old.closed and (not new or new.id ~= old.id) then
				release(old.id)
			end
		end
	end
end

return M
