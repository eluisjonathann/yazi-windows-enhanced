--- @since 25.12.29

local M = {}

local DEFAULT_EZA_COLORS = "di=1;32:ex=1;32:ln=1;36:ic=1:xx=1;37:*.pdf=1;31:*.doc=1;36:*.docx=1;36:*.odt=1;36:*.xls=1;32:*.xlsx=1;32:*.csv=1;32:*.tsv=1;32:*.ppt=1;31:*.pptx=1;31:*.md=1;37:*.txt=0:*.json=1;33:*.toml=1;36:*.yaml=1;36:*.yml=1;36:*.py=1;32:*.lua=1;36:*.rs=1;33:*.go=1;36:*.ps1=1;32:*.cmd=1;32:*.bat=1;32:*.ahk=1;32:*.sh=1;32:*.zip=1;33:*.rar=1;33:*.7z=1;33:*.png=1;33:*.jpg=1;33:*.jpeg=1;33:*.webp=1;33:*.gif=1;33:*.mp4=1;35:*.mkv=1;35:*.mp3=1;35:*.flac=1;35:*.opus=1;35:*.lnk=1;36"

local EMPTY_FOLDER_HEADER = {
	[[█▀▀ ▄▀█ █▀█ █▀█ █▀▀ ▀█▀ ▄▀█]],
	[[█▄▄ █▀█ █▀▄ █▀▀ ██▄  █  █▀█]],
}

local EMPTY_BANNER_BIG = {
	[[██╗   ██╗ █████╗  ██████╗██╗ █████╗ ]],
	[[██║   ██║██╔══██╗██╔════╝██║██╔══██╗]],
	[[██║   ██║███████║██║     ██║███████║]],
	[[╚██╗ ██╔╝██╔══██║██║     ██║██╔══██║]],
	[[ ╚████╔╝ ██║  ██║╚██████╗██║██║  ██║]],
	[[  ╚═══╝  ╚═╝  ╚═╝ ╚═════╝╚═╝╚═╝  ╚═╝]],
}

local EMPTY_BANNER_SMALL = {
	[[█░█ ▄▀█ █▀▀ █ ▄▀█]],
	[[▀▄▀ █▀█ █▄▄ █ █▀█]],
}

local function render_empty_folder(job)
	local area = job.area
	local use_big = (area.w >= 38)
	local banner = use_big and EMPTY_BANNER_BIG or EMPTY_BANNER_SMALL

	local lines = {}
	local total_h = #EMPTY_FOLDER_HEADER + #banner + 4
	local top_pad = math.max(1, math.floor((area.h - total_h) / 2))

	for _ = 1, top_pad do
		table.insert(lines, ui.Line(""))
	end

	for _, text in ipairs(EMPTY_FOLDER_HEADER) do
		table.insert(lines, ui.Line({
			ui.Span(text):style(ui.Style():fg("green"):bold())
		}))
	end

	table.insert(lines, ui.Line(""))

	for _, text in ipairs(banner) do
		table.insert(lines, ui.Line({
			ui.Span(text):style(ui.Style():fg("green"):bold())
		}))
	end

	table.insert(lines, ui.Line(""))
	table.insert(lines, ui.Line({
		ui.Span("  0 SUBCARPETAS  ·  0 ARCHIVOS"):style(ui.Style():fg("yellow"):bold())
	}))

	ya.preview_widget(job, {
		ui.Text(lines):area(area):align(ui.Align.CENTER),
	})
end

local function get_clip_exe()
	if _G.YAZI_CLIP_EXE_PATH then
		return _G.YAZI_CLIP_EXE_PATH
	end
	local appdata = os.getenv("APPDATA")
	if appdata then
		local p = appdata .. "\\yazi\\config\\yazi-clip\\yazi-clip.exe"
		local f = io.open(p, "r")
		if f then
			f:close()
			_G.YAZI_CLIP_EXE_PATH = p
			return p
		end
	end
	local fallback = (os.getenv("YAZI_CONFIG_HOME") or ((os.getenv("APPDATA") or "") .. "\\yazi\\config")) .. "\\yazi-clip\\yazi-clip.exe"
	_G.YAZI_CLIP_EXE_PATH = fallback
	return fallback
