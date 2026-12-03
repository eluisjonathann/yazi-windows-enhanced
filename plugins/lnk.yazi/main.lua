--- @since 26.5.6
--- Plugin lnk.yazi para creación, navegación inteligente y retorno de origen de accesos directos .lnk en Windows

local get_state = ya.sync(function()
	local hovered = cx.active.current.hovered
	local hovered_path = hovered and tostring(hovered.url) or nil
	local cwd = tostring(cx.active.current.cwd)

	local selected = {}
	if cx.active and cx.active.selected then
		for k, v in pairs(cx.active.selected) do
			local url = (type(k) == "userdata" and k) or (type(v) == "userdata" and v) or v.url or (type(k) == "string" and k) or v
			local p = tostring(url)
			if p and p ~= "" and p ~= "true" and p ~= "false" then
				table.insert(selected, p)
			end
		end
	end

	local paths = {}
	for _, p in ipairs(selected) do
		table.insert(paths, p)
	end
	if #paths == 0 and cx.yanked then
		for k, v in pairs(cx.yanked) do
			local url = (type(k) == "userdata" and k) or (type(v) == "userdata" and v) or v.url or (type(k) == "string" and k) or v
			local p = tostring(url)
			if p and p ~= "" and p ~= "true" and p ~= "false" then
				table.insert(paths, p)
			end
		end
	end
	if #paths == 0 and hovered_path then
		table.insert(paths, hovered_path)
	end

	return {
		hovered_path = hovered_path,
		hovered_is_dir = hovered and hovered.cha and hovered.cha.is_dir or false,
		cwd = cwd,
		paths = paths,
		selected = selected,
	}
end)

local set_origin = ya.sync(function(state, target_path, origin_path)
	state.origins = state.origins or {}
	local clean_target = tostring(target_path):gsub("\\", "/"):lower():gsub("/+$", "")
	local clean_origin = tostring(origin_path):gsub("\\", "/")
	state.origins[clean_target] = clean_origin
end)

local get_and_clear_origin = ya.sync(function(state)
	if not state.origins then return nil end
	local cwd = tostring(cx.active.current.cwd):gsub("\\", "/"):lower():gsub("/+$", "")
	local origin = state.origins[cwd]
	if origin then
		state.origins[cwd] = nil
		return origin
	end
	return nil
end)

local BINARY_EXTENSIONS = {
	-- Audio
	mp3 = true, wav = true, flac = true, m4a = true, aac = true,
	ogg = true, wma = true, opus = true, mid = true, midi = true, aiff = true,
	-- Video
	mp4 = true, mkv = true, avi = true, mov = true, wmv = true,
	flv = true, webm = true, m4v = true, ts = true, mpg = true, mpeg = true,
	-- Documentos binarios y Office
	pdf = true, doc = true, docx = true, xls = true, xlsx = true,
	ppt = true, pptx = true, odt = true, ods = true, odp = true,
	epub = true, mobi = true,
	-- Imágenes
	png = true, jpg = true, jpeg = true, gif = true, webp = true,
	bmp = true, ico = true, tiff = true, tif = true, psd = true, ai = true, raw = true,
	-- Archivos comprimidos
	zip = true, rar = true, ["7z"] = true, tar = true, gz = true,
	bz2 = true, xz = true, iso = true, cab = true, zst = true,
	-- Ejecutables y librerías
	exe = true, dll = true, so = true, bin = true, msi = true, sys = true, vbs = true,
	-- Fuentes
	ttf = true, otf = true, woff = true, woff2 = true, eot = true,
}

