-- JavaScript / TypeScript / js-debug（pwa-node）
local dap_server = vim.fn.expand(
	"~/.local/share/nvim/mason/packages/js-debug-adapter/js-debug/src/dapDebugServer.js"
)

return {
	adapters = {
		["pwa-node"] = {
			type = "spawn_tcp",
			command = "node",
			args = { dap_server, "{port}", "127.0.0.1" },
			keep = { "type", "__pendingTargetId" },
		},
	},
	configurations = {
		javascript = {
			{
				name = "JavaScript: Current File",
				type = "pwa-node",
				request = "launch",
				program = "${file}",
				cwd = "${workspaceFolder}",
			},
			{
				name = "JavaScript: Attach to Node (--inspect)",
				type = "pwa-node",
				request = "attach",
				address = "127.0.0.1",
				port = function()
					return require("dap-core.attach").port("Node --inspect port: ", "9229")
				end,
				cwd = "${workspaceFolder}",
			},
		},
		typescript = {
			{
				name = "TypeScript: Current File",
				type = "pwa-node",
				request = "launch",
				program = "${file}",
				cwd = "${workspaceFolder}",
			},
			{
				name = "TypeScript: Attach to Node (--inspect)",
				type = "pwa-node",
				request = "attach",
				address = "127.0.0.1",
				port = function()
					return require("dap-core.attach").port("Node --inspect port: ", "9229")
				end,
				cwd = "${workspaceFolder}",
			},
		},
	},
}
