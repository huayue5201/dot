-- https://github.com/dirichy/imselect.nvim
--
-- 按模式 + 语法上下文切系统输入法：普通模式恒 ASCII；插入模式在代码里 ASCII，
-- 在注释/字符串/markdown 正文里恢复你原来的输入法（treesitter 解析，没装 parser
-- 就退回只看模式）。Escape 回普通模式会切回 ASCII，不会把中文带进命令。
--
-- 驱动：macOS 用 macism（~/.local/bin/macism，源码编译；brew 的 tap 已失效）。
-- 依赖：vim.pack eager 加载，config 在启动时跑；没有 macism 时驱动初始化静默跳过。
--
-- 注意：如果插入模式的中文是 rimel（rime_ls）出的候选，而系统输入法又被恢复到
-- 拼音，会出现两份候选。这种情况下把 inspector 全局关掉即可（插入恒 ASCII）：
--   inspectors = { global = function() return false end }
return {
	"dirichy/imselect.nvim",
	config = function()
		require("imselect").setup({
			-- 自动探测会先试 fcitx，再用 macism；这里直接钉死 macism
			driver = "macism",
			macism = { ascii = "com.apple.keylayout.ABC" },
			-- 离开 nvim 恢复输入法、回来继续自动切（替代原 feat/ime 的焦点逻辑）
			focus_event = false,
		})
	end,
}
