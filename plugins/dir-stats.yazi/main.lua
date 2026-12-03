--- @since 26.5.6
--- Calculo asincrono con debounce, cache compartida .lnk y proteccion Cloud para Yazi

local M = {}

local CACHE_TTL = 60

local function format_bytes(b)
	b = tonumber(b) or 0
	if b < 1024 then
		return string.format("%d B", b)
	elseif b < 1024 * 1024 then
		return string.format("%.1f KB", b / 1024)
	elseif b < 1024 * 1024 * 1024 then
		return string.format("%.1f MB", b / (1024 * 1024))
	else
		return string.format("%.2f GB", b / (1024 * 1024 * 1024))
	end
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

local peek_pending = ya.sync(function(st)
	local cwd_task = st.pending_cwd
	st.pending_cwd = nil
	return cwd_task, st.pending_hover, st.hover_seq or 0
end)

local commit_hover_claim = ya.sync(function(st, expected_target, expected_seq)
	if st.pending_hover == expected_target and (st.hover_seq or 0) == expected_seq then
		st.pending_hover = nil
		return true
	end
	return false
end)

local finish_worker_if_idle = ya.sync(function(st)
	if not st.pending_cwd and not st.pending_hover then
		st.worker_running = false
		return true
	end
	return false
end)

local save_stats = ya.sync(function(st, original, resolved, dirs, files, size_str, is_shallow)
	st.cache = st.cache or {}
	local now = os.time()
	local data = {
		dirs = dirs,
		files = files,
		size = size_str,
		shallow = (is_shallow == true),
		ts = now,
	}
	if original then
		st.cache[original] = data
	end
	if resolved then
		st.cache[resolved] = data
	end
	if ui and ui.render then
		ui.render()
	else
		ya.render()
	end
end)

local save_cwd_hidden = ya.sync(function(st, cwd_path, has_hidden)
	st.hidden_cache = st.hidden_cache or {}
	if cwd_path then
		st.hidden_cache[cwd_path] = {
			has_hidden = (has_hidden == true),
			ts = os.time(),
		}
	end
	if ui and ui.render then
		ui.render()
	else
		ya.render()
	end
end)

local function schedule_worker(st)
	local now = os.time()
	-- Evitar lanzar workers duplicados en paralelo si una carpeta grande tarda varios segundos
	if not st.worker_running or (now - (st.worker_ts or 0)) > 25 then
		st.worker_running = true
		st.worker_ts = now
		ya.emit("plugin", { "dir-stats" })
	end
end

local function update_active_targets(st)
	local cur = cx and cx.active and cx.active.current
	if not cur then return end

	local now = os.time()
	st.cache = st.cache or {}
	st.hidden_cache = st.hidden_cache or {}

	local need_worker = false

	-- 1. Verificar archivos ocultos en CWD (ligero, sin robocopy)
	if cur.cwd then
		local cwd_clean = tostring(cur.cwd):gsub("[/\\]+$", "")
		if cwd_clean ~= "" then
			local hc = st.hidden_cache[cwd_clean]
			if not hc or (now - (hc.ts or 0)) >= CACHE_TTL then
				st.pending_cwd = cwd_clean
				need_worker = true
			end
		end
	end

	-- 2. Verificar elemento bajo el cursor (solo si es carpeta o .lnk)
	local h = cur.hovered
	if h and h.url then
		local u = tostring(h.url):gsub("[/\\]+$", "")
		local is_dir = h.cha and h.cha.is_dir
		local is_lnk = (u:sub(-4):lower() == ".lnk")
		if is_dir or is_lnk then
			local entry = st.cache[u]
			if not entry or (now - (entry.ts or 0)) >= CACHE_TTL then
				if st.pending_hover ~= u then
					st.pending_hover = u
					st.hover_seq = (st.hover_seq or 0) + 1
				end
				need_worker = true
			else
				st.pending_hover = nil
			end
		else
			st.pending_hover = nil
		end
	else
		st.pending_hover = nil
	end

	if need_worker then
		schedule_worker(st)
	end
end

local trigger_refresh = ya.sync(function(st)
	st.cache = {}
	st.hidden_cache = {}
	_G.YAZI_LNK_CACHE = {}
	st.pending_cwd = nil
	st.pending_hover = nil
	st.hover_seq = (st.hover_seq or 0) + 1
	st.worker_running = false

	update_active_targets(st)

	if ui and ui.render then
		ui.render()
	else
		ya.render()
	end
end)

function M.setup(st)
	st.cache = st.cache or {}
	st.hidden_cache = st.hidden_cache or {}
	st.worker_running = false
	st.hover_seq = 0

	local function on_event()
		update_active_targets(st)
	end

	ps.sub("hover", on_event)
	ps.sub("cd", on_event)
	ps.sub("tab", on_event)
end

function M.get_stats(st, path)
	if not path or path == "" then return nil end
	local clean = tostring(path):gsub("[/\\]+$", "")
	st.cache = st.cache or {}
	local entry = st.cache[clean]
	local now = os.time()
	if not entry or (now - (entry.ts or 0)) >= CACHE_TTL then
		if st.pending_hover ~= clean then
			st.pending_hover = clean
			st.hover_seq = (st.hover_seq or 0) + 1
			schedule_worker(st)
		end
	end
	return entry
