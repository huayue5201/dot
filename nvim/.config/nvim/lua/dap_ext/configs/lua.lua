-- Lua 调试：osv（attach 到运行中的 Neovim）与 EmmyLua（独立 Lua 程序）
local M = {}

function M.adapters(core)
	core.register_adapter({
		type = "nlua",
		transport = function(config)
			return {
				kind = "tcp",
				host = (config and config.host) or "127.0.0.1",
				port = (config and config.port) or 8086,
			}
		end,
		schema = {
			attach = {
				type = "object",
				properties = {
					host = { type = "string", default = "127.0.0.1" },
					port = { type = "integer", default = 8086 },
				},
			},
		},
	})

	local emmylua_bin = "emmylua_dap"
	if vim.fn.executable("emmylua_dap") ~= 1 then
		emmylua_bin = vim.fn.expand("~/Downloads/bin/emmylua_dap")
	end
	core.register_adapter({
		type = "emmylua",
		command = emmylua_bin,
		args = {},
		schema = {
			launch = {
				type = "object",
				properties = {
					host = { type = "string", default = "localhost" },
					port = { type = "integer", default = 9966 },
					sourcePaths = { type = "array", items = { type = "string" } },
					ext = { type = "array", items = { type = "string" } },
				},
			},
			attach = {
				type = "object",
				properties = {
					host = { type = "string", default = "localhost" },
					port = { type = "integer", default = 9966 },
					sourcePaths = { type = "array", items = { type = "string" } },
				},
			},
		},
		prepare = function(config)
			-- 启动目录在 setup 时求值会写死，之后 :cd 到别的项目会解析错源码路径
			if config.sourcePaths == nil then
				config.sourcePaths = { vim.fn.getcwd() }
			end
			return config
		end,
	})
end

function M.configs()
	return {
		{ name = "Lua: attach 到运行中的 Neovim", type = "nlua", request = "attach" },
		{
			name = "Lua: EmmyLua Debug",
			type = "emmylua",
			request = "launch",
			host = "localhost",
			port = 9966,
			ext = { ".lua", ".lua.txt", ".lua.bytes" },
			ideConnectDebugger = true,
		},
	}
end

return M
