-- Rust 调试：lldb-dap（描述符由 dap-core 内建）
local recipes = require("dap-ext.recipes")
local ws = "${workspaceFolder}"
local program = "${workspaceFolder}/target/debug/${workspaceFolderBasename}"

local M = {}

function M.configs()
	return {
		recipes.rust({ name = "Rust: cargo 调试", program = program, cwd = ws }),
		recipes.rust({ name = "Rust: 调试当前二进制", program = program, cwd = ws }),
	}
end

return M
