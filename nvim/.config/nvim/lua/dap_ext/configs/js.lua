-- JavaScript / TypeScript 调试：js-debug（mason 的 js-debug-adapter）
-- 描述符由 dap-core 内建（lua/dap-ext/adapters/js.lua），会自动探测 mason 的 dapDebugServer.js。
local ws = "${workspaceFolder}"

local M = {}

function M.configs()
	return {
		{
			name = "JavaScript: 当前文件",
			type = "js",
			request = "launch",
			program = "${file}",
			cwd = ws,
			console = "internalConsole",
			sourceMaps = true,
		},
		{
			name = "TypeScript: 当前文件",
			type = "js",
			request = "launch",
			program = "${file}",
			cwd = ws,
			console = "internalConsole",
			sourceMaps = true,
		},
		{
			name = "JavaScript: attach 到 Node（9229）",
			type = "js",
			request = "attach",
			address = "127.0.0.1",
			port = 9229,
			cwd = ws,
			sourceMaps = true,
		},
	}
end

return M
