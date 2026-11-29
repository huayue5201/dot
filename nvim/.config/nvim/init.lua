-- https://neovim.io/
-- https://devhints.io/vim
-- https://github.com/neovim/neovim/releases/tag/nightly

-- 启用 Lua 加载器加速启动
vim.loader.enable()

-- 设置 Leader 键为空格
vim.g.mapleader = vim.keycode("<space>")
vim.keymap.set({ "n", "v" }, "<space>", "<Nop>", { silent = true })

-- 立即加载基础配置
require("boot.compat") -- 只吞掉上游插件的 `client.supports_method` 弃用提示
require("boot.settings") -- 基础 Neovim 选项
require("boot.dotenv").load() -- 环境变量（须早于 boot.pack，见 ~/.env）

-- 启动前修补：LSP 日志轮转（mason bin 进 PATH 由 mason.setup() 自己 prepend，见 mason/settings.lua:17）
local preflight = require("boot.preflight")
preflight.rotate_lsp_log()
-- rustowl 的 target/owl 产物清理：延迟到启动完成后再跑（du 统计要几百毫秒）
vim.defer_fn(function()
	pcall(preflight.clean_stale_owl, 200)
end, 3000)

require("boot.pack") -- 原生 vim.pack 安装 + 自带 eager 加载器（见 lua/boot/pack.lua 顶部说明）
require("lsp_ext").setup() --lsp
require("feat.fork_upstream").setup() -- 上游状态组件（状态栏 + :ForkUpstream），须早于状态栏以复用磁盘缓存
require("ui.statusline") -- 状态栏（加载即自动构建并设置，无需手动调用 active）
-- 一个 tab 一个工作区（切 tab 隔离 buffer + 每 tab cwd + neo-tree 跟随），配置见 lua/plugins/ui/tab-workspace.lua

-- 导航/窗口、自动命令、按键映射（三者合计仅 ~1.6ms，同步加载以避免启动后 300ms 内按键映射缺失）
require("feat.navigation").setup() -- 导航/窗口：buffer 快捷键、buffer 设置、窗口尺寸守卫
require("feat.spell").setup() -- 拼写检查：文本走原生高亮、代码报注释区 diagnostics，中文靠 cjk，技术词靠 dirtytalk（见 lua/feat/spell/）
require("feat.table_align").setup() -- markdown 表格就地对齐（org-mode 式，:TableAlign）
require("feat.ime").setup() -- 按焦点切系统输入法：nvim 聚焦恒为 ABC，离开恢复（见 lua/feat/ime.lua）
require("boot.autocmds") -- 加载自动命令
require("boot.keymaps") -- 加载按键映射
require("feat.multicursor").setup() -- 多光标（内置 multicursor）：放置/搜索/对齐，见 lua/feat/multicursor.lua
require("local.textdiff").setup() -- 本地小模块：选区文本对比（:Diff / 可视模式 D、gD，见 lua/local/textdiff.lua）
require("fix").setup() -- 临时修复守卫：:FixStatus 看上游修好没（见 lua/fix/init.lua）
-- 主题：必须放最后——各插件的 ColorScheme 钩子在 config 里注册，先激活就会漏掉首次事件
require("feat.theme").setup() -- 恢复上次主题 / :Theme 切换（见 lua/feat/theme/）
