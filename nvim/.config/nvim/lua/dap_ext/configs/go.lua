-- Go 调试：delve（描述符由 dap-core 内建）
local recipes = require("dap-ext.recipes")
local ws = "${workspaceFolder}"

local M = {}

function M.configs()
	return {
		recipes.go({ name = "Go: 调试当前文件", mode = "debug", program = "${file}", cwd = ws }),
		recipes.go({ name = "Go: 调试当前包", mode = "debug", program = "${fileDirname}", cwd = ws }),
		recipes.go({ name = "Go: 调试测试", mode = "test", program = "${fileDirname}", cwd = ws }),
		recipes.go({ name = "Go: 运行当前文件", mode = "exec", program = "${file}" }),
	}
end

return M
