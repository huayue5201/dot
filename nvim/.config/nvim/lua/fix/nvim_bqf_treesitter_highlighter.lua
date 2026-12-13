-- ============================================================================
-- FIX:(nvim-bqf/treesitter-register-cbs)
-- ============================================================================
-- 这是一个「临时修复」，不是插件功能。上游修好后整份删掉即可（含
-- plugins/lsp/nvim-bqf.lua 里带 FIX 标记的那一行 require）。
--
-- 问题：bqf 预览浮窗复用源 buffer 的 parser 建自己的高亮器，做法是临时覆写
-- parser.register_cbs，把回调路由到自己的 dispatcher 组：
--   lua/bqf/preview/treesitter.lua: highlight()
--     local group = register(parser, routed, recursive, nativeRegister)
--     ...
--   end                              -- ← 没有 return，覆写函数返回 nil
-- 而 Neovim 0.11+ 的 TSHighlighter.new 用它的返回值当注销函数：
--   runtime/lua/vim/treesitter/highlighter.lua:171
--     self._unregister_cbs = tree:register_cbs({...}, true)
-- 于是 `_unregister_cbs` 为 nil；预览浮窗关闭时 ts.stop → highlighter:destroy →
--   highlighter.lua:242: attempt to call field '_unregister_cbs' (a nil value)
-- 触发场景：WinResized/BufWinEnter 等自动命令里 bqf 重绘预览，最常见的是
-- 拖窗口/改尺寸时。
--
-- 修法：包一层 TSHighlighter:destroy，在 `_unregister_cbs` 不是函数时替换成
-- 空操作，让销毁流程继续（其余清理逻辑照常）。代价是 bqf 那些 routed 回调在
-- parser 上留一层转发壳；bqf 的 M.stop 已先 detach 掉自己的 listener，壳会空转，
-- 等 buffer/parser 释放时一起回收。等上游让覆写的 register_cbs 返回注销函数后
-- 本修复即可删除。
--
-- 清理方式（上游修复后）：
--   1. 删除 lua/fix/nvim_bqf_treesitter_highlighter.lua
--   2. 删除 plugins/lsp/nvim-bqf.lua 里带 FIX(nvim-bqf/treesitter-register-cbs)
--      注释的那一行 require
-- ============================================================================
local M = {}

-- 守卫元数据：见 lua/fix/init.lua 顶部说明；:FixStatus 查看状态
M.meta = {
	id = "nvim-bqf/treesitter-register-cbs",
	title = "预览浮窗关闭时 tree-sitter 高亮器 destroy 报 _unregister_cbs 为 nil",
	plugin = "nvim-bqf",
	issue = "https://github.com/kevinhwang91/nvim-bqf/issues",
	baseline_rev = "7e04e5a",
	-- 覆写 register_cbs 但没返回注销函数的写法还在 ⇒ bug 还在
	buggy = {
		{ file = "lua/bqf/preview/treesitter.lua", contains = "parser.register_cbs = function(_, callbacks, recursive)" },
	},
	-- 修好后应当把 register()/nativeRegister 的注销函数返回出去
	fixed = {
		{ file = "lua/bqf/preview/treesitter.lua", contains = "return nativeRegister(parser, pending, recursive)" },
	},
	cleanup = { "同时删掉 lua/fix/nvim_bqf_treesitter_highlighter.lua 和 plugins/lsp/nvim-bqf.lua 里的 require" },
}

M._installed = false

function M.install()
	if M._installed then
		return
	end
	M._installed = true

	local highlighter = require("vim.treesitter.highlighter")
	local destroy = highlighter.destroy
	if type(destroy) ~= "function" then
		return
	end

	function highlighter:destroy()
		if type(self._unregister_cbs) ~= "function" then
			self._unregister_cbs = function() end
		end
		return destroy(self)
	end
end

return M
