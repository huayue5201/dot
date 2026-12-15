-- dap-ext/adapters/codelldb.lua
-- VSCode 的 CodeLLDB 扩展自带的 adapter（Rust/C/C++）。
--
-- codelldb 是 TCP server：必须带 --port <port>，没有就绪输出，所以用 spawn_tcp
-- 并在很短的超时后直接重试连接。常见安装位置是 PATH 或 mason 的 bin 软链。

local lldb = require("dap_ext.adapters.lldb")

local function find_codelldb()
	local candidates = { "codelldb" }
	local function add(dir)
		if dir and dir ~= "" then
			candidates[#candidates + 1] = dir .. "/codelldb"
		end
	end
	if vim and vim.env then
		if vim.env.CODELLDB_PATH and vim.env.CODELLDB_PATH ~= "" then
			table.insert(candidates, 1, vim.env.CODELLDB_PATH)
		end
		if vim.env.HOME then
			local data = (vim.env.XDG_DATA_HOME and vim.env.XDG_DATA_HOME ~= "") and vim.env.XDG_DATA_HOME
				or (vim.env.HOME .. "/.local/share")
			add(data .. "/nvim/mason/bin")
			add(vim.env.HOME .. "/.local/share/nvim/mason/bin")
		end
	end
	if vim and vim.fn and vim.fn.executable then
		for _, path in ipairs(candidates) do
			if vim.fn.executable(path) == 1 then
				return path
			end
		end
		return nil
	end
	return "codelldb"
end

return {
	type = "codelldb",
	transport = function()
		local exe = find_codelldb()
		if not exe then
			return nil, "codelldb not found (install via mason: codelldb, or set $CODELLDB_PATH)"
		end
		return {
			kind = "spawn_tcp",
			command = exe,
			args = { "--port", "{port}" },
			ready_timeout = 200,
			retries = 200,
		}
	end,
	prepare = function(config)
		config = lldb.resolve_cargo_program(config) or config
		-- 默认用 console 终端：不依赖 runInTerminal，在无 UI/headless 下也能启动。
		-- 需要交互式 stdin 时用户自己设 terminal = "integrated"。
		config.terminal = config.terminal or "console"
		return config
	end,
	default_request = "launch",
	-- codelldb 的 repl 上下文是"命令模式"（表达式要加 ? 前缀）；
	-- 我们的 REPL 想让用户直接写表达式，所以改用 watch 上下文求值
	repl_context = "watch",
	aliases = { "rust", "cpp", "c" },
}