local TEXT_EXTENSIONS = {
	-- Plain text & Documentation
	txt = true, text = true, md = true, markdown = true, rst = true,
	log = true, org = true, adoc = true, asciidoc = true,
	-- Config & Data formats
	json = true, jsonc = true, json5 = true,
	toml = true, yaml = true, yml = true,
	xml = true, xaml = true, svg = true,
	csv = true, tsv = true,
	ini = true, conf = true, config = true, cfg = true,
	env = true, properties = true, inf = true, reg = true,
	-- Programming languages
	py = true, pyw = true, ipynb = true,
	lua = true,
	js = true, mjs = true, cjs = true, jsx = true,
	ts = true, mts = true, cts = true, tsx = true,
	html = true, htm = true, xhtml = true,
	css = true, scss = true, sass = true, less = true,
	c = true, cpp = true, cc = true, cxx = true,
	h = true, hpp = true, hxx = true, hh = true,
	cs = true, java = true, kt = true, kts = true,
	rs = true, go = true,
	php = true, rb = true, pl = true, pm = true,
	r = true, rmd = true, jl = true,
	sql = true, ddl = true, dml = true,
	ps1 = true, psm1 = true, psd1 = true,
	bat = true, cmd = true,
	sh = true, bash = true, zsh = true, fish = true,
	ahk = true,
	tex = true, bib = true, sty = true, cls = true, ltx = true,
	diff = true, patch = true, gitignore = true, gitattributes = true,
	editorconfig = true
}

local function is_text_file(filepath)
	if not filepath or filepath == "" then return false end
	local filename = filepath:match("([^/\\]+)$") or filepath
	local lower_name = filename:lower()

	if lower_name:match("^%.env") or lower_name:match("^%.git") or lower_name:match("^%.editorconfig") or
	   lower_name:match("^%.prettier") or lower_name:match("^%.eslint") or lower_name:match("^dockerfile") or
	   lower_name:match("^makefile") or lower_name:match("^license") or lower_name:match("^readme") or
	   lower_name:match("^gemfile") or lower_name:match("^procfile") or lower_name:match("^vagrantfile") then
		return true
	end

	local ext = lower_name:match("%.([%w_]+)$")
	if not ext or ext == "" then
		return true
	end

	if BINARY_EXTENSIONS[ext] then
		return false
	end

	return true
end

local MARKDOWN_TEXT_EXTENSIONS = {
	-- Formatos Markdown
	md = true,
	markdown = true,
	mdown = true,
	mkd = true,
	mdwn = true,
	mdx = true,
	-- Texto plano y notas / apuntes
	txt = true,
	text = true,
	rst = true,
	org = true,
	adoc = true,
	asciidoc = true,
}

local function is_markdown_or_text_file(filepath)
	if not filepath or filepath == "" then return false end
	local filename = filepath:match("([^/\\]+)$") or filepath
	local lower_name = filename:lower()

	local ext = lower_name:match("%.([%w_]+)$")
	if ext and MARKDOWN_TEXT_EXTENSIONS[ext] then
		return true
	end

	return false
end

local function get_exe_path()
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

local function launch_mowl(paths)
	if not paths or #paths == 0 then return end
	local files_arg = ""
	for _, p in ipairs(paths) do
		local clean = tostring(p):gsub("/", "\\")
		files_arg = files_arg .. string.format([[ "%s"]], clean)
	end
	local localapp = os.getenv("LOCALAPPDATA") or ""
	local mowl_exe = localapp ~= "" and (localapp .. "\\Mowl\\mowl.exe") or ""
	local f = mowl_exe ~= "" and io.open(mowl_exe, "r") or nil
	local cmd
	if f then
		f:close()
		cmd = string.format('"%s" open-file --app "%s"%s', get_exe_path(), mowl_exe, files_arg)
	else
		cmd = string.format('"%s" open-file%s', get_exe_path(), files_arg)
	end
	ya.emit("shell", { cmd, orphan = true })
end

local function launch_npp(paths)
	if not paths or #paths == 0 then return end
	local files_arg = ""
	for _, p in ipairs(paths) do
		local clean = tostring(p):gsub("/", "\\")
		files_arg = files_arg .. string.format([[ "%s"]], clean)
	end
	local cmd = string.format('"%s" open-file --app "C:\\Program Files\\Notepad++\\notepad++.exe" --app-arg "-nosession"%s', get_exe_path(), files_arg)
	ya.emit("shell", { cmd, orphan = true })
