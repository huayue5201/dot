-- C/C++ 调试：lldb-dap
local ws = "${workspaceFolder}"

local M = {}

function M.configs()
	return {
		{
			name = "C/C++: 调试当前可执行文件",
			type = "lldb",
			request = "launch",
			program = "${fileDirname}/${fileBasenameNoExtension}",
			cwd = ws,
		},
	}
end

return M