end

local get_cached_lnk = ya.sync(function(_, lnk_path)
	_G.YAZI_LNK_CACHE = _G.YAZI_LNK_CACHE or {}
	local entry = _G.YAZI_LNK_CACHE[lnk_path]
	if entry and (os.time() - (entry.ts or 0)) < 120 then
		return entry.target
	end
	return nil
end)

local set_cached_lnk = ya.sync(function(_, lnk_path, target)
	_G.YAZI_LNK_CACHE = _G.YAZI_LNK_CACHE or {}
	_G.YAZI_LNK_CACHE[lnk_path] = {
		target = target,
		ts = os.time(),
	}
end)

-- Batch getter - returns multiple simple values (avoids multiple sync boundary crossings)
local get_all_opts = ya.sync(function(st)
	return st.tree ~= false,
		st.level or 3,
		st.follow_symlinks ~= false,
		st.dereference == true,
		st.all ~= false,
		st.git_ignore ~= false,
		st.git_status == true,
		st.icons ~= false,
		st.ignore_glob or "",
		st.eza_colors or DEFAULT_EZA_COLORS
end)

-- Individual getters for entry point (need current value before toggling)
local get_tree = ya.sync(function(st) return st.tree ~= false end)
local get_level = ya.sync(function(st) return st.level or 3 end)
local get_follow_symlinks = ya.sync(function(st) return st.follow_symlinks ~= false end)
local get_all = ya.sync(function(st) return st.all ~= false end)
local get_git_ignore = ya.sync(function(st) return st.git_ignore ~= false end)
local get_git_status = ya.sync(function(st) return st.git_status == true end)

-- Sync setters (also trigger preview refresh)
local set_tree = ya.sync(function(st, val)
	st.tree = val
	local h = cx.active.current.hovered
	if h then ya.emit("peek", { 0, only_if = h.url, force = true }) end
end)
local set_level = ya.sync(function(st, val)
	st.level = val
	local h = cx.active.current.hovered
	if h then ya.emit("peek", { 0, only_if = h.url, force = true }) end
end)
local set_follow_symlinks = ya.sync(function(st, val)
	st.follow_symlinks = val
	local h = cx.active.current.hovered
	if h then ya.emit("peek", { 0, only_if = h.url, force = true }) end
end)
local set_all = ya.sync(function(st, val)
	st.all = val
	local h = cx.active.current.hovered
	if h then ya.emit("peek", { 0, only_if = h.url, force = true }) end
end)
local set_git_ignore = ya.sync(function(st, val)
	st.git_ignore = val
	local h = cx.active.current.hovered
	if h then ya.emit("peek", { 0, only_if = h.url, force = true }) end
end)
local set_git_status = ya.sync(function(st, val)
	st.git_status = val
	local h = cx.active.current.hovered
	if h then ya.emit("peek", { 0, only_if = h.url, force = true }) end
end)

-- Setup from user config
local apply_config = ya.sync(function(st, cfg)
	cfg = cfg or {}
	if cfg.default_tree ~= nil then st.tree = cfg.default_tree end
	if cfg.level ~= nil then st.level = cfg.level end
	if cfg.follow_symlinks ~= nil then st.follow_symlinks = cfg.follow_symlinks end
	if cfg.dereference ~= nil then st.dereference = cfg.dereference end
	if cfg.all ~= nil then st.all = cfg.all end
	if cfg.git_ignore ~= nil then st.git_ignore = cfg.git_ignore end
	if cfg.git_status ~= nil then st.git_status = cfg.git_status end
	if cfg.icons ~= nil then st.icons = cfg.icons end
	if cfg.eza_colors ~= nil then st.eza_colors = cfg.eza_colors end
	if cfg.ignore_glob ~= nil then
		if type(cfg.ignore_glob) == "table" then
			st.ignore_glob = table.concat(cfg.ignore_glob, "|")
		else
			st.ignore_glob = cfg.ignore_glob
		end
	end
end)

