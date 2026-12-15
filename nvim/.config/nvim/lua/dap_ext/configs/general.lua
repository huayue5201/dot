-- User-managed launch configurations for common languages.
-- Adapter descriptors live in lua/dap_ext/adapters.lua (also user-managed).
local M = {}

M.configs = {
	{
		name = "Python: Current File",
		type = "debugpy",
		request = "launch",
		program = "${file}",
		cwd = "${workspaceFolder}",
		console = "internalConsole",
		justMyCode = true,
	},
	{
		name = "Go: Current File",
		type = "delve",
		request = "launch",
		mode = "debug",
		program = "${file}",
	},
	{
		name = "Rust: Current File",
		type = "codelldb",
		request = "launch",
		program = "${workspaceFolder}/target/debug/${workspaceFolderBasename}",
		cwd = "${workspaceFolder}",
		sourceLanguages = { "rust" },
	},
	{
		name = "C: Current File",
		type = "lldb",
		request = "launch",
		program = "${fileDirname}/a.out",
		cwd = "${workspaceFolder}",
	},
	{
		name = "C++: Current File",
		type = "lldb",
		request = "launch",
		program = "${fileDirname}/a.out",
		cwd = "${workspaceFolder}",
	},
	{
		name = "C#: Current File",
		type = "netcoredbg",
		request = "launch",
		program = "${workspaceFolder}/bin/Debug/${workspaceFolderBasename}.dll",
		cwd = "${workspaceFolder}",
	},
	{
		name = "JavaScript: Current File",
		type = "js",
		request = "launch",
		program = "${file}",
		cwd = "${workspaceFolder}",
	},
	{
		name = "TypeScript: Current File",
		type = "js",
		request = "launch",
		program = "${file}",
		cwd = "${workspaceFolder}",
	},
}

M.filetypes = {
	python = "Python: Current File",
	go = "Go: Current File",
	rust = "Rust: Current File",
	c = "C: Current File",
	cpp = "C++: Current File",
	cs = "C#: Current File",
	javascript = "JavaScript: Current File",
	typescript = "TypeScript: Current File",
}

function M.bind(core)
	for ft, name in pairs(M.filetypes) do
		core.apply({ type = "config.set_filetype", filetype = ft, name = name })
	end
end

return M
