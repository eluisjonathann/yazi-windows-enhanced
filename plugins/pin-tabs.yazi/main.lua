--- @since 26.5.6
--- Plugin pin-tabs.yazi: Pestanas fijadas estilo FreeCommander (t p / Ctrl+Space / t t).
--- - Fija una carpeta raiz inmutable por pestana (no se sobrescribe al navegar).
--- - Permite entrar a subcarpetas pero bloquea subir mas alla de la raiz fijada (← / h).
--- - Ctrl+Space retorna al instante a la carpeta raiz fijada de la pestana activa.
--- - Bloquea cierre accidental (Ctrl+c / Ctrl+w) y restaura siempre las raices fijadas al reiniciar.
--- - Apila las pestanas fijadas a la izquierda (1..N) y abre nuevas pestanas al final.

local M = {}

-- ==============================================================================
-- OPCION RAPIDA (1 linea): Apilar pestanas fijadas a la izquierda (1..N)
-- Cambia a `false` si prefieres desactivar el apilado automatico.
-- ==============================================================================
local APILAR_FIJADAS_IZQUIERDA = true

local CONFIG_DIR = os.getenv("YAZI_CONFIG_HOME") or ((os.getenv("APPDATA") or "") .. "\\yazi\\config")
local STORE_PATH = CONFIG_DIR .. "\\pestanas-fijas.toml"

local function to_clean_url_path(p)
	if not p or p == "" then return "" end
	local s = tostring(p):gsub("\\", "/")
	if s:match("^[A-Za-z]:/?$") then
		return s:sub(1, 2):upper() .. "/"
	end
	return s:gsub("/+$", "")
end

local function normalize_path(p)
	local clean = to_clean_url_path(p)
	if clean == "" then return "" end
	return clean:lower()
end

local function to_toml_path(p)
	local clean = to_clean_url_path(p)
	if clean == "" then return "" end
	return clean:gsub('"', '\\"')
end

local function basename_of(p)
	local clean = to_clean_url_path(p)
	if clean == "" then return "pestaña" end
	if clean:match("^[A-Za-z]:/$") then
		return clean
	end
	return clean:match("([^/]+)$") or clean
end

-- Extrae un identificador estable para la pestana (nunca usa direcciones de memoria "0x...").
-- Prioriza tab.id.value / tonumber(tab.id); si es userdata puro, conserva el userdata
-- para compararlo mediante el operador `==` nativo de mlua (MetaMethod::Eq).
local function get_tab_key(tab)
	if not tab then return nil end
	local ok_raw, raw_id = pcall(function() return tab.id end)
	if not ok_raw or raw_id == nil then
		return nil
	end
	if type(raw_id) == "number" or type(raw_id) == "string" then
		return tostring(raw_id)
	end
	local ok_val, val = pcall(function() return raw_id.value end)
	if ok_val and (type(val) == "number" or type(val) == "string") then
		return tostring(val)
	end
	local ok_num, num = pcall(tonumber, raw_id)
	if ok_num and num then
		return tostring(num)
	end
	local s = tostring(raw_id)
	if s and not s:find("0x", 1, true) then
		return s
	end
	return raw_id
end

local function keys_equal(a, b)
	if a == nil or b == nil then return false end
	local ok, eq = pcall(function() return a == b end)
	return ok and eq == true
end

local function find_pinned_entry(key)
	if key == nil then return nil, nil end
	local list = _G.YAZI_PINNED_TABS
	if not list then return nil, nil end
	for i = 1, #list do
		local entry = list[i]
		if entry and keys_equal(entry.key, key) then
			return i, entry
		end
	end
	return nil, nil
end

local function is_tab_pinned_raw(tab)
	local key = get_tab_key(tab)
	local idx = find_pinned_entry(key)
	return idx ~= nil
end

local function set_pinned_entry(key, root_path)
	if key == nil then return end
	local clean_root = to_clean_url_path(root_path)
	if clean_root == "" then return end
	_G.YAZI_PINNED_TABS = _G.YAZI_PINNED_TABS or {}
	local idx, entry = find_pinned_entry(key)
	if idx and entry then
		entry.root = clean_root
	else
		_G.YAZI_PINNED_TABS[#_G.YAZI_PINNED_TABS + 1] = {
			key = key,
			root = clean_root,
		}
	end
