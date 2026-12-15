-- lua/dap_ext/probe_rs.lua
-- probe-rs（Rust 嵌入式调试器）适配：adapter 描述符、项目配置生成、RTT 输出桥接。
-- 只依赖 dap-core / dap-ui 的公开 API，不依赖 nvim-dap。
local M = {}

local project = require("dap_ext.project")

---@param bufnr number|nil
---@return table[] 配置表数组（非嵌入式项目返回空表）
function M.build_configs(bufnr)
	if project.kind(bufnr) ~= "embedded" then
		return {}
	end
	local root = project.root(bufnr)
	local env = project.env_config(bufnr) or {}
	local prs = require("lib.probe_rs")

	-- chip 优先级：.nvim/dap.lua 显式声明 > 元数据 > 探头缓存
	local chip = env.chip
	if not chip or chip == "" then
		chip = prs.resolve(root, "")
	end
	if chip == "" then
		chip = nil
	end

	local svdFile = env.svdFile
	if not svdFile then
		local found = vim.fn.glob(root .. "/*.svd", false, true)
		svdFile = found[1] and vim.fn.fnamemodify(found[1], ":p") or nil
	end

	local program = env.programBinary or prs.find_elf(root)

	return {
		{
			name = "probe-rs",
			type = "probe-rs-debug",
			request = "launch",
			cwd = root,
			chip = chip,
			flashingConfig = {
				flashingEnabled = program ~= nil,
				haltAfterReset = program ~= nil,
				formatOptions = { binaryFormat = "elf" },
			},
			coreConfigs = {
				{
					coreIndex = 0,
					programBinary = program,
					svdFile = svdFile,
					rttEnabled = true,
					rttChannelFormats = {
						{ channelNumber = 0, dataFormat = "String", showTimestamps = true },
						{ channelNumber = 1, dataFormat = "BinaryLE" },
					},
				},
			},
			env = { RUST_LOG = "info" },
			consoleLogLevel = "Console",
			runtimeExecutable = "probe-rs",
			runtimeArgs = { "dap-server" },
		},
	}
end

---@param dir string
---@return string[]
local function elf_candidates(dir)
	local out, seen = {}, {}
	for _, pat in ipairs({ "/build/**/*.elf", "/cmake-build-*/**/*.elf", "/target/**/*.elf", "/**/*.elf" }) do
		for _, f in ipairs(vim.fn.glob(dir .. pat, false, true)) do
			if not seen[f] then
				seen[f] = true
				out[#out + 1] = f
			end
		end
	end
	return out
end

---@param config table
local function launch(config)
	local core = require("dap-core")
	local snap = core.snapshot()
	if snap.active_session then
		core.apply({ type = "session.stop", reason = "terminate" })
	end
	local res, err = core.apply({ type = "session.launch", config = config })
	if err then
		vim.notify("probe-rs: " .. tostring(err.message or err.code), vim.log.levels.WARN)
	end
	return res
end

--- 启动 probe-rs 调试：芯片缺失时手动选，ELF 缺失时从候选里选
---@param bufnr integer|nil
function M.launch(bufnr)
	bufnr = (bufnr and bufnr ~= 0) and bufnr or vim.api.nvim_get_current_buf()
	local configs = M.build_configs(bufnr)
	local config = configs[1]
	if not config then
		vim.notify(
			'probe-rs: 当前不是嵌入式项目（可在 .nvim/dap.lua 里设 kind = "embedded"）',
			vim.log.levels.WARN
		)
		return
	end
	local prs = require("lib.probe_rs")

	local function start()
		local program = config.coreConfigs[1].programBinary
		if program then
			launch(config)
			return
		end
		local candidates = elf_candidates(config.cwd)
		vim.ui.select(candidates, { prompt = "选择要调试的 ELF" }, function(choice)
			if not choice then
				return
			end
			config.coreConfigs[1].programBinary = choice
			config.flashingConfig.flashingEnabled = true
			config.flashingConfig.haltAfterReset = true
			launch(config)
		end)
	end

	if config.chip then
		start()
		return
	end
	vim.notify("probe-rs: 未识别到芯片，手动选一个（会写入 .probe-rs-chip）", vim.log.levels.INFO)
	prs.pick_chip({ target = "project" }, function(chip)
		if not chip then
			return
		end
		config.chip = chip
		start()
	end)
end

local function rtt_channel(body)
	local ch = body.channel
	if ch == nil then
		ch = body.channelNumber
	end
	return tonumber(ch) or 0
end

local function on_event(p)
	local body = p.body or {}
	local name = p.event
	if name == "probe-rs-rtt-channel-config" then
		local ch = rtt_channel(body)
		local ok, ui = pcall(require, "dap-ui")
		if ok then
			ui.open_stream("rtt:" .. ch, { title = ("RTT %d %s"):format(ch, body.channelName or "") })
		end
	elseif name == "probe-rs-rtt-data" then
		local ch = rtt_channel(body)
		local data = body.data
		if type(data) == "string" then
			local ok, ui = pcall(require, "dap-ui")
			if ok then
				ui.open_stream("rtt:" .. ch)
				ui.streams.append("rtt:" .. ch, data)
			end
		end
	elseif name == "probe-rs-show-message" then
		if body.message then
			vim.notify("probe-rs: " .. tostring(body.message), vim.log.levels.INFO)
		end
	end
end

function M.setup()
	local core = require("dap-core")

	-- probe-rs 走 stdio：默认 single-session，不占端口
	core.register_adapter({
		type = "probe-rs-debug",
		command = "probe-rs",
		args = { "dap-server" },
		default_request = "launch",
		schema = {
			launch = {
				type = "object",
				properties = {
					chip = { type = "string" },
					cwd = { type = "string" },
				},
			},
		},
	})

	core.on("session.event", on_event)

	vim.api.nvim_create_user_command("DapProbeRs", function()
		M.launch(0)
	end, { desc = "probe-rs 调试（缺芯片/ELF 时手动选）" })

	require("dap-ui.keymaps").apply({
		defaults = false,
		mappings = {
			["<leader>dE"] = {
				fn = function()
					M.launch(0)
				end,
				filetypes = { "rust", "c", "cpp" },
				desc = "[D]ap [E]mbedded probe-rs（自动/手动选芯片）",
				cond = function(bufnr)
					return project.kind(bufnr, { quiet = true }) == "embedded"
				end,
			},
		},
	})
end

return M
