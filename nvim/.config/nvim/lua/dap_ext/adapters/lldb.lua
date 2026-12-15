-- dap-ext/adapters/lldb.lua
-- LLDB 官方的 lldb-dap（Rust/C/C++/Swift 都能用）。
--
-- lldb-dap 经常不在 PATH 上：macOS 的 Xcode CLT 自带一份，homebrew llvm 另一份，
-- 发行版又一份。所以 transport 用函数形式按顺序探测，都不在就退回 "lldb-dap"
-- 让用户自己配（错误消息里会带命令名）。

local function find_lldb_dap()
	local candidates = {
		"lldb-dap",
		"/Library/Developer/CommandLineTools/usr/bin/lldb-dap",
		"/opt/homebrew/opt/llvm/bin/lldb-dap",
		"/usr/local/opt/llvm/bin/lldb-dap",
		"/usr/lib/llvm/bin/lldb-dap",
	}
	if not (vim and vim.fn and vim.fn.executable) then
		return "lldb-dap"
	end
	for _, path in ipairs(candidates) do
		if vim.fn.executable(path) == 1 then
			return path
		end
	end
	return "lldb-dap"
end

local function is_file(path)
	if type(path) ~= "string" or path == "" then
		return false
	end
	if vim and vim.uv and vim.uv.fs_stat then
		local st = vim.uv.fs_stat(path)
		return st ~= nil and st.type == "file"
	end
	local f = io.open(path, "r")
	if f then
		f:close()
		return true
	end
	return false
end

--- Cargo 项目里"目录名"常常和 crate 名不一致（package.name），`target/debug/<目录名>`
--- 这种猜法经常落空。program 不存在时读 Cargo.toml 的 package.name 再试一次。
local function read_file(path)
	local f = io.open(path, "r")
	if not f then
		return nil
	end
	local text = f:read("*a") or ""
	f:close()
	return text
end