end

local function is_executable_target(path)
	local lower = path:lower()
	return lower:match("%.exe$") ~= nil
		or lower:match("%.bat$") ~= nil
		or lower:match("%.cmd$") ~= nil
		or lower:match("%.msc$") ~= nil
end

local function launch_lnk(lnk_path)
	local win_lnk = lnk_path:gsub("/", "\\")
	ya.emit("shell", { string.format('"%s" open-file "%s"', get_exe_path(), win_lnk), orphan = true })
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

local function resolve_local_url(url_path)
	local f = io.open(url_path, "r")
	if not f then
		return nil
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
		return nil
	end

	local path = nil
	if raw_url:match("^[Ff][Ii][Ll][Ee]:///") then
		path = raw_url:sub(9)
		path = path:gsub("%%(%x%x)", function(hex)
			return string.char(tonumber(hex, 16))
		end)
		path = path:gsub("/", "\\"):gsub("[/\\]+$", "")
	elseif raw_url:match("^[A-Za-z]:[/\\]") then
		path = raw_url:gsub("[/\\]+$", "")
	else
		return nil
	end

	if path == "" then
		return nil
	end
	return path
end

-- Vía rápida en un único cruce síncrono: si no es .lnk ni .url, emite enter/open de inmediato
local try_fast_open = ya.sync(function(_, is_tab)
	local hovered = cx.active.current.hovered
	if not hovered then
		return nil, nil
	end
	local h = tostring(hovered.url)
	local is_dir = hovered.cha and hovered.cha.is_dir or false
	local ext4 = h:sub(-4):lower()
	if ext4 ~= ".lnk" and ext4 ~= ".url" then
		if is_tab and is_dir then
			ya.emit("tab_create", { Url(h:gsub("\\", "/")) })
		else
			ya.emit(is_dir and "enter" or "open", { hovered = true })
		end
		return nil, nil
	end
	return h, tostring(cx.active.current.cwd)
end)

local fast_leave = ya.sync(function(state)
	if state.origins then
		local cwd = tostring(cx.active.current.cwd):gsub("\\", "/"):lower():gsub("/+$", "")
		local origin = state.origins[cwd]
		if origin then
			state.origins[cwd] = nil
			ya.emit("cd", { Url(origin) })
			return
		end
	end
	if _G.YAZI_CAN_LEAVE_ACTIVE_TAB then
		local allowed, pinned_root = _G.YAZI_CAN_LEAVE_ACTIVE_TAB()
		if not allowed then
			local now = os.time()
			if not state.last_pin_warn or (now - state.last_pin_warn) >= 2 then
				state.last_pin_warn = now
				local clean_root = tostring(pinned_root or ""):gsub("\\", "/")
				local root_name = clean_root:match("^[A-Za-z]:/$") and clean_root or (clean_root:match("([^/]+)$") or "raíz")
				ya.notify({
					title = "Pestaña fijada",
					content = string.format("Tope superior en '%s' (pulsa t p para desfijar)", root_name),
					timeout = 1.6,
					level = "info",
				})
			end
			return
		end
	end
	ya.emit("leave", {})
end)

local function parse_action(job)
	if not job or not job.args then return "open" end
	if job.args.action then return job.args.action end
	if type(job.args) == "table" then
		for _, v in ipairs(job.args) do
			local str = tostring(v)
			local act = str:match("%-%-action=([%w_]+)") or str:match("^%-%-([%w_]+)$") or str:match("^([%w_]+)$")
			if act == "open" or act == "open_tab" or act == "open_gui" or act == "open_npp" or act == "leave" or act == "create" or act == "create_lnk" or act == "create_junction" then
				return act
			end
		end
	end
	return "open"