end

local function remove_pinned_entry(key)
	local idx = find_pinned_entry(key)
	if idx then
		table.remove(_G.YAZI_PINNED_TABS, idx)
	end
end

-- Calcula cuantos pasos adyacentes (-1 izquierda / +1 derecha) debe moverse la pestana
-- activa para mantener TODAS las fijadas apiladas a la izquierda (1..N) sin alterar su orden.
local function compute_active_move_delta()
	if not APILAR_FIJADAS_IZQUIERDA then
		return 0
	end
	if not cx or not cx.tabs or #cx.tabs < 2 then
		return 0
	end
	local total = #cx.tabs
	local active_idx = cx.tabs.idx
	if not active_idx or active_idx < 1 or active_idx > total then
		return 0
	end

	local active_pinned = is_tab_pinned_raw(cx.tabs[active_idx])
	if active_pinned then
		local first_unpin = nil
		for i = 1, total do
			if not is_tab_pinned_raw(cx.tabs[i]) then
				first_unpin = i
				break
			end
		end
		if first_unpin and active_idx > first_unpin then
			return -(active_idx - first_unpin)
		end
	else
		local last_pin = nil
		for i = total, 1, -1 do
			if is_tab_pinned_raw(cx.tabs[i]) then
				last_pin = i
				break
			end
		end
		if last_pin and active_idx < last_pin then
			return last_pin - active_idx
		end
	end
	return 0
end

