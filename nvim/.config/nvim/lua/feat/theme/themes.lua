-- 主题注册表：一条 = 一个可以 :Theme 切换的配色。
--   id       唯一标识，记住的是它（不是 colorscheme 名，所以同一插件的多种风格互不冲突）
--   label    列表里显示的名字
--   family   插件家族（仅用于展示 / 分组）
--   cs       :colorscheme 的名字
--   bg       "dark" | "light"，激活前先设 vim.o.background
--   setup    可选，颜色加载之前跑（插件 setup，比如 kissaten 的 style）
--
-- 加主题两步：lua/plugins/ui/colorscheme.lua 装插件 → 这里加条目。

local function kissaten(style)
	return function()
		require("kissaten").setup({ style = style })
	end
end

local function kanagawa(opts)
	return function()
		-- kanagawa-paper 每次启动都会调 nvim_get_runtime_file("**/kanagawa-paper/highlights/plugins")
		-- 扫整个 runtimepath（本机 166 项）找自己的 plugin 高亮目录，实测 ~530ms。
		-- 这里换成只扫插件自己那一个目录（结果一样，~0.1ms）。
		local hl = require("kanagawa-paper.highlights")
		if hl.get_all_plugins ~= nil then
			local src = debug.getinfo(hl.setup, "S").source:gsub("^@", "")
			local plugins = {}
			for name, kind in vim.fs.dir(vim.fs.joinpath(vim.fs.dirname(src), "plugins")) do
				local base = kind == "file" and name:match("(.+)%.lua$")
				if base then
					plugins[#plugins + 1] = base
				end
			end
			table.sort(plugins)
			hl.get_all_plugins = function()
				hl.plugins = hl.plugins or plugins
				return hl.plugins
			end
		end
		require("kanagawa-paper").setup(opts)
	end
end

local function vsc(mode)
	return function()
		require("visual_studio_code").setup({ mode = mode })
	end
end

local function nightowl(opts)
	return function()
		require("night-owl").setup(opts)
	end
end

local function bladerunner(opts)
	return function()
		require("blade-runner").setup(opts)
	end
end

return {
	-- kissaten：一个插件四种明暗风格
	{
		id = "kissaten-morning",
		label = "Kissaten Morning",
		family = "kissaten",
		cs = "kissaten",
		bg = "light",
		setup = kissaten("morning"),
		note = "浅色，白天用",
	},
	{
		id = "kissaten-afternoon",
		label = "Kissaten Afternoon",
		family = "kissaten",
		cs = "kissaten",
		bg = "light",
		setup = kissaten("afternoon"),
		note = "浅色偏暖",
	},
	{
		id = "kissaten-evening",
		label = "Kissaten Evening",
		family = "kissaten",
		cs = "kissaten",
		bg = "dark",
		setup = kissaten("evening"),
		note = "默认；中等暗度",
	},
	{
		id = "kissaten-midnight",
		label = "Kissaten Midnight",
		family = "kissaten",
		cs = "kissaten",
		bg = "dark",
		setup = kissaten("midnight"),
		note = "最暗",
	},

	-- kanagawa-paper：墨 / 更暗 / 浅
	{
		id = "kanagawa-paper",
		label = "Kanagawa Paper",
		family = "kanagawa-paper",
		cs = "kanagawa-paper",
		bg = "dark",
		setup = kanagawa({}),
	},
	{
		id = "kanagawa-ink",
		label = "Kanagawa Ink",
		family = "kanagawa-paper",
		cs = "kanagawa-paper-ink",
		bg = "dark",
		setup = kanagawa({}),
		note = "比 Paper 更暗",
	},
	{
		id = "kanagawa-canvas",
		label = "Kanagawa Canvas",
		family = "kanagawa-paper",
		cs = "kanagawa-paper-canvas",
		bg = "light",
		setup = kanagawa({}),
		note = "浅色",
	},

	-- visual_studio_code：VSCode 风，明/暗两种
	{
		id = "vsc-dark",
		label = "VSCode Dark",
		family = "visual_studio_code",
		cs = "visual_studio_code",
		bg = "dark",
		setup = vsc("dark"),
	},
	{
		id = "vsc-light",
		label = "VSCode Light",
		family = "visual_studio_code",
		cs = "visual_studio_code",
		bg = "light",
		setup = vsc("light"),
		note = "浅色",
	},

	-- night-owl（本地 fork）
	{
		id = "night-owl",
		label = "Night Owl",
		family = "night-owl",
		cs = "night-owl",
		bg = "dark",
		setup = nightowl({
			bold = true,
			italics = true,
			underline = true,
			undercurl = true,
			transparent_background = false,
			dim_inactive = true,
		}),
	},

	-- blade-runner：霓虹 noir 单暗色主题（Ghostty 有配套 bloom shader）
	{
		id = "blade-runner",
		label = "Blade Runner",
		family = "blade-runner",
		cs = "blade-runner",
		bg = "dark",
		setup = bladerunner({
			rainbow_brackets = true,
			sql_strings = true,
			transparent = false,
			terminal_colors = true,
		}),
		note = "霓虹 noir；配合 Ghostty shader 有 bloom",
	},
}