end

local M = {}

function M:entry(job)
	local action = parse_action(job)
	if action == "create" or action == "create_lnk" then
		return self:create(false)
	elseif action == "create_junction" then
		return self:create(true)
	elseif action == "leave" then
		return self:leave()
	elseif action == "open_tab" then
		return self:open(true)
	elseif action == "open_gui" or action == "open_npp" then
		return self:open_gui()
	else
		return self:open(false)
	end
end

function M:open(is_tab)
	local h, cwd = try_fast_open(is_tab)
	if not h then
		return
	end

	-- Solo llega aquí si es un archivo .lnk o .url
	local clean_lnk = h:gsub("[/\\]+$", "")
	local is_url = clean_lnk:sub(-4):lower() == ".url"
	local target = nil
	if is_url then
		target = resolve_local_url(clean_lnk)
	else
		target = get_cached_lnk(clean_lnk)
		if not target then
			local exe = get_exe_path()
			local output, _ = Command(exe):arg("resolve-lnk"):arg(clean_lnk):output()
			if output and output.status and output.status.success then
				local res = (output.stdout or ""):gsub("%s+$", "")
				if res ~= "" then
					target = res:gsub("[/\\]+$", "")
					set_cached_lnk(clean_lnk, target)
				end
			end
		end
	end

	if target and target ~= "" then
		local target_clean = target:gsub("\\", "/")
		local target_url = Url(target_clean)
		local cha, _ = fs.cha(target_url)
		if cha and cha.is_dir then
			if is_tab then
				ya.emit("tab_create", { target_url })
			else
				set_origin(target_clean, cwd)
				ya.emit("cd", { target_url })
			end
			return
		elseif cha then
			if is_executable_target(target_clean) then
				launch_lnk(clean_lnk)
			else
				ya.emit("open", { target_url })
			end
			return
		end
	end
	launch_lnk(clean_lnk)
end

function M:open_gui()
	local state = get_state()
	local h = state.hovered_path

	if not h and #state.selected == 0 then
		return
	end

	-- 1. Si hay múltiples archivos seleccionados explícitamente
	if #state.selected > 0 then
		local mowl_files = {}
		local npp_files = {}
		local other_files = {}

		for _, p in ipairs(state.selected) do
			local clean_p = p:gsub("\\", "/")
			local url = Url(clean_p)
			local cha, _ = fs.cha(url)
			if cha and not cha.is_dir then
				if is_markdown_or_text_file(clean_p) then
					table.insert(mowl_files, p)
				elseif is_text_file(clean_p) then
					table.insert(npp_files, p)
				else
					table.insert(other_files, clean_p)
				end
			end
		end

		if #mowl_files > 0 then
			launch_mowl(mowl_files)
		end

		if #npp_files > 0 then
			launch_npp(npp_files)
		end

		for _, of in ipairs(other_files) do
			ya.emit("open", { Url(of) })
		end
		return
	end

	-- 2. Si el elemento bajo el cursor es un acceso directo .lnk o .url
	local ext4 = h and h:sub(-4):lower() or ""
	if ext4 == ".lnk" or ext4 == ".url" then
		local clean_lnk = h:gsub("[/\\]+$", "")
		local target = nil
		if ext4 == ".url" then
			target = resolve_local_url(clean_lnk)
		else
			target = get_cached_lnk(clean_lnk)
			if not target then
				local exe = get_exe_path()
				local output, _ = Command(exe):arg("resolve-lnk"):arg(clean_lnk):output()
				if output and output.status and output.status.success then
					local res = (output.stdout or ""):gsub("%s+$", "")
					if res ~= "" then
						target = res:gsub("[/\\]+$", "")
						set_cached_lnk(clean_lnk, target)
					end
				end
			end
		end
		if target and target ~= "" then
			local target_clean = target:gsub("\\", "/")
			local target_url = Url(target_clean)
			local cha, _ = fs.cha(target_url)
			if cha and cha.is_dir then
				set_origin(target_clean, state.cwd)
				ya.emit("cd", { target_url })
				return
			elseif cha then
				if is_markdown_or_text_file(target_clean) then
					launch_mowl({ target })
				elseif is_text_file(target_clean) then
					launch_npp({ target })
				elseif is_executable_target(target_clean) then
					launch_lnk(clean_lnk)
				else
					ya.emit("open", { target_url })
				end
				return
			else
				launch_lnk(clean_lnk)
				return
			end
		else
			launch_lnk(clean_lnk)
			return
		end
	end

	-- 3. Si el elemento bajo el cursor es un DIRECTORIO:
	-- NUNCA abrirlo en Notepad++ ni Mowl (evita abrir masivamente todos los archivos de la carpeta).
	-- Navegar hacia el interior:
	if state.hovered_is_dir then
		ya.emit("enter", {})
		return
	end

	-- 4. Si el elemento bajo el cursor es un ARCHIVO:
	if h then
		if is_markdown_or_text_file(h) then
			-- Archivos Markdown y texto/apuntes van a Mowl
			launch_mowl({ h })
		elseif is_text_file(h) then
			-- Archivos de código, scripts o configuración van a Notepad++
			launch_npp({ h })
		else
			-- Multimedia (Audio, Video), PDFs, Imágenes, Office van a su app por defecto
			ya.emit("open", { hovered = true })
		end
	end