local function load_saved_paths()
	local paths = {}
	local f = io.open(STORE_PATH, "r")
	if not f then
		return paths
	end
	local raw = f:read("*a") or ""
	f:close()

	for line in raw:gmatch("[^\r\n]+") do
		local t = line:match("^%s*(.-)%s*$")
		if t ~= "" and t:sub(1, 1) ~= "#" then
			local r = t:match('^ruta%s*=%s*"(.-)"$') or t:match("^ruta%s*=%s*'(.-)'$")
			if r and r ~= "" then
				local clean = to_clean_url_path(r)
				if clean ~= "" then
					paths[#paths + 1] = clean
				end
			end
		end
	end
	return paths
end

local function write_saved_paths(paths)
	local out = {
		"# ==============================================================================",
		"# PESTANAS FIJADAS (pin-tabs.yazi - atajos: t p fijar/desfijar | Ctrl+Space volver a raiz)",
		"# ==============================================================================",
		"# Administrado automaticamente por pin-tabs.yazi (estilo FreeCommander).",
		"# Cada pestana fijada conserva su carpeta raiz original (no se sobrescribe al navegar),",
		"# bloquea subir por encima de esa raiz con <- / h y se restaura siempre aqui al abrir.",
		"# ==============================================================================",
		"",
	}
	for _, p in ipairs(paths) do
		out[#out + 1] = "[[fijada]]"
		out[#out + 1] = string.format('ruta = "%s"', to_toml_path(p))
		out[#out + 1] = ""
	end
	local f = io.open(STORE_PATH, "wb")
	if f then
		f:write(table.concat(out, "\n"))
		f:close()
	end
end

local function build_persisted_paths()
	_G.YAZI_PINNED_TABS = _G.YAZI_PINNED_TABS or {}
	_G.YAZI_PINNED_OFFLINE = _G.YAZI_PINNED_OFFLINE or {}
	if not cx or not cx.tabs then
		return nil, nil
	end

	local alive = {}
	local paths = {}
	local seen_norm = {}

	for i = 1, #cx.tabs do
		local tab = cx.tabs[i]
		local key = get_tab_key(tab)
		local _, entry = find_pinned_entry(key)
		if entry and entry.root and entry.root ~= "" then
			alive[#alive + 1] = entry
			paths[#paths + 1] = entry.root
			seen_norm[normalize_path(entry.root)] = true
		end
	end

	-- Preservar rutas fijadas de unidades temporalmente desmontadas (ej. G: o USB)
	for _, offline_p in ipairs(_G.YAZI_PINNED_OFFLINE) do
		local n = normalize_path(offline_p)
		if n ~= "" and not seen_norm[n] then
			paths[#paths + 1] = offline_p
			seen_norm[n] = true
		end
	end

	return alive, paths
end

local function persist_current_pinned(force)
	if _G.YAZI_PIN_RESTORING or _G.YAZI_PIN_REORDERING then
		return
	end
	local alive, paths = build_persisted_paths()
	if not alive then
		return
	end
	_G.YAZI_PINNED_TABS = alive

	local sig = table.concat(paths, "\n")
	if force or sig ~= _G.YAZI_PIN_LAST_SAVED_SIG then
		_G.YAZI_PIN_LAST_SAVED_SIG = sig
		write_saved_paths(paths)
	end
end

local function render_now()
	if ui and ui.render then
		ui.render()
	elseif ya and ya.render then
		ya.render()
	end
end

local function run_tab_swaps(delta)
	local steps = math.abs(delta or 0)
	if steps == 0 then return end
	local dir = (delta < 0) and -1 or 1
	for _ = 1, steps do
		ya.emit("tab_swap", { dir })
		ya.sleep(0.025)
	end
end

local toggle_active_sync = ya.sync(function()
	_G.YAZI_PINNED_TABS = _G.YAZI_PINNED_TABS or {}
	local tab = cx and cx.active
	local key = get_tab_key(tab)
	if key == nil then
		return nil, "", 0
	end
	local cwd = tab and tab.current and tab.current.cwd and tostring(tab.current.cwd) or ""
	local clean_cwd = to_clean_url_path(cwd)
	local idx, entry = find_pinned_entry(key)
	local now_pinned
	local label_name

	if idx and entry then
		label_name = basename_of(entry.root)
		remove_pinned_entry(key)
		now_pinned = false
	else
		if clean_cwd == "" then
			return nil, "", 0
		end
		set_pinned_entry(key, clean_cwd)
		label_name = basename_of(clean_cwd)
		now_pinned = true
	end

	local delta = compute_active_move_delta()
	if delta ~= 0 then
		_G.YAZI_PIN_REORDERING = true
	else
		persist_current_pinned(true)
	end
	render_now()
	return now_pinned, label_name, delta
end)

local begin_create_sync = ya.sync(function()
	local tab = cx and cx.active
	local cwd = tab and tab.current and tab.current.cwd and tostring(tab.current.cwd) or ""
	local total = (cx and cx.tabs) and #cx.tabs or 0
	local active_idx = (cx and cx.tabs and cx.tabs.idx) or total
	if APILAR_FIJADAS_IZQUIERDA then
		_G.YAZI_PIN_REORDERING = true
	end
	return to_clean_url_path(cwd), total, active_idx
end)

local finish_rebalance_sync = ya.sync(function(_, force_persist)
	_G.YAZI_PIN_REORDERING = false
	persist_current_pinned(force_persist == true)
	render_now()
end)

local get_active_move_delta_sync = ya.sync(function()
	return compute_active_move_delta()
end)

local is_active_pinned_sync = ya.sync(function()
	local tab = cx and cx.active
	local key = get_tab_key(tab)
	local _, entry = find_pinned_entry(key)
	if entry then
		return true, basename_of(entry.root)
	end
	local name = (tab and tab.name) or "pestaña"
	return false, name
end)

local get_active_pin_home_sync = ya.sync(function()
	local tab = cx and cx.active
	local key = get_tab_key(tab)
	local _, entry = find_pinned_entry(key)
	if not entry or not entry.root or entry.root == "" then
		return false, "", ""
	end
	local cwd = tab and tab.current and tab.current.cwd and tostring(tab.current.cwd) or ""
	return true, entry.root, to_clean_url_path(cwd)
end)

local get_startup_info_sync = ya.sync(function()
	if not cx or not cx.tabs or #cx.tabs == 0 then
		return 0, ""
	end
	local tab = cx.tabs[1]
	local cwd = tab and tab.current and tab.current.cwd and tostring(tab.current.cwd) or ""
	return #cx.tabs, to_clean_url_path(cwd)
end)

local get_tab_count_sync = ya.sync(function()
	return (cx and cx.tabs) and #cx.tabs or 0
end)

local mark_tab_index_pinned_sync = ya.sync(function(_, idx, root_path)
	if not cx or not cx.tabs or not cx.tabs[idx] then
		return
	end
	local key = get_tab_key(cx.tabs[idx])
	if key ~= nil then
		set_pinned_entry(key, root_path)
		render_now()
	end
end)

local mark_active_pinned_sync = ya.sync(function(_, root_path)
	local key = get_tab_key(cx and cx.active)
	if key ~= nil then
		set_pinned_entry(key, root_path)
		render_now()
	end
end)

local add_offline_pinned_sync = ya.sync(function(_, root_path)
	_G.YAZI_PINNED_OFFLINE = _G.YAZI_PINNED_OFFLINE or {}
	local clean = to_clean_url_path(root_path)
	if clean ~= "" then
		_G.YAZI_PINNED_OFFLINE[#_G.YAZI_PINNED_OFFLINE + 1] = clean
	end
end)

local finish_restore_sync = ya.sync(function()
	_G.YAZI_PIN_RESTORING = false
	_G.YAZI_PIN_REORDERING = false
	local alive, paths = build_persisted_paths()
	if alive and paths then
		_G.YAZI_PINNED_TABS = alive
		_G.YAZI_PIN_LAST_SAVED_SIG = table.concat(paths, "\n")
	end
	render_now()
end)

function M:setup()
	_G.YAZI_PINNED_TABS = _G.YAZI_PINNED_TABS or {}
	_G.YAZI_PINNED_OFFLINE = _G.YAZI_PINNED_OFFLINE or {}

	_G.YAZI_IS_TAB_PINNED = function(tab)
		return is_tab_pinned_raw(tab)
	end

	_G.YAZI_GET_PINNED_ROOT = function(tab)
		local key = get_tab_key(tab)
		local _, entry = find_pinned_entry(key)
		return entry and entry.root or nil
	end

	-- Impide subir con ← / h mas alla de la carpeta raiz fijada (estilo FreeCommander)
	_G.YAZI_CAN_LEAVE_ACTIVE_TAB = function()
		local tab = cx and cx.active
		local key = get_tab_key(tab)
		local _, entry = find_pinned_entry(key)
		if not entry or not entry.root then
			return true, nil
		end
		local cwd = tab and tab.current and tab.current.cwd and tostring(tab.current.cwd) or ""
		if normalize_path(cwd) == normalize_path(entry.root) then
			return false, entry.root
		end
		return true, nil
	end

	-- Sincroniza orden o cierre externo de pestanas y mantiene fijadas apiladas a la izquierda
	ps.sub("tab", function()
		if _G.YAZI_PIN_RESTORING or _G.YAZI_PIN_REORDERING then return end
		if _G.YAZI_PINNED_TABS and #_G.YAZI_PINNED_TABS > 0 then
			local delta = compute_active_move_delta()
			if delta ~= 0 then
				_G.YAZI_PIN_REORDERING = true
				ya.emit("plugin", { "pin-tabs", "rebalance", tostring(delta) })
				return
			end
			persist_current_pinned(false)
		end
	end)

	local saved = load_saved_paths()
	if #saved > 0 and not _G.YAZI_PIN_RESTORE_DISPATCHED then
		_G.YAZI_PIN_RESTORE_DISPATCHED = true
		_G.YAZI_PIN_RESTORING = true
		ya.emit("plugin", { "pin-tabs", "restore" })
	end
end

function M:entry(job)
	local action = (job and job.args and job.args[1]) or "toggle"

	if action == "toggle" then
		local now_pinned, name, delta = toggle_active_sync()
		if delta and delta ~= 0 then
			run_tab_swaps(delta)
			finish_rebalance_sync(true)
		end
		if now_pinned == true then
			ya.notify({
				title = "Pestaña fijada",
				content = string.format("Raíz fijada en '%s'. ←/h respeta este tope · Ctrl+Space vuelve aquí · t p desfija.", name),
				timeout = 3.0,
				level = "info",
			})
		elseif now_pinned == false then
			ya.notify({
				title = "Pestaña desfijada",
				content = string.format("'%s' liberada (navegación y cierre sin bloqueo)", name),
				timeout = 2.2,
				level = "info",
			})
		else
			ya.notify({
				title = "Pestañas fijadas",
				content = "No se pudo identificar la pestaña activa",
				timeout = 3,
				level = "error",
			})
		end
		return
	end

	if action == "create" then
		if not APILAR_FIJADAS_IZQUIERDA then
			ya.emit("tab_create", { current = true })
			return
		end
		local cwd, total, active_idx = begin_create_sync()
		if total > 0 and active_idx < total then
			ya.emit("tab_switch", { total - 1 })
			ya.sleep(0.03)
		end
		if cwd ~= "" then
			ya.emit("tab_create", { Url(cwd) })
		else
			ya.emit("tab_create", { current = true })
		end
		for _ = 1, 10 do
			ya.sleep(0.03)
			if get_tab_count_sync() > total then
				break
			end
		end
		finish_rebalance_sync(false)
		return
	end

	if action == "rebalance" then
		local delta = tonumber(job and job.args and job.args[2]) or 0
		if delta ~= 0 then
			run_tab_swaps(delta)
		end
		finish_rebalance_sync(false)
		return
	end

	if action == "home" then
		local pinned, root, cwd = get_active_pin_home_sync()
		if not pinned then
			ya.notify({
				title = "Pestaña no fijada",
				content = "Esta pestaña no está fijada (pulsa t p para fijar su carpeta raíz)",
				timeout = 2.0,
				level = "info",
			})
			return
		end

		local root_name = basename_of(root)
		if normalize_path(cwd) == normalize_path(root) then
			ya.notify({
				title = "Pestaña fijada",
				content = string.format("Ya estás en la raíz fijada: '%s'", root_name),
				timeout = 1.4,
				level = "info",
			})
			return
		end

		local cha = fs.cha(Url(root))
		if cha and cha.is_dir then
			ya.emit("cd", { Url(root) })
			ya.notify({
				title = "Pestaña fijada",
				content = string.format("Volviendo a la raíz fijada: '%s'", root_name),
				timeout = 1.5,
				level = "info",
			})
		else
			ya.notify({
				title = "Pestaña fijada",
				content = string.format("La carpeta fijada no está disponible: %s", root),
				timeout = 3.0,
				level = "warn",
			})
		end
		return
	end

	if action == "close" then
		local pinned, name = is_active_pinned_sync()
		if pinned then
			ya.notify({
				title = "Pestaña fijada",
				content = string.format("'%s' está fijada. Pulsa t p para desfijarla antes de cerrar.", name),
				timeout = 2.8,
				level = "warn",
			})
			return
		end
		ya.emit("close", {})
		return
	end

	if action == "restore" then
		ya.sleep(0.08)
		local saved = load_saved_paths()
		if #saved == 0 then
			finish_restore_sync()
			return
		end

		local tab_count, init_cwd = get_startup_info_sync()
		if tab_count == 0 then
			finish_restore_sync()
			return
		end

		local norm_init = normalize_path(init_cwd)
		local home = normalize_path(os.getenv("USERPROFILE") or os.getenv("HOME") or "")
		local init_was_pinned = false
		local created_any = false

		for _, raw_p in ipairs(saved) do
			local clean_p = to_clean_url_path(raw_p)
			local cha = fs.cha(Url(clean_p))
			if cha and cha.is_dir then
				if (not init_was_pinned) and normalize_path(clean_p) == norm_init then
					mark_tab_index_pinned_sync(1, clean_p)
					init_was_pinned = true
				else
					local before = get_tab_count_sync()
					ya.emit("tab_create", { Url(clean_p) })
					for _ = 1, 10 do
						ya.sleep(0.05)
						if get_tab_count_sync() > before then
							break
						end
					end
					mark_active_pinned_sync(clean_p)
					created_any = true
				end
			else
				add_offline_pinned_sync(clean_p)
			end
		end

		if created_any and (not init_was_pinned) and norm_init ~= "" and norm_init == home then
			ya.emit("tab_close", { 0 })
			ya.sleep(0.04)
			ya.emit("tab_switch", { 0 })
		elseif created_any and (not init_was_pinned) then
			ya.emit("tab_switch", { 0 })
			ya.sleep(0.04)
			if APILAR_FIJADAS_IZQUIERDA then
				local delta = get_active_move_delta_sync()
				if delta ~= 0 then
					run_tab_swaps(delta)
				end
			end
		end

		finish_restore_sync()
		return
	end
end

return M
