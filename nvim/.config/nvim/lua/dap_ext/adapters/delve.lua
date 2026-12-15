-- dap-ext/adapters/delve.lua
-- Go 调试适配器。注意 dlv dap 是 TCP server，不走 stdio。

return {
	type = "delve",
	-- dlv dap 自己监听端口：{port} 由 spawn_tcp 挑一个空闲端口填进去
	transport = {
		kind = "spawn_tcp",
		command = "dlv",
		args = { "dap", "--listen=127.0.0.1:{port}" },
		-- 连接成功不等于 adapter 准备好读：等它自己报"在听了"再 flush
		ready_pattern = "DAP server listening",
	},
	-- delve 的 stdin 不是 tty（nvim 里 spawn 出来的进程拿不到终端）：
	-- 不加这个，dlv 在启动被调试程序时直接失败，只打一行 "Type 'dlv help' …"。
	prepare = function(config)
		config.arguments = config.arguments or {}
		if config.arguments.allowNonTerminalInteractive == nil then
			config.arguments.allowNonTerminalInteractive = true
		end
		return config
	end,
	default_request = "launch",
	aliases = { "go", "dlv" },
}