function M:setup(cfg)
	apply_config(cfg)
end

function M:entry(job)
	local args = string.gsub(job.args[1] or "", "^%s*(.-)%s*$", "%1")
	if args == "inc-level" then
		set_level(get_level() + 1)
	elseif args == "dec-level" then
		local lvl = get_level()
		if lvl > 1 then set_level(lvl - 1) end
	elseif args == "toggle-follow-symlinks" then
		set_follow_symlinks(not get_follow_symlinks())
	elseif args == "toggle-hidden" then
		set_all(not get_all())
	elseif args == "toggle-git-ignore" then
		set_git_ignore(not get_git_ignore())
	elseif args == "toggle-git-status" then
		set_git_status(not get_git_status())
	else
		set_tree(not get_tree())
	end
end

local function is_cloud_or_virtual_drive(path)
	local first_two = path:sub(1, 2):upper()
	return first_two == "G:" or first_two == "H:" or first_two == "\\\\"
end

local function resolve_url_shortcut(url_path)
	local f = io.open(url_path, "r")
	if not f then
		return nil, nil
	end
	local raw_url = nil
	for line in f:lines() do
		local val = line:match("^[Uu][Rr][Ll]%s*=%s*(.+)")
		if val then
			raw_url = val:gsub("[%r%n%s]+$", "")
			break
		end
	end
	f:close()

	if not raw_url or raw_url == "" then
		return nil, nil
	end

	if raw_url:match("^[Ff][Ii][Ll][Ee]:///") then
		local path = raw_url:sub(9)
		path = path:gsub("%%(%x%x)", function(hex)
			return string.char(tonumber(hex, 16))
		end)
		path = path:gsub("/", "\\"):gsub("[/\\]+$", "")
		return path, "local"
	elseif raw_url:match("^[A-Za-z]:[/\\]") then
		return raw_url:gsub("[/\\]+$", ""), "local"
	end

	return raw_url, "web"
end

