-- dap-core：DAP 核心 + 适配器/扩展 + AI 工具（本地插件）
--
-- 本文件是一份完整示范配置：下面列出 dap.setup() 支持的全部配置项，
-- 当前取值保持本机原有行为；不需要的项可以删除或改成注释。
--
-- 核心模型全部是纯数据表：dap.adapters.<name> 与 dap.configurations.<filetype>，
-- 与 nvim-dap 用法一致（filetype 即绑定键），不需要 register/bind 方法。
-- UI 相关配置见同目录的 dap-ui.lua。
return {
	-- 本地插件目录（相对路径由 lazy.nvim 展开）
	dir = "~/neovim-plugins/dap-core.nvim",
	name = "dap-core",
	-- 调试核心必须尽早加载，不能懒加载
	lazy = false,
	dependencies = {
		-- Lua 调试（osv）：给 nvim 进程本身提供 DAP server
		"jbyuki/one-small-step-for-vimkind",
	},
	config = function()
		local dap = require("dap-core")

		-- 适配器与启动配置放在配置根目录的 dap/<name>.lua（类似 lsp/，一个适配器一个文件）。
		-- 适配器文件只返回 { adapters = {...}, configurations = {...} } 纯表，不自动注册；
		-- 这里在 dap.setup() 之前加载进 dap.adapters / dap.configurations。
		require("dap-ext.adapters_dir").load()

		dap.setup({
			-- ── 适配器与启动配置 ────────────────────────────────────────────────
			-- 内联声明适配器表，等价于 dap.adapters.<name> = {...}；
			-- 本项目通过 dap/<name>.lua 自动加载，故留空表。
			adapters = {},
			-- 内联启动配置。数组形式与 dap.configurations[ft] 合并；
			-- 映射形式（{ [filetype] = { ... } }）按 filetype 追加。
			configurations = {},
			-- launch.json 风格的 inputs 定义或已填值（${input:name} 替换用）。
			inputs = {},
			-- 全局源码路径映射（远端路径 → 本地路径）。launch 配置里的 pathMappings 优先级更高。
			-- 例如：{ ["/remote/src"] = "/local/src" }
			path_mappings = {},
			-- 别名：pathMappings（与 path_mappings 等价，任选其一）
			-- pathMappings = {},
			-- 可选的单文件断点持久化路径（设置后额外按这个文件存取断点）。
			-- breakpoint_file = vim.fn.stdpath("state") .. "/dap-core/breakpoints.json",

			-- ── 断点持久化 ──────────────────────────────────────────────────────
			-- 默认按项目自动持久化：~/.local/state/nvim/dap-core/breakpoints/<hash>.json。
			-- true/省略 = 默认开启；false = 关闭；也可传表自定义目录/根目录：
			breakpoint_state = {
				-- 目录，默认 stdpath("state") .. "/dap-core/breakpoints"
				dir = nil,
				-- 项目根目录，默认当前工作目录 vim.fn.getcwd()
				root = nil,
			},
			-- 也可用 vim.g.dap_core_no_persist = 1 全局关闭。

			-- ── 通信与超时 ──────────────────────────────────────────────────────
			-- DAP 请求默认超时（毫秒）。initialize/configurationDone/disconnect/terminate
			-- 等阶段有各自的默认超时；单请求可通过配置覆盖。
			request_timeout = 30000,
			-- 额外 capabilities 覆写（传给 initialize 的 client capabilities 补充表）。
			-- 例如：{ supportsRunInTerminalRequest = true }（dap-ui 会自行声明）
			-- caps = {},

			-- ── 线日志（协议原文 + 诊断信息） ───────────────────────────────────
			log = {
				-- 默认关闭；true 时开启环形缓冲日志（可用于 :DapShowLog / AI 读取）
				enabled = false,
				-- 日志级别："error" | "warn" | "info" | "debug"
				level = "info",
				-- 是否记录 DAP 收发原始 JSON；level = "debug" 时自动开启
				wire = false,
				-- 同时追加写入文件（nil = 只保留内存环形缓冲）
				path = nil,
				-- 自定义行接收回调：function(line: string)
				-- sink = function(line) end,
			},

			-- ── 环境注入（高级） ────────────────────────────────────────────────
			-- 默认实现基于 vim；纯 Lua 测试宿主或不使用 nvim UI 时可整体替换。
			-- 未提供字段沿用默认实现，以下为全部可覆写字段：
			env = {
				-- notify = function(msg, level) vim.notify(tostring(msg), level or vim.log.levels.INFO, { title = "dap-core" }) end,
				-- schedule = function(fn)
				-- 	if vim.in_fast_event() then
				-- 		vim.schedule(fn)
				-- 	else
				-- 		fn()
				-- 	end
				-- end,
				-- set_timeout = function(fn, ms)
				-- 	local timer = (vim.uv or vim.loop).new_timer()
				-- 	timer:start(ms, 0, function()
				-- 		timer:stop()
				-- 		timer:close()
				-- 		fn()
				-- 	end)
				-- 	return function()
				-- 		if not timer:is_closing() then
				-- 			timer:stop()
				-- 			timer:close()
				-- 		end
				-- 	end
				-- end,
				-- cwd = function() return vim.fn.getcwd() end,
				-- filetype = function() return vim.bo.filetype end,
				-- current_file = function()
				-- 	local f = vim.fn.expand("%:p")
				-- 	return f ~= "" and f or nil
				-- end,
				-- now = function() return (vim.uv or vim.loop).now() end,
				-- run_in_terminal = function(spec, cb)
				-- 	-- spec = { kind, cwd, args, env, title }；must call cb({ processId = ... })
				-- end,
			},
			-- 备份：workspace_folder / file 可由调用方在 config_context 显式传入；
			-- 默认在真正 launch 时从当前 cwd/当前 buffer 解析，无需在 setup() 中指定。
			-- workspace_folder = vim.fn.getcwd(),
			-- file = vim.fn.expand("%:p"),
		})

		-- probe-rs 适配器 + 芯片/SVD/ELF 解析 + RTT 流桥接（项目级扩展，内部注册适配器/键位）
		require("dap_ext.probe_rs").setup()

		-- Lua 调试服务端（osv）：只在 lua 文件里映射
		require("dap-ui.keymaps").apply({
			defaults = false,
			mappings = {
				["<leader>rl"] = {
					fn = function()
						require("osv").launch({ port = 8086 })
					end,
					filetypes = { "lua" },
					desc = "[R]un [L]ua: 启动 osv（Lua 调试服务端）",
				},
			},
		})
	end,
}
