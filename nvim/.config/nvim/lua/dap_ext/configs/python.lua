-- Python 调试：debugpy（描述符由 dap-core 内建）
local recipes = require("dap-ext.recipes")

local M = {}

function M.configs()
	return {
		recipes.python({ name = "Python: 当前文件", program = "${file}", console = "integratedTerminal" }),
		recipes.pytest({ name = "Python: pytest" }),
	}
end

return M
