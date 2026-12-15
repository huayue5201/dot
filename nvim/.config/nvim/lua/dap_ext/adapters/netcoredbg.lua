-- dap-ext/adapters/netcoredbg.lua
-- Samsung 的 .NET 调试器（MIT）。参数形态与 VSCode 的 C# 扩展一致。
--
-- netcoredbg 不在 PATH 上时按 mason / 常见位置探测。

local function find_netcoredbg()
	local candidates = { "netcoredbg" }
	if vim and vim.env then
		if vim.env.NETCOREDBG_PATH and vim.env.NETCOREDBG_PATH ~= "" then
			table.insert(candidates, 1, vim.env.NETCOREDBG_PATH)
		end
		if vim.env.HOME then
			table.insert(candidates, vim.env.HOME .. "/.local/share/nvim/mason/bin/netcoredbg")
			table.insert(candidates, "/opt/homebrew/bin/netcoredbg")
			table.insert(candidates, "/usr/local/bin/netcoredbg")
		end
	end
	if not (vim and vim.fn and vim.fn.executable) then
		return "netcoredbg"
	end
	for _, path in ipairs(candidates) do
		if vim.fn.executable(path) == 1 then
			return path
		end
	end
	return "netcoredbg"
end

return {
	type = "netcoredbg",
	transport = function()
		return { kind = "stdio", command = find_netcoredbg(), args = { "--interpreter=vscode" } }
	end,
	default_request = "launch",
	aliases = { "csharp", "dotnet" },
}
