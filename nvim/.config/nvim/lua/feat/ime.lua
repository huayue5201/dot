-- 按焦点切系统输入法：nvim 有焦点时恒为 ABC，离开时恢复你进来前的输入法。
--
-- 为什么需要：nvim 里的中文由 rimel（rime_ls）出候选，系统拼音若同时开着会和它叠成
-- 两份候选；而跳出 nvim 去别的终端（pi agent、其它工具）打中文时，系统输入法得能停
-- 在拼音。macOS 的「自动切换到文稿的输入法」是按 app 记忆，nvim 和 shell/agent 都在
-- Terminal.app 里，分不开，只能由 nvim 自己在焦点变化时切。
--
-- 规则（这也是不用 im-select.nvim 的原因——它每次触发都先 saved = 当前再切 ABC，
-- 在 nvim 里第二次 FocusGained 会把 saved 覆盖成 ABC，跳出去就停在英文）：
--   * VimEnter / FocusGained：当前不是 ABC 才记住它并切 ABC（已是 ABC 不动 saved）
--   * FocusLost / VimLeave：把记住的那个切回去
-- 故意不挂 InsertLeave/InsertEnter：那会在 insert 里把系统拼音切回来，正好和 rimel 打架。
--
-- 依赖 macism（~/.local/bin/macism；brew 的 tap 已失效，源码编译：
--   git clone --depth 1 git@github.com:laishulu/macism.git && make macism）
-- 没有该二进制时整个模块静默跳过。

local M = {}

local ABC = "com.apple.keylayout.ABC"
local saved = nil

local function current()
	local res = vim.system({ "macism" }):wait(1000)
	if res.code ~= 0 then
		return nil
	end
	return vim.trim(res.stdout or "")
end

local function set(im)
	vim.system({ "macism", im }, { detach = true })
end

function M.setup()
	if vim.fn.executable("macism") == 0 then
		return
	end

	local group = vim.api.nvim_create_augroup("ImeFocus", { clear = true })

	vim.api.nvim_create_autocmd({ "VimEnter", "FocusGained" }, {
		group = group,
		callback = function()
			local cur = current()
			if cur and cur ~= "" and cur ~= ABC then
				saved = cur
				set(ABC)
			end
		end,
	})

	vim.api.nvim_create_autocmd({ "FocusLost", "VimLeave" }, {
		group = group,
		callback = function()
			if saved and saved ~= ABC then
				set(saved)
			end
		end,
	})
end

return M