function M:peek(job)
	-- Debounce ligero en el primer peek para evitar lanzar eza al desplazarse rapido
	if (job.skip or 0) == 0 then
		ya.sleep(0.06)
	end

	-- Single sync call to get all options
	local is_tree, level, follow_symlinks, dereference, all, git_ignore, git_status, icons, ignore_glob, eza_colors = get_all_opts()

	local target_path = tostring(job.file.url)
	local is_file_target = false
	local ext4 = target_path:sub(-4):lower()

	-- Si es un acceso directo .url (local file:/// o web https://)
	if ext4 == ".url" then
		local clean_url = target_path:gsub("[/\\]+$", "")
		local resolved, kind = resolve_url_shortcut(clean_url)
		if kind == "local" and resolved and resolved ~= "" then
			target_path = resolved
			local cha, _ = fs.cha(Url(resolved:gsub("\\", "/")))
			if cha and not cha.is_dir then
				is_file_target = true
			end
		else
			local lines = {
				ui.Line(""),
				ui.Line({ ui.Span("    ACCESO DIRECTO WEB (.url)"):style(ui.Style():fg("cyan"):bold()) }),
				ui.Line({ ui.Span("  " .. string.rep("─", 42)):style(ui.Style():dim()) }),
				ui.Line(""),
				ui.Line({ ui.Span("  Destino: "):style(ui.Style():dim()), ui.Span(resolved or "(sin URL válida)"):style(ui.Style():fg("yellow")) }),
				ui.Line(""),
				ui.Line({ ui.Span("  Pulsa Enter para abrir en el navegador."):style(ui.Style():dim()) }),
			}
			return ya.preview_widget(job, { ui.Text(lines):area(job.area):wrap(ui.Wrap.YES) })
		end
	-- Si es un acceso directo .lnk de Windows, resolver su ruta de destino real (con caché compartida)
	elseif ext4 == ".lnk" then
		local clean_lnk = target_path:gsub("[/\\]+$", "")
		local resolved = get_cached_lnk(clean_lnk)
		if not resolved then
			local exe = get_clip_exe()
			local out, _ = Command(exe)
				:arg({ "resolve-lnk", clean_lnk })
				:stdin(Command.NULL)
				:stdout(Command.PIPED)
				:stderr(Command.NULL)
				:output()
			if out and out.status and out.status.success then
				local res = (out.stdout or ""):gsub("%s+$", "")
				if res ~= "" then
					resolved = res:gsub("[/\\]+$", "")
					set_cached_lnk(clean_lnk, resolved)
				end
			end
		end
		if resolved and resolved ~= "" then
			target_path = resolved
			local cha, _ = fs.cha(Url(resolved:gsub("\\", "/")))
			if cha and not cha.is_dir then
				is_file_target = true
			end
		end
	end

	local is_cloud = is_cloud_or_virtual_drive(target_path)
	local effective_level = is_cloud and 1 or level

	local args = {
		"--color=always",
		"--group-directories-first",
		"--no-quotes",
		target_path,
	}
	if is_tree and not is_file_target then
		table.insert(args, "--tree")
		table.insert(args, string.format("--level=%d", effective_level))
	end
	if icons then
		table.insert(args, "--icons=always")
	end
	if follow_symlinks and not is_cloud then
		table.insert(args, "--follow-symlinks")
	end
	if all then
		table.insert(args, "--all")
	end
	if dereference and not is_cloud then
		table.insert(args, "--dereference")
	end
	if git_status and not is_cloud then
		table.insert(args, "--long")
		table.insert(args, "--no-permissions")
		table.insert(args, "--no-user")
		table.insert(args, "--no-time")
		table.insert(args, "--no-filesize")
		table.insert(args, "--git")
		table.insert(args, "--git-repos")
	end
	if git_ignore and not is_cloud then
		table.insert(args, "--git-ignore")
	end
	if ignore_glob ~= "" then
		table.insert(args, "-I")
		table.insert(args, ignore_glob)
	end

	local child, err = Command("eza")
		:env("EZA_COLORS", eza_colors)
		:arg(args)
		:stdin(Command.NULL)
		:stdout(Command.PIPED)
		:stderr(Command.NULL)
		:spawn()
	if not child then
		return ya.preview_widget(job, ui.Text("eza: " .. (err or "spawn failed")):area(job.area))
	end

	local limit = job.area.h
	local lines = ""
	local line_count = 0
	local skipped = 0

	repeat
		local line, event = child:read_line()
		if event ~= 0 then
			break
		elseif skipped < job.skip then
			skipped = skipped + 1
		else
			lines = lines .. line
			line_count = line_count + 1
		end
	until line_count >= limit

	pcall(function()
		child:start_kill()
		child:wait()
	end)

	-- tree mode outputs dir name as first line, so empty = 1 line; list mode empty = 0 lines
	local empty_output = (is_tree and not is_file_target and line_count <= 1) or (not is_tree and line_count == 0)

	if job.skip > 0 and line_count < limit then
		ya.emit("peek", {
			math.max(0, job.skip - (limit - line_count)),
			only_if = job.file.url,
			upper_bound = true,
		})
	elseif empty_output then
		render_empty_folder(job)
	else
		ya.preview_widget(job, {
			ui.Text.parse(lines):area(job.area),
		})
	end
end

function M:seek(job)
	local h = cx.active.current.hovered
	if h and h.url == job.file.url then
		local step = math.floor(job.units * job.area.h / 10)
		ya.emit("peek", {
			math.max(0, cx.active.preview.skip + step),
			only_if = job.file.url,
			force = true,
		})
	end
end

return M
