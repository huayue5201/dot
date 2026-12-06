-- https://github.com/piersolenski/wtf.nvim
-- 把光标处的 LSP 诊断（错误/警告）连同上下文发给 LLM，弹窗解释“这条报错是什么意思、
-- 怎么改”；另有网页搜索 / 复制消息 / 历史记录。
--
-- 为什么用它而不是 codecompanion：这是“单条诊断 → 解释”的专用通道，不用手动选
-- 上下文、不用维护聊天历史，比开一个 chat 再粘贴报错快。
--
-- 依赖 plenary / nui 配置里已经装过（todo-comments、sqmeow 等），这里声明只是让
-- 加载顺序有保证，不会重复下载。
--
-- provider：走 DeepSeek。DEEPSEEK_API_KEY 由 boot.dotenv 从 ~/.env 载入 vim.env，
-- 插件内部用 os.getenv 能读到（vim.env 的 setter 会同步到进程环境）。
-- 模型与 codecompanion 保持一致（deepseek-flash）；插件默认是 deepseek-reasoner，
-- 解释诊断不需要推理链，慢且贵。
--
-- WtfFix 会直接把 AI 给的修改写进 buffer，和 tiny-code-action / conform 职责重叠，
-- 只保留手动触发的键位（<leader>awf），不做任何自动应用。
--
-- WtfGrepHistory 需要 telescope / snacks / fzf-lua，本配置三样都没装，因此不映射；
-- WtfHistory 走 quickfix，照常可用。

return {
	"piersolenski/wtf.nvim",
	dependencies = {
		"nvim-lua/plenary.nvim",
		"MunifTanjim/nui.nvim",
	},
	opts = {
		provider = "deepseek",
		providers = {
			deepseek = {
				model_id = "deepseek-flash",
			},
		},
		popup_type = "popup",
		-- 只影响解释文本；fix 走 JSON 协议，不受这里影响
		language = "简体中文（Simplified Chinese），技术术语保留英文原文",
		-- 默认是 google；stack_overflow 对报错原文更直接
		search_engine = "stack_overflow",
	},
	keys = {
		{
			"<leader>awd",
			function()
				require("wtf").diagnose()
			end,
			mode = { "n", "x" },
			desc = "诊断: AI 解释当前行/选区",
		},
		{
			"<leader>awf",
			function()
				require("wtf").fix()
			end,
			mode = { "n", "x" },
			desc = "诊断: AI 修复（会改 buffer）",
		},
		{
			"<leader>aws",
			function()
				require("wtf").search()
			end,
			desc = "诊断: 用报错原文搜索",
		},
		{
			"<leader>awy",
			function()
				require("wtf").yank()
			end,
			mode = { "n", "x" },
			desc = "诊断: 复制诊断消息",
		},
		{
			"<leader>awh",
			function()
				require("wtf").history()
			end,
			desc = "诊断: 历史记录 (quickfix)",
		},
	},
	config = function(_, opts)
		require("wtf").setup(opts)
	end,
}