--- 从 Cargo.toml 文本里取可执行目标名：优先 [[bin]] 的 name，再看 [package] 的 name / default-run。
local function cargo_targets(text)
	local out = {}
	local seen = {}
	local function add(name)
		if name and name ~= "" and not seen[name] then
			seen[name] = true
			out[#out + 1] = name
		end
	end
	local default_run = text:match('default%-run%s*=%s*"([^"]+)"')
	add(default_run)
	local pkg = text:match('%[package%][^%[]-name%s*=%s*"([^"]+)"')
	if pkg then
		add(pkg)
	end
	for bin in text:gmatch('%[%[bin%]%][^%[]-name%s*=%s*"([^"]+)"') do
		add(bin)
	end
	return out
end

--- 给定 Cargo.toml 所在目录，找该 workspace 的 target/debug 下存在的候选可执行文件。
local function find_built_binary(cargo_dir, targets)
	-- 先看同级 target/debug（普通项目/workspace 根）
	for _, name in ipairs(targets) do
		local candidate = cargo_dir .. "/target/debug/" .. name
		if is_file(candidate) then
			return candidate
		end
	end
	return nil
end

local function dirname(path)
	return path and path:match("^(.*)/[^/]+$")
end

local function is_executable_file(path)
	local st
	if vim and vim.uv and vim.uv.fs_stat then
		st = vim.uv.fs_stat(path)
	elseif vim and vim.loop and vim.loop.fs_stat then
		st = vim.loop.fs_stat(path)
	end
	if not st or st.type ~= "file" or type(st.mode) ~= "number" then
		return false
	end
	-- 0o111：任意一个执行位
	return st.mode % 8 == 1 or st.mode % 2 == 1 or math.floor(st.mode / 8) % 2 == 1 or math.floor(st.mode / 64) % 2 == 1
end

--- workspace 根目录下的成员 crate 里找可执行目标（lib crate 里按调试时也能落到真正的 bin 上）。
local function find_workspace_binary(root, root_text)
	if type(root_text) ~= "string" then
		return nil
	end
	local direct = find_built_binary(root, cargo_targets(root_text))
	if direct then
		return direct
	end
	local list = root_text:match("members%s*=%s*%[(.-)%]")
	if list then
		for pattern in list:gmatch('"([^"]+)"') do
			local dirs = {}
			if pattern:find("%*") and vim and vim.fn and vim.fn.glob then
				dirs = vim.fn.glob(root .. "/" .. pattern, false, true)
			else
				dirs = { root .. "/" .. pattern }
			end
			for _, dir in ipairs(dirs) do
				local text = read_file(dir .. "/Cargo.toml")
				if text then
					local targets = cargo_targets(text)
					-- 没有显式 [[bin]] / default-run 的 crate：src/main.rs 存在时 package 名就是 bin 名
					if is_file(dir .. "/src/main.rs") then
						local pkg = text:match('%[package%][^%[]-name%s*=%s*"([^"]+)"')
						if pkg then
							local seen = false
							for _, t in ipairs(targets) do
								if t == pkg then
									seen = true
									break
								end
							end
							if not seen then
								table.insert(targets, pkg)
							end
						end
					end
					local found = find_built_binary(root, targets)
					if found then
						return found
					end
				end
			end
		end
	end
	-- 最后兜底：target/debug 下最新的可执行文件（workspace 成员没写 members 或路径推算失败时）
	local debug_dir = root .. "/target/debug"
	local uv = vim and (vim.uv or vim.loop)
	if uv and uv.fs_scandir then
		local handle = uv.fs_scandir(debug_dir)
		if handle then
			local best, best_mtime = nil, -1
			while true do
				local name, typ = uv.fs_scandir_next(handle)
				if not name then
					break
				end
				local path = debug_dir .. "/" .. name
				if is_executable_file(path) then
					local st = uv.fs_stat(path)
					local mtime = st and st.mtime and (st.mtime.sec or 0) or 0
					if mtime > best_mtime then
						best, best_mtime = path, mtime
					end
				end
			end
			if best then
				return best
			end
		end
	end
	return nil
end

local function resolve_cargo_program(config)
	local program = config.program
	if type(program) == "string" and is_file(program) then
		return nil
	end
	local root = config.cwd
	if type(root) ~= "string" then
		root = type(program) == "string" and program:match("^(.*)/target/") or nil
	end
	if type(root) ~= "string" or root == "" then
		return nil
	end
	-- 1) 从当前文件往上找最近的、带 [package] 的 Cargo.toml（workspace 里的成员 crate）
	local file = config.file or config.program or nil
	pcall(function()
		local env = require("dap-core.env").get()
		if env and env.current_file then
			file = env.current_file()
		end
	end)
	if type(file) == "string" and file ~= "" then
		local dir = dirname(file)
		while dir and dir ~= "" do
			local text = read_file(dir .. "/Cargo.toml")
			if text and text:match("%[package%]") then
				local found = find_built_binary(root, cargo_targets(text))
				if found then
					config.program = found
					return config
				end
			end
			local parent = dirname(dir)
			if parent == dir or parent == "" then
				break
			end
			dir = parent
		end
	end
	-- 2) 回退：项目根 Cargo.toml（单包项目，或 workspace 根：遍历 members 找 bin）
	local root_text = read_file(root .. "/Cargo.toml")
	if root_text then
		local found = find_workspace_binary(root, root_text)
		if found then
			config.program = found
			return config
		end
	end
	return nil
end

return {
	type = "lldb",
	-- 给 codelldb 等同类 adapter 复用：program 落空时按 Cargo.toml 解析可执行名
	resolve_cargo_program = resolve_cargo_program,
	transport = function()
		return { kind = "stdio", command = find_lldb_dap(), args = {} }
	end,
	prepare = function(config)
		return resolve_cargo_program(config) or config
	end,
	default_request = "launch",
	aliases = { "lldb-dap" },
}
