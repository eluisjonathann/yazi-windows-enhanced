--- @since 26.5.6
--- Selector interactivo "Abrir con..." basado en categorias desde programas-abrir.toml.
--- Solo aplica a archivos (bloquea carpetas para evitar aperturas erroneas).

local M = {}

local CONFIG_PATH = (os.getenv("YAZI_CONFIG_HOME") or ((os.getenv("APPDATA") or "") .. "\\yazi\\config")) .. "\\programas-abrir.toml"

local get_hovered_info = ya.sync(function()
	local h = cx and cx.active and cx.active.current and cx.active.current.hovered
	if not h then
		return nil
	end
	return {
		path = tostring(h.url),
		name = tostring(h.name or ""),
		is_dir = (h.cha and h.cha.is_dir) == true,
	}
end)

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

local function trim(s)
	return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function file_exists(path)
	local f = io.open(path, "rb")
	if f then
		f:close()
		return true
	end
	return false
end

local function expand_env_vars(s)
	return (tostring(s or ""):gsub("%%([%w_%(%)]+)%%", function(var)
		return os.getenv(var) or ("%" .. var .. "%")
	end))
end

local function parse_program_entry(raw)
	local label, target = raw:match("^(.-)%s*|%s*(.+)$")
	if not label then
		target = expand_env_vars(trim(raw))
		label = target:gsub("\\", "/"):match("([^/]+)$") or target
		label = label:gsub("%.[eE][xX][eE]$", "")
	else
		label = trim(label)
		target = expand_env_vars(trim(target))
	end
	return { label = label, target = target }
end

local function load_categories()
	local cats = {}
	local f = io.open(CONFIG_PATH, "r")
	if not f then
		return cats
	end
	local content = f:read("*a")
	f:close()

	local cur = nil
	local in_programs = false

	for line in content:gmatch("[^\r\n]+") do
		local t = trim(line)
		if t ~= "" and t:sub(1, 1) ~= "#" then
			local sec = t:match("^%[([%w_%-]+)%]$")
			if sec then
				cur = { name = sec, exts = {}, wildcard = false, programs = {} }
				cats[#cats + 1] = cur
				in_programs = false
			elseif cur then
				if in_programs then
					if t:sub(1, 1) == "]" then
						in_programs = false
					else
						local item = t:match('^"(.-)"') or t:match("^'(.-)'")
						if item and item ~= "" then
							cur.programs[#cur.programs + 1] = parse_program_entry(item)
						end
						if t:find("%]") then
							in_programs = false
						end
					end
				else
					local ext_str = t:match('^extensiones%s*=%s*"(.-)"') or t:match("^extensiones%s*=%s*'(.-)'")
					if ext_str then
						local clean_ext = ext_str:gsub("[%(%)]", "")
						for tok in clean_ext:gmatch("[^,]+") do
							local e = trim(tok):gsub("^%.", ""):lower()
							if e == "*" then
								cur.wildcard = true
							elseif e ~= "" then
								cur.exts[e] = true
							end
						end
					elseif t:match("^programas%s*=%s*%[") then
						in_programs = true
						local inline = t:match("^programas%s*=%s*%[(.*)%]")
						if inline then
							for item in inline:gmatch('"(.-)"') do
								if item ~= "" then
									cur.programs[#cur.programs + 1] = parse_program_entry(item)
								end
							end
							in_programs = false
						end
					end
				end
			end
		end
	end

	return cats
end

local function find_programs_for_ext(ext, cats)
	local matched_cat = nil
	local fallback_cat = nil

	for _, cat in ipairs(cats) do
		if ext ~= "" and cat.exts[ext] then
			matched_cat = cat
			break
		elseif cat.wildcard then
			fallback_cat = cat
		end
	end

	local chosen = matched_cat or fallback_cat
	local valid = {}
	if chosen then
		for _, prog in ipairs(chosen.programs) do
			if prog.target:sub(1, 9) == "terminal:" then
				valid[#valid + 1] = prog
			else
				local win_exe = prog.target:gsub("/", "\\")
				if file_exists(win_exe) then
					valid[#valid + 1] = { label = prog.label, target = win_exe }
				end
			end
		end
	end
	return valid, chosen and chosen.name or "general"
end

local function run_selector(title, subtitle, options)
	local cursor = 1
	local max_len = math.max(#title, #subtitle)
	for _, opt in ipairs(options) do
		local row_len = #(opt.key_hint or "") + #(opt.desc or "") + 6
		if row_len > max_len then max_len = row_len end
	end

	show_modal({
		active = true,
		icon = "󰏌",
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

local function resolve_terminal_path(win_path)
	if #win_path < 240 then
		return win_path
	end
	local output, _ = Command(get_clip_exe()):arg("short-path"):arg(win_path):output()
	if output and output.status and output.status.success then
		local res = trim(output.stdout or "")
		if res ~= "" then
			return res
		end
	end
	return win_path
end

local function launch_program(choice, file_path)
	local win_path = tostring(file_path):gsub("/", "\\")
	local exe = get_clip_exe()

	if choice.kind == "default" then
		ya.emit("shell", { string.format('"%s" open-file "%s"', exe, win_path), orphan = true })
		return
	end

	if choice.target:sub(1, 9) == "terminal:" then
		local bin = trim(choice.target:sub(10))
		local resolved = resolve_terminal_path(win_path)
		ya.emit("shell", { string.format('%s "%s"', bin, resolved), block = true })
		return
	end

	local win_exe = tostring(choice.target):gsub("/", "\\")
	ya.emit("shell", { string.format('"%s" open-file --app "%s" "%s"', exe, win_exe, win_path), orphan = true })
end

function M:entry()
	local info = get_hovered_info()
	if not info then
		return
	end

	if info.is_dir then
		ya.notify({
			title = "Abrir con",
			content = "Solo aplica a archivos (para carpetas usa Enter o 'o + k' para Explorador)",
			timeout = 2.5,
			level = "warn",
		})
		return
	end

	local ext = (info.name:match("%.([^%.]+)$") or ""):lower()
	local cats = load_categories()
	local programs, cat_name = find_programs_for_ext(ext, cats)

	local options = {
		{
			key_hint = "[1]",
			desc = "Aplicacion predeterminada (Windows)",
			keys = { "1" },
			value = { kind = "default", label = "Predeterminada" },
		},
	}

	for i, prog in ipairs(programs) do
		local num = i + 1
		local keys = (num <= 9) and { tostring(num) } or nil
		options[#options + 1] = {
			key_hint = "[" .. tostring(num) .. "]",
			desc = prog.label,
			keys = keys,
			value = { kind = "app", label = prog.label, target = prog.target },
		}
	end

	local subtitle = string.format("%s  (%s)", info.name, cat_name)
	local chosen = run_selector("ABRIR ARCHIVO CON", subtitle, options)
	if chosen then
		launch_program(chosen, info.path)
	end
end

return M
