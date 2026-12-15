-- dap-ext/adapters/init.lua
-- Example adapter descriptors. Data, not mechanism: core only provides
-- register/resolve and knows nothing about debugpy/delve/lldb.
--
-- Usage (copy this directory into your own config, or add this example to rtp):
--   require("dap-ext.adapters").install()
local core = require("dap-core")

local M = {}

--- My adapter descriptors, keyed by DAP adapterID.
M.defs = {
	debugpy = require("dap_ext.adapters.debugpy"),
	delve = require("dap_ext.adapters.delve"),
	lldb = require("dap_ext.adapters.lldb"),
	codelldb = require("dap_ext.adapters.codelldb"),
	netcoredbg = require("dap_ext.adapters.netcoredbg"),
	jdtls = require("dap_ext.adapters.jdtls"),
	js = require("dap_ext.adapters.js"),
}

--- Register all my adapter descriptors (safe to call repeatedly).
function M.install()
	local names = {}
	for name in pairs(M.defs) do
		names[#names + 1] = name
	end
	table.sort(names)
	for _, name in ipairs(names) do
		core.register_adapter(M.defs[name])
	end
	return M
end

return M
