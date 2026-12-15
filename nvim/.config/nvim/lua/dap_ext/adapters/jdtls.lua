-- dap-ext/adapters/jdtls.lua
-- Java：java-debug（microsoft/java-debug）的适配器 jar。
--
-- 常见安装位置是 mason 的 java-debug-adapter 包；探不到 jar 时退回占位参数
-- (jdtls-dap.jar)，并在 transport 里报一条可读错误让用户自己配。
-- settle: java 调试还需要 jdtls 提供 LaunchRequest 包装，这里只提供 DAP 适配器本体。

local function find_jar()
	local candidates = {}
	if vim and vim.env and vim.env.HOME then
		local data = (vim.env.XDG_DATA_HOME and vim.env.XDG_DATA_HOME ~= "") and vim.env.XDG_DATA_HOME
			or (vim.env.HOME .. "/.local/share")
		table.insert(
			candidates,
			data
				.. "/nvim/mason/packages/java-debug-adapter/extension/server/com.microsoft.java.debug.plugin-0.53.2.jar"
		)
	end
	-- mason 的 jar 名带版本号：扫一下目录，拿第一个 com.microsoft.java.debug.plugin-*.jar
	if vim and vim.env and vim.env.HOME then
		local dir = vim.env.HOME .. "/.local/share/nvim/mason/packages/java-debug-adapter/extension/server"
		if vim.fn and vim.fn.glob then
			for _, path in ipairs(vim.fn.glob(dir .. "/com.microsoft.java.debug.plugin-*.jar", false, true)) do
				table.insert(candidates, path)
			end
		end
	end
	if vim and vim.fn and vim.fn.filereadable then
		for _, path in ipairs(candidates) do
			if vim.fn.filereadable(path) == 1 then
				return path
			end
		end
	end
	return nil
end

return {
	type = "jdtls",
	transport = function()
		local jar = find_jar()
		if not jar then
			return nil, "java-debug adapter jar not found (install java-debug or set a custom transport)"
		end
		return { kind = "stdio", command = "java", args = { "-jar", jar } }
	end,
	default_request = "attach",
	aliases = { "java" },
}
