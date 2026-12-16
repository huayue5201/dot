-- dap-cortex：嵌入式 Cortex-M 调试（DAP ↔ GDB/MI2 适配器 + SVD 外设视图 + SWO，本地插件）
--
-- 本文件是完整示范配置：列出 dap-cortex.setup() 的全部配置项并保留本机当前取值。
-- 依赖 dap-core 与 dap-ui；命令 :DapCortex launch/attach/stop/peripherals/swo/info。
return {
	dir = "~/neovim-plugins/dap-cortex.nvim",
	name = "dap-cortex",
	lazy = false,
	dependencies = { "dap-core", "dap-ui" },
	config = function()
		require("dap-cortex").setup({
			-- ── 适配器进程 ──────────────────────────────────────────────────────
			-- 运行 GDB/MI2 适配器脚本的 Python 解释器（需能 import 标准库 + 插件 adapter）
			python = "python3",
			-- 适配器脚本路径；nil = 使用插件内置 adapter/gdbdap.py
			adapter_script = nil,
			-- ── 自动注册配置 ────────────────────────────────────────────────────
			-- 是否为下面 filetypes 自动注册一条 type = "cortex" 的默认 launch 配置
			register_configs = true,
			-- 自动注册默认配置所绑定的 filetype 列表
			filetypes = { "c", "cpp", "cmake" },
			-- 自动注册的默认配置字段（这里留空 = 全部用插件默认值）。
			-- 可用字段（与 .nvim/cortex.lua 项目配置字段一致）：
			configuration = {
				-- 配置显示名（默认 "Cortex: launch"）
				-- name = "Cortex: launch",
				-- 工作目录（默认当前 cwd）
				-- cwd = vim.fn.getcwd(),
				-- ELF 路径；nil = 启动时自动探测，找不到则交互输入
				-- program = "build/fw.elf",
				-- GDB 可执行文件；默认 "arm-none-eabi-gdb"（找不到时插件自动探测 gdb-multiarch/gdb）
				-- gdb_path = "arm-none-eabi-gdb",
				-- 芯片型号（用于自动匹配 SVD 文件，如 "STM32F407VG"）
				-- chip = nil,
				-- SVD 文件路径；nil = 按项目自动探测
				-- svd = "STM32F407.svd",
				-- GDB server 配置：
				--   server 可为 "openocd" | "jlink" | "stlink" | "pyocd" | "bmp" | "custom" | "none"
				--   或表 { command, args, host, port, auto }
				-- server = {
				-- 	server = "openocd",
				-- 	interface = "stlink",          -- OpenOCD interface 配置（不含 interface/ 与 .cfg）
				-- 	target = "stm32f4x",           -- OpenOCD target / pyOCD -t 目标名
				-- 	device = nil,                  -- J-Link 设备名
				-- 	port = 3333,                   -- GDB server 端口（默认 openocd 3333 / jlink 2331 / bmp 2000）
				-- 	host = "127.0.0.1",
				-- 	speed = nil,                   -- J-Link 速度
				-- 	openocd_args = {},             -- 追加给 OpenOCD 的参数
				-- 	jlink_path = nil,              -- 覆写 JLinkGDBServerCLExe 路径
				-- 	stlink_path = nil,             -- 覆写 ST-LINK_gdbserver 路径
				-- 	server_command = nil,          -- 自定义 server 可执行文件
				-- 	server_args = nil,             -- 自定义 server 参数
				-- 	server_timeout = 10,           -- 等待 server 监听端口超时（秒）
				-- },
				-- 连接后是否执行 monitor reset halt（默认 true）
				-- reset = true,
				-- 连接后是否 load 烧录（默认 true；false = 只调试不烧录）
				-- flash = true,
				-- 启动后停在入口（默认 false）
				-- stopOnEntry = false,
				-- 启动后停在 main（默认 true）
				-- runToMain = true,
				-- 额外 GDB 命令（字符串或数组）：
				-- initCommands = {},
				-- preLaunchCommands = {},
				-- preRunCommands = {},
				-- postLaunchCommands = {},
				-- resetCommand = nil,
				-- SWO 配置：{ file, port, cpu_freq, swo_freq }（见下方 setup 级 swo）
				-- swo = { file = "/tmp/swo.log", port = 0, cpu_freq = 168000000, swo_freq = 2000000 },
				-- 设备名（透传给 adapter）
				-- device = nil,
			},

			-- ── SVD / 外设 ──────────────────────────────────────────────────────
			-- SVD 文件全局搜索目录（nil = 仅项目内查找；也支持环境变量 $DAP_CORTEX_SVD_DIR）
			svd_dir = nil,
			-- 直接指定 SVD 文件路径（插件启动时加载，供 Peripherals 视图使用）
			-- svd = nil,

			-- ── SWO / ITM 输出 ──────────────────────────────────────────────────
			-- 默认 SWO 配置（nil = 不自动启动 SWO）：
			-- swo = {
			-- 	-- OpenOCD 写入的 SWO trace 文件
			-- 	file = "/tmp/swo.log",
			-- 	-- ITM/SWO 端口
			-- 	port = 0,
			-- 	-- CPU 主频（Hz）
			-- 	cpu_freq = 168000000,
			-- 	-- SWO 波特率（Hz）
			-- 	swo_freq = 2000000,
			-- },
			swo = nil,
		})

		-- C/C++ 里 <leader>dC 启动 Cortex 调试（项目配置放 .nvim/cortex.lua）
		require("dap-ui.keymaps").apply({
			defaults = false,
			mappings = {
				["<leader>dC"] = {
					fn = function()
						require("dap-cortex").launch()
					end,
					filetypes = { "c", "cpp" },
					desc = "[D]ap [C]ortex: 启动嵌入式调试",
				},
			},
		})
	end,
}
