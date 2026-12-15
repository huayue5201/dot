-- dap-ext/adapters/debugpy.lua
-- Python 调试适配器。官方支持 stdio，参数最少，是这套 adapter 描述符的参考实现。

return {
	type = "debugpy",
	command = "python3",
	args = { "-m", "debugpy.adapter" },
	default_request = "launch",
	aliases = { "python" },
}