end

function M:leave()
	fast_leave()
end

function M:create(is_junction)
	local state = get_state()
	if #state.paths == 0 then
		ya.notify({
			title = is_junction and "Punto de Unión (Junction)" or "Acceso Directo (.lnk)",
			content = "No hay archivos ni carpetas seleccionadas o copiadas",
			timeout = 2.5,
			level = "warn",
		})
		return
	end

	local paths_to_process = {}
	if is_junction then
		for _, p in ipairs(state.paths) do
			local cha, _ = fs.cha(Url(p:gsub("\\", "/")))
			if cha and cha.is_dir then
				table.insert(paths_to_process, p)
			end
		end
		if #paths_to_process == 0 then
			ya.notify({
				title = "Punto de Unión (Junction)",
				content = "Solo se pueden crear Puntos de Unión sobre carpetas/directorios",
				timeout = 3.5,
				level = "warn",
			})
			return
		end
	else
		paths_to_process = state.paths
	end

	local prefix = is_junction and "junction_yazi_" or "lnk_yazi_"
	local tmp = os.getenv("TEMP") .. "\\" .. prefix .. os.time() .. ".txt"
	local f = io.open(tmp, "wb")
	if not f then return end
	for _, p in ipairs(paths_to_process) do
		f:write(p:gsub("/", "\\") .. "\r\n")
	end
	f:close()

	local exe = get_exe_path()
	local mode_arg = is_junction and "create-junction" or "create-lnk"
	local child, err = Command(exe):arg(mode_arg):arg(tmp):arg(state.cwd):spawn()
	if child then
		local status = child:wait()
		os.remove(tmp)
		if status and status.success then
			ya.notify({
				title = is_junction and "Punto de Unión NTFS" or "Acceso Directo .lnk",
				content = string.format("Creado %d %s", #paths_to_process, is_junction and "punto(s) de unión (Junction)" or "acceso(s) directo(s) .lnk"),
				timeout = 2.5,
				level = "info",
			})
		else
			ya.notify({
				title = "Error",
				content = "Fallo al crear " .. (is_junction and "Junction (¿ya existe en destino?)" or "acceso directo"),
				timeout = 3,
				level = "error",
			})
		end
	else
		ya.notify({ title = "Error", content = "Fallo al ejecutar utilitario: " .. tostring(err), timeout = 3, level = "error" })
	end
end

return M
