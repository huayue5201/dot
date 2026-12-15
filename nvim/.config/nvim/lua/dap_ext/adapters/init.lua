-- 我自己的 adapter 描述符（纯数据表，key 是 adapter 名）。
-- 直接合并进 dap.adapters 使用，不再需要 install() 方法。
return {
	debugpy = require("dap_ext.adapters.debugpy"),
	delve = require("dap_ext.adapters.delve"),
	lldb = require("dap_ext.adapters.lldb"),
	codelldb = require("dap_ext.adapters.codelldb"),
	netcoredbg = require("dap_ext.adapters.netcoredbg"),
	jdtls = require("dap_ext.adapters.jdtls"),
	js = require("dap_ext.adapters.js"),
}