end

function M.has_cwd_hidden(st, cwd_path)
	if not cwd_path or cwd_path == "" then return false end
	local clean = tostring(cwd_path):gsub("[/\\]+$", "")
	st.hidden_cache = st.hidden_cache or {}
	local entry = st.hidden_cache[clean]
	if entry then
		return entry.has_hidden == true
	end
	return false
end

local function is_cloud_or_virtual_drive(path)
	local first_two = path:sub(1, 2):upper()
	-- G:, H: (Google Drive virtual) o rutas UNC de red (\\)
	if first_two == "G:" or first_two == "H:" or first_two == "\\\\" then
		return true
	end
	return false
end

local function check_hidden_in_dir(dir_path)
	local has_hidden = false
	local ok_rd, entries = pcall(fs.read_dir, Url(dir_path), { limit = 200 })
	if ok_rd and entries then
		for _, entry in ipairs(entries) do
			local name = tostring(entry.url):gsub("[\\/]+$", ""):match("([^\\/]+)$")
			if (name and name:sub(1, 1) == ".") or (entry.cha and entry.cha.is_hidden) then
				has_hidden = true
				break
			end
		end
	end
	return has_hidden
end

local function scan_shallow_dir(dir_path)
	local sub_dirs = 0
	local total_files = 0
	local total_bytes = 0
	local ok_rd, entries = pcall(fs.read_dir, Url(dir_path), { limit = 500 })
	if ok_rd and entries then
		for _, entry in ipairs(entries) do
			if entry.cha then
				if entry.cha.is_dir then
					sub_dirs = sub_dirs + 1
				else
					total_files = total_files + 1
					total_bytes = total_bytes + (tonumber(entry.cha.len) or 0)
				end
			end
		end
	end
	return sub_dirs, total_files, format_bytes(total_bytes)
end

function M:entry(job)
	local args = job and job.args or {}
	local action = args[1]
	if action == "refresh" or action == "--refresh" or action == "reload" then
		trigger_refresh()
		ya.notify({
			title = "Yazi",
			content = "Métricas recargadas",
			timeout = 1.5,
			level = "info",
		})
	elseif action == "silent-refresh" then
		trigger_refresh()
	end

	while true do
		local cwd_task, hover_target, seq1 = peek_pending()

		-- 1. Resolver alerta de archivos ocultos en CWD (instantáneo < 1ms)
		if cwd_task and cwd_task ~= "" then
			local has_hidden = check_hidden_in_dir(cwd_task)
			save_cwd_hidden(cwd_task, has_hidden)
		end

		-- 2. Resolver estadísticas del elemento seleccionado con Debounce (220ms)
		if hover_target and hover_target ~= "" then
			ya.sleep(0.22)
			if commit_hover_claim(hover_target, seq1) then
				local clean = tostring(hover_target):gsub("[/\\]+$", "")
				local original = clean
				local resolved = clean
				local is_lnk = (clean:sub(-4):lower() == ".lnk")

				if is_lnk then
					local cached_target = get_cached_lnk(clean)
					if cached_target then
						resolved = cached_target
					else
						local exe = get_clip_exe()
						local out, _ = Command(exe)
							:arg({ "resolve-lnk", clean })
							:stdin(Command.NULL)
							:stdout(Command.PIPED)
							:stderr(Command.NULL)
							:output()
						if out and out.status and out.status.success then
							local res = (out.stdout or ""):gsub("%s+$", "")
							if res ~= "" then
								resolved = res:gsub("[/\\]+$", "")
								set_cached_lnk(clean, resolved)
							end
						end
					end
				end

				local is_file_target = false
				if is_lnk then
					local cha, _ = fs.cha(Url(resolved:gsub("\\", "/")))
					if cha and not cha.is_dir then
						is_file_target = true
						local b = cha.len or 0
						save_stats(original, resolved, 0, 1, format_bytes(b))
					end
				end

				if not is_file_target then
					if is_cloud_or_virtual_drive(resolved) then
						-- Protección Cloud (Google Drive G:/H:): lectura superficial instantánea
						local s_dirs, s_files, s_size = scan_shallow_dir(resolved)
						save_stats(original, resolved, s_dirs, s_files, s_size, true)
					else
						local exe = get_clip_exe()
						local output, _ = Command(exe)
							:arg({ "dir-stats", resolved })
							:stdin(Command.NULL)
							:stdout(Command.PIPED)
							:stderr(Command.NULL)
							:output()

						if output and output.status and output.status.success and output.stdout then
							local d_str, f_str, b_str = output.stdout:match("(%d+)|(%d+)|(%d+)")
							if d_str and f_str and b_str then
								local sub_dirs = tonumber(d_str) or 0
								local total_files = tonumber(f_str) or 0
								local size_str = format_bytes(tonumber(b_str) or 0)
								save_stats(original, resolved, sub_dirs, total_files, size_str, false)
							end
						end
					end
				end
			end
		end

		if finish_worker_if_idle() then
			break
		end
	end
end

return M
