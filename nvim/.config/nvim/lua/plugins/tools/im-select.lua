-- https://github.com/keaising/im-select.nvim
--
-- nvim 里的中文由 rimel（rime_ls）出候选，所以只要 nvim 有焦点，系统输入法就必须
-- 停在 ABC —— 否则系统拼音会和 rimel 叠成两份候选。反过来，跳出 nvim 去别的终端
-- （pi agent、其它工具）打中文时，系统输入法得能停在拼音。
--
-- 默认的「按编辑模式切」事件组合在这里是错的：
--   * set_previous_events = {"InsertEnter"} 默认值会在进 insert 时把中文切回来，清空。
--   * 只按焦点切：进出 nvim 时 FocusGained/VimEnter → ABC 并记住进来前的输入法，
--     FocusLost/VimLeave → 恢复。
-- 已知瑕疵（选择接受）：它的 restore_default_im() 每次触发都先 saved = 当前输入法
-- 再切 ABC，所以在 nvim 里第二次 FocusGained（Cmd+Tab 回来、Spotlight）会把 saved
-- 覆盖成 ABC，偶尔回到终端时是英文；要彻底准确得自己写 20 行。
--
-- 依赖：~/\.local/bin/macism（brew 的 tap 装不上，源码在 /tmp/macism-src 编译：
--   git clone --depth 1 git@github.com:laishulu/macism.git && make macism）
-- 二进制缺失时插件只会报一行 [im-select]: binary tools missed，不影响启动。

return {
	"keaising/im-select.nvim",
	config = function()
		require("im_select").setup({
			default_im_select = "com.apple.keylayout.ABC",
			set_default_events = { "VimEnter", "FocusGained" },
			set_previous_events = { "FocusLost", "VimLeave" },
		})
	end,
}
