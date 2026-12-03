--- @since 26.5.6
--- Selector interactivo de temas (flavors) sincronizado bidireccionalmente con
--- theme.toml y el modo Claro/Oscuro actual de Windows 11.

local M = {}

local CONFIG_DIR = os.getenv("YAZI_CONFIG_HOME") or ((os.getenv("APPDATA") or "") .. "\\yazi\\config")
local THEME_PATH = CONFIG_DIR .. "\\theme.toml"
local FLAVORS_DIR = CONFIG_DIR .. "\\flavors"

local show_modal = ya.sync(function(_, modal_data)
	_G.YAZI_CONFLICT_MODAL = modal_data
	if ui and ui.render then ui.render() else ya.render() end
end)

local move_modal = ya.sync(function(_, delta)
	local m = _G.YAZI_CONFLICT_MODAL
	if not m or not m.options or #m.options == 0 then
		return 1
	end
	m.cursor = ((m.cursor - 1 + delta) % #m.options) + 1
	if ui and ui.render then ui.render() else ya.render() end
	return m.cursor
end)

local close_modal = ya.sync(function()
	if _G.YAZI_CONFLICT_MODAL then
		_G.YAZI_CONFLICT_MODAL = nil
		if ui and ui.render then ui.render() else ya.render() end
	end
end)

local function detect_windows_light_mode()
	local is_light = false
	local child = Command("reg")
		:arg("query")
		:arg("HKCU\\Software\\Microsoft\\Windows\\CurrentVersion\\Themes\\Personalize")
		:arg("/v")
		:arg("AppsUseLightTheme")
		:stdout(Command.PIPED)
		:stderr(Command.NULL)
		:spawn()
	if child then
		local out = child:wait_with_output()
		if out and out.stdout then
			if out.stdout:match("0x1") then
				is_light = true
			elseif out.stdout:match("0x0") then
				is_light = false
			end
		end
	end
	return is_light
end

local function read_active_flavor()
	local f = io.open(THEME_PATH, "r")
	if not f then
		return "", ""
	end
	local content = f:read("*a")
	f:close()

	local active_dark, active_light = "", ""
	local in_flavor = false
	for line in content:gmatch("[^\r\n]+") do
		local t = line:match("^%s*(.-)%s*$")
		if t ~= "" and t:sub(1, 1) ~= "#" then
			if t:match("^%[flavor%]") then
				in_flavor = true
			elseif t:match("^%[") then
				in_flavor = false
			elseif in_flavor then
				local d = t:match('^dark%s*=%s*"([^"]+)"')
				local l = t:match('^light%s*=%s*"([^"]+)"')
				if d then active_dark = d end
				if l then active_light = l end
			end
		end
	end
	return active_dark, active_light
end

local function write_active_flavor(dark_name, light_name)
	local f = io.open(THEME_PATH, "rb")
	if not f then
		return false, "No se encontro theme.toml"
	end
	local content = f:read("*a")
	f:close()

	local lines = {}
	local in_flavor = false
	local wrote_dark = false
	local wrote_light = false

	for line in (content .. "\n"):gmatch("(.-)\r?\n") do
		local t = line:match("^%s*(.-)%s*$")
		if t:sub(1, 1) ~= "#" and t:match("^%[flavor%]") then
			in_flavor = true
			lines[#lines + 1] = line
		elseif t:sub(1, 1) ~= "#" and t:match("^%[") then
			if in_flavor then
				if not wrote_dark then
					lines[#lines + 1] = 'dark = "' .. dark_name .. '"'
					wrote_dark = true
				end
				if not wrote_light then
					lines[#lines + 1] = 'light = "' .. light_name .. '"'
					wrote_light = true
				end
			end
			in_flavor = false
			lines[#lines + 1] = line
		elseif in_flavor and t:sub(1, 1) ~= "#" and t:match("^dark%s*=") then
			lines[#lines + 1] = 'dark = "' .. dark_name .. '"'
			wrote_dark = true
		elseif in_flavor and t:sub(1, 1) ~= "#" and t:match("^light%s*=") then
			lines[#lines + 1] = 'light = "' .. light_name .. '"'
			wrote_light = true
		else
			lines[#lines + 1] = line
		end
	end

	if #lines > 0 and lines[#lines] == "" then
		table.remove(lines, #lines)
	end

	local out = table.concat(lines, "\n") .. "\n"
	local wf, err = io.open(THEME_PATH, "wb")
	if not wf then
		return false, tostring(err)
	end
	wf:write(out)
	wf:close()
	return true, nil
end

local function discover_themes()
	local entries, err = fs.read_dir(Url(FLAVORS_DIR:gsub("\\", "/")), {})
	if not entries then
		return {}, err
	end

	local names = {}
	local has_name = {}
	for _, item in ipairs(entries) do
		local n = tostring(item.name or "")
		local base = n:match("^(.+)%.yazi$")
		if base and base ~= "" then
			names[#names + 1] = base
			has_name[base] = true
		end
	end
	table.sort(names)

	local all = {}

	-- 1. Pares adaptativos completos (actualizan dark + light juntos)
	for _, name in ipairs(names) do
		local root = name:match("^(.+)%-dark$")
		if root and has_name[root .. "-light"] then
			all[#all + 1] = {
				kind = "pair",
				label = root .. "  (par completo: dark + light)",
				dark = root .. "-dark",
				light = root .. "-light",
			}
		end
	end

	-- 2. Todos los temas individuales (actualizan SOLO el modo actual de Windows: claro u oscuro)
	for _, name in ipairs(names) do
		all[#all + 1] = {
			kind = "single",
			label = name,
			name = name,
		}
	end

	return all, nil
end

local function run_selector(title, subtitle, options, default_cursor)
	local cursor = default_cursor or 1
	local max_len = math.max(#title, #subtitle)
	for _, opt in ipairs(options) do
		local row_len = #(opt.key_hint or "") + #(opt.desc or "") + 6
		if row_len > max_len then max_len = row_len end
	end

	show_modal({
		active = true,
		icon = "",
		title = title,
		subtitle = subtitle,
		options = options,
		cursor = cursor,
		max_len = max_len,
	})

	local cands = {
		{ on = "<Down>",    act = "down" },
		{ on = "j",         act = "down" },
		{ on = "<Tab>",     act = "down" },
		{ on = "<Up>",      act = "up" },
		{ on = "k",         act = "up" },
		{ on = "<BackTab>", act = "up" },
		{ on = "<Enter>",   act = "confirm" },
		{ on = "<Space>",   act = "confirm" },
		{ on = "l",         act = "confirm" },
		{ on = "<Right>",   act = "confirm" },
		{ on = "q",         act = "cancel" },
	}

	for idx, opt in ipairs(options) do
		if opt.keys then
			for _, k in ipairs(opt.keys) do
				cands[#cands + 1] = { on = k, act = "pick", idx = idx }
			end
		end
	end

	while true do
		local picked = ya.which({ cands = cands, silent = true })
		if not picked then
			close_modal()
			return nil
		end
		local cand = cands[picked]
		if cand.act == "down" then
			cursor = move_modal(1)
		elseif cand.act == "up" then
			cursor = move_modal(-1)
		elseif cand.act == "confirm" then
			close_modal()
			return options[cursor] and options[cursor].value or nil
		elseif cand.act == "pick" and cand.idx and options[cand.idx] then
			close_modal()
			return options[cand.idx].value
		elseif cand.act == "cancel" then
			close_modal()
			return nil
		end
	end
end

function M:entry()
	local themes, err = discover_themes()
	if not themes or #themes == 0 then
		ya.notify({
			title = "Selector de Temas",
			content = "No se encontraron temas en flavors/: " .. tostring(err or ""),
			timeout = 3,
			level = "error",
		})
		return
	end

	local is_light = detect_windows_light_mode()
	local cur_dark, cur_light = read_active_flavor()
	local current_slot_val = is_light and cur_light or cur_dark
	local mode_label = is_light and "CLARO (light)" or "OSCURO (dark)"

	local options = {}
	local active_cursor = 1

	for i, th in ipairs(themes) do
		local is_active = false
		if th.kind == "pair" then
			is_active = (th.dark == cur_dark and th.light == cur_light)
		else
			is_active = (th.name == current_slot_val)
		end
		if is_active and active_cursor == 1 then
			active_cursor = i
		end
		local suffix = is_active and "  [ACTIVO]" or ""
		local hint = (i <= 9) and ("[" .. tostring(i) .. "]") or "[-]"
		local keys = (i <= 9) and { tostring(i) } or nil
		options[#options + 1] = {
			key_hint = hint,
			desc = th.label .. suffix,
			keys = keys,
			value = th,
		}
	end

	local subtitle = string.format("Windows: %s  |  dark=%s  |  light=%s", mode_label, cur_dark, cur_light)
	local chosen = run_selector("SELECTOR DE TEMAS (theme.toml)", subtitle, options, active_cursor)
	if not chosen then
		return
	end

	local new_dark = cur_dark
	local new_light = cur_light
	local summary_msg

	if chosen.kind == "pair" then
		new_dark = chosen.dark
		new_light = chosen.light
		summary_msg = string.format("Par actualizado: dark=%s, light=%s", new_dark, new_light)
	else
		if is_light then
			new_light = chosen.name
			summary_msg = string.format("Modo CLARO actualizado: light=%s (dark=%s conservado)", new_light, new_dark)
		else
			new_dark = chosen.name
			summary_msg = string.format("Modo OSCURO actualizado: dark=%s (light=%s conservado)", new_dark, new_light)
		end
	end

	local ok, werr = write_active_flavor(new_dark, new_light)
	if ok then
		ya.notify({
			title = "Selector de Temas",
			content = summary_msg .. ". Reinicia Yazi para aplicarlo.",
			timeout = 4.0,
			level = "info",
		})
	else
		ya.notify({
			title = "Selector de Temas",
			content = "Error al guardar theme.toml: " .. tostring(werr),
			timeout = 4,
			level = "error",
		})
	end
end

return M
