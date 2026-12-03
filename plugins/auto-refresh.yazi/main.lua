--- @since 26.5.6
--- Refresco automatico por eventos (sin tareas colgadas "1 left") y recarga total F5
--- incluyendo listado de carpetas, metricas y 3ra columna (vista previa).

local M = {}

local DEFAULT_THROTTLE = 4

local function is_cloud_or_network(path)
	if not path or path == "" then
		return false
	end
	local first_two = path:sub(1, 2):upper()
	return first_two == "G:" or first_two == "H:" or first_two == "\\\\"
end

local function can_auto_refresh()
	local active = cx and cx.active
	local cur = active and active.current
	local cwd = cur and cur.cwd
	if not cwd then
		return false, nil
	end

	local path = tostring(cwd)
	if is_cloud_or_network(path) then
		return false, nil
	end

	if active.mode and active.mode.is_visual then
		return false, nil
	end
	if _G.YAZI_CONFLICT_MODAL and _G.YAZI_CONFLICT_MODAL.active then
		return false, nil
	end
	if _G.YAZI_CREATE_MODAL and _G.YAZI_CREATE_MODAL.active then
		return false, nil
	end
	if cur.files and cur.files.filter then
		return false, nil
	end

	return true, path
end

local bump_preview_epoch = ya.sync(function()
	_G.YAZI_PREVIEW_EPOCH = (_G.YAZI_PREVIEW_EPOCH or 0) + 1
	_G.YAZI_LNK_CACHE = {}
	_G.YAZI_GLOW_CACHE = {}
	_G.YAZI_DOC_CACHE = {}
end)

local get_hover_and_skip = ya.sync(function()
	local active = cx and cx.active
	local cur = active and active.current
	local h = cur and cur.hovered
	local skip = (active and active.preview and active.preview.skip) or 0
	return h and h.url or nil, skip
end)

function M.setup(st, opts)
	local throttle = (opts and tonumber(opts.throttle or opts.interval)) or DEFAULT_THROTTLE
	if throttle > 6 then
		throttle = DEFAULT_THROTTLE
	end
	st.last_refresh = st.last_refresh or {}

	local function refresh_on_event()
		local ok, path = can_auto_refresh()
		if not ok or not path then
			return
		end
		local now = os.time()
		local prev = st.last_refresh[path] or 0
		if (now - prev) >= throttle then
			st.last_refresh[path] = now
			ya.emit("refresh", {})
		end
	end

	-- Refresco silencioso al cambiar de pestana o carpeta (0 tareas en segundo plano, sin "1 left")
	ps.sub("tab", refresh_on_event)
	ps.sub("cd", refresh_on_event)
end

function M:entry(job)
	local action = job and job.args and job.args[1] or "hard-refresh"
	if action ~= "hard-refresh" and action ~= "refresh" then
		return
	end

	-- 1. Invalidar caches de previsualizacion y accesos directos
	bump_preview_epoch()

	-- 2. Releer listado actual del sistema de archivos
	ya.emit("refresh", {})

	-- 3. Recargar metricas recursivas y colores de pestanas
	ya.emit("plugin", { "dir-stats", "silent-refresh" })
	ya.emit("plugin", { "tab-colors", "reload-silent" })

	-- 4. Esperar un instante para que Yazi actualice metadatos (mtime/len) y forzar re-render de la 3ra columna
	ya.sleep(0.10)
	local h_url, cur_skip = get_hover_and_skip()
	if h_url then
		ya.emit("peek", { cur_skip or 0, only_if = h_url, force = true })
	end

	ya.notify({
		title = "Yazi",
		content = "Carpeta, métricas y vista previa recargadas",
		timeout = 1.6,
		level = "info",
	})
end

return M
