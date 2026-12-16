-- https://github.com/esensar/nvim-dev-container
-- VSCode "Remote - Containers" 的 nvim 版：读取 .devcontainer.json，用 docker/podman
-- 启动容器，并把 nvim 以 client/server 模式嵌入容器内运行（不支持时退回 :terminal buffer）。
--
-- 本文件是完整示范配置：opts 列出插件 setup() 的全部可用配置项（含默认值），
-- 当前取值保持本机行为。
-- 要求：nvim >= 0.12（本机 0.13.0-dev ✓）、nvim-treesitter 的 json parser（✓）。
-- 本机容器运行时就绪状态：只有 docker（无 podman / devcontainer-cli）。
return {
	"esensar/nvim-dev-container",
	dependencies = { "nvim-treesitter/nvim-treesitter" },
	-- 命令由 setup() 生成；本插件 eager 加载，这里的 keys 只是把常用命令挂到键上。
	keys = {
		-- 启动当前项目对应的 devcontainer
		{ "<leader>Ds", "<cmd>DevcontainerStart<cr>", desc = "Docker/DevContainer: 启动容器" },
		-- 附加到已启动容器（以 nvim client/server 方式连接）
		{
			"<leader>Da",
			"<cmd>DevcontainerAttach<cr>",
			desc = "Docker/DevContainer: 附加到容器 (nvim client/server)",
		},
		-- 在容器内执行单条命令
		{ "<leader>De", "<cmd>DevcontainerExec<cr>", desc = "Docker/DevContainer: 容器内执行命令" },
		-- 停止当前项目容器
		{ "<leader>Dx", "<cmd>DevcontainerStop<cr>", desc = "Docker/DevContainer: 停止容器" },
		-- 停止本会话中由插件启动的全部容器
		{ "<leader>DX", "<cmd>DevcontainerStopAll<cr>", desc = "Docker/DevContainer: 停止全部" },
		-- 移除本会话启动的全部容器和构建的镜像
		{ "<leader>DR", "<cmd>DevcontainerRemoveAll<cr>", desc = "Docker/DevContainer: 移除全部容器/镜像" },
		-- 查看插件日志
		{ "<leader>Dl", "<cmd>DevcontainerLogs<cr>", desc = "Docker/DevContainer: 查看日志" },
		-- 编辑最近的 devcontainer.json，不存在时按模板新建
		{
			"<leader>Dc",
			"<cmd>DevcontainerEditNearestConfig<cr>",
			desc = "Docker/DevContainer: 编辑/新建 devcontainer.json",
		},
	},
	opts = {
		-- ── 容器内 nvim 运行环境 ─────────────────────────────────────────────
		-- 是否以 root 身份在容器内安装 nvim（通常不需要；容器权限受限时可打开）
		nvim_install_as_root = false,
		-- 在容器内安装 nvim 时使用的命令列表提供者：
		-- function(path_binaries, version_string) -> string[]|table[]
		-- 默认使用插件内置安装逻辑；返回的每一项可以是字符串命令，也可以是参数列表。
		-- nvim_installation_commands_provider = function(path_binaries, version_string)
		-- 	return {}
		-- end,

		-- ── 挂载与缓存 ──────────────────────────────────────────────────────
		-- 复用已构建过的带 nvim 镜像，加速后续 attach（false 关闭缓存）
		cache_images = true,
		-- 挂载本地 nvim 配置/数据/状态目录到容器内对应目录（默认全部关闭）
		attach_mounts = {
			-- 本地配置目录 → 容器内 /root/.config/nvim
			neovim_config = {
				-- 是否启用该挂载
				enabled = false,
				-- 挂载选项（默认只读）
				options = { "readonly" },
			},
			-- 本地数据目录 → 容器内 /root/.local/share/nvim
			neovim_data = {
				enabled = false,
				options = {},
			},
			-- 本地状态目录 → 容器内 /root/.local/state/nvim（nvim 0.8+）
			neovim_state = {
				enabled = false,
				options = {},
			},
		},
		-- 每次启动/附加都额外附加的挂载项（直接作为 docker --mount 参数传入）
		-- 例如：{ "type=bind,source=/host/path,target=/container/path" }
		always_mount = {},

		-- ── 配置文件查找与工作区 ────────────────────────────────────────────
		-- 开始递归查找 .devcontainer.json 的起始目录提供者：function() -> string
		-- 默认 vim.loop.cwd()
		-- config_search_start = function()
		-- 	return (vim.uv or vim.loop).cwd()
		-- end,
		-- 是否禁用递归查找；true 时只检查起始目录下的 .devcontainer.json 与 .devcontainer/devcontainer.json
		disable_recursive_config_search = false,
		-- 用于替换 devcontainer.json 中 ${localWorkspaceFolder} 的工作区目录提供者：
		-- function() -> string（默认取 LSP 首工作区，否则 vim.loop.cwd()）
		-- workspace_folder_provider = function()
		-- 	return vim.fn.getcwd()
		-- end,

		-- ── 终端与命令 ──────────────────────────────────────────────────────
		-- 执行容器内命令时的终端处理函数：function(command)
		-- 默认在新 tab 中用 :terminal 打开，并隐藏该 tab 的 statusline
		-- terminal_handler = function(command)
		-- 	vim.cmd("tabnew | terminal " .. vim.fn.fnameescape(command))
		-- end,
		-- 是否生成默认命令（DevcontainerStart/Attach/Exec/Stop/...）；false 可禁用全部默认命令
		generate_commands = true,
		-- 新建 devcontainer.json 时使用的模板提供者：
		-- function() -> string[]（默认插件内置模板）
		-- devcontainer_json_template = function()
		-- 	return { "// 自定义模板", "{}" }
		-- end,
		-- 是否在匹配到 devcontainer.json 时自动执行动作
		autocommands = {
			-- 打开项目时自动启动容器
			init = false,
			-- 退出 nvim 时自动停止容器并删除构建镜像
			clean = false,
			-- devcontainer.json 修改保存后自动重启容器
			update = false,
		},

		-- ── 容器运行时 ──────────────────────────────────────────────────────
		-- 主容器运行时："docker" | "podman" | "devcontainer-cli"。
		-- nil = 自动探测（默认先试 podman）；本机只有 docker，故显式指定。
		container_runtime = "docker",
		-- 主运行时无法执行某动作时的备用运行时（例如配合 devcontainer-cli）
		backup_runtime = nil,
		-- compose 命令："docker-compose" | "podman-compose" | "devcontainer-cli"。
		-- nil = 自动探测（默认先试 podman-compose）
		compose_command = nil,
		-- 主 compose 命令不可用时的备用命令
		backup_compose_command = nil,

		-- ── 日志 ────────────────────────────────────────────────────────────
		-- 日志级别："trace" | "debug" | "info" | "warn" | "error"
		log_level = "info",
	},
}
