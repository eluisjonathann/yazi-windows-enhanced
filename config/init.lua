require("full-info"):setup()
require("git"):setup({ order = 500 })
require("full-border"):setup()

local dir_stats = require("dir-stats")
dir_stats:setup()

require("auto-refresh"):setup({ throttle = 4 })

-- ==============================================================================
-- 1. SINCRONIZACION AUTOMATICA CON EL FLAVOR ACTIVO EN theme.toml
-- ==============================================================================
-- Lee el nombre del tema activo en theme.toml (ignorando lineas comentadas con #)
-- y extrae su paleta desde flavors/<tema>.yazi/flavor.toml para sincronizar
-- automaticamente yatline y eza-preview sin tocar init.lua.
local function strip_toml_comments(text)
	local lines = {}
	for line in text:gmatch("[^\r\n]+") do
		if not line:match("^%s*#") then
			lines[#lines + 1] = line
		end
	end
	return table.concat(lines, "\n")
end

local CONFIG_DIR = os.getenv("YAZI_CONFIG_HOME") or ((os.getenv("APPDATA") or "") .. "\\yazi\\config")

local function detect_windows_light_mode()
	if _G.YAZI_WINDOWS_IS_LIGHT ~= nil then
		return _G.YAZI_WINDOWS_IS_LIGHT
	end
	local is_light = false
	local p = io.popen('reg query "HKCU\\Software\\Microsoft\\Windows\\CurrentVersion\\Themes\\Personalize" /v AppsUseLightTheme 2>nul')
	if p then
		local out = p:read("*a") or ""
		p:close()
		if out:match("0x1") then
			is_light = true
		elseif out:match("0x0") then
			is_light = false
		end
	end
	_G.YAZI_WINDOWS_IS_LIGHT = is_light
	return is_light
end

local function load_active_flavor_palette()
	local is_light = detect_windows_light_mode()
	local flavor_name = is_light and "tokyo-hacker-light" or "cyber-matrix-dark"

	local tf = io.open(CONFIG_DIR .. "\\theme.toml", "r")
	if tf then
		local content = strip_toml_comments(tf:read("*a"))
		tf:close()
		local flavor_block = content:match("%[flavor%](.-)\n%[") or content:match("%[flavor%](.*)") or content
		local d = flavor_block:match('dark%s*=%s*"([^"]+)"')
		local l = flavor_block:match('light%s*=%s*"([^"]+)"')
		if is_light and l then
			flavor_name = l
		elseif d then
			flavor_name = d
		elseif l then
			flavor_name = l
		end
	end

	local palette = {
		flavor_name = flavor_name,
		normal_bg   = "green",
		normal_fg   = "black",
		select_bg   = "cyan",
		unset_bg    = "yellow",
		dir_fg      = "green",
	}

	local ff = io.open(CONFIG_DIR .. "\\flavors\\" .. flavor_name .. ".yazi\\flavor.toml", "r")
	if ff then
		local fcontent = strip_toml_comments(ff:read("*a"))
		ff:close()
		local n_fg, n_bg = fcontent:match('normal_main%s*=%s*{[^}]*fg%s*=%s*"([^"]+)"[^}]*bg%s*=%s*"([^"]+)"')
		if n_bg then
			palette.normal_bg = n_bg
			palette.normal_fg = n_fg or "black"
		end
		local s_bg = fcontent:match('select_main%s*=%s*{[^}]*bg%s*=%s*"([^"]+)"')
		if s_bg then palette.select_bg = s_bg end
		local u_bg = fcontent:match('unset_main%s*=%s*{[^}]*bg%s*=%s*"([^"]+)"')
		if u_bg then palette.unset_bg = u_bg end
		local d_fg = fcontent:match('url%s*=%s*"%*/"%s*,%s*fg%s*=%s*"([^"]+)"')
		if d_fg then palette.dir_fg = d_fg end
	end

	return palette
end

local pal = load_active_flavor_palette()

-- ==============================================================================
-- 2. COLORES BRILLANTES PARA ARBOL DE VISTA PREVIA (3ra COLUMNA)
-- ==============================================================================
-- Codigos ANSI brillantes (1;9x) para que la 3ra columna destaque mas luminosa
-- que el panel central, complementando la atenuacion (dim) de la 1ra columna.
local is_green_theme = (pal.dir_fg == "green" or pal.normal_bg == "green")
local eza_dir_code = is_green_theme and "1;92" or "1;94"
local eza_lnk_code = is_green_theme and "1;96" or "1;94"
local eza_doc_code = is_green_theme and "1;96" or "1;94"

require("eza-preview"):setup({
	eza_colors = string.format(
		"di=%s:ex=1;92:ln=%s:ic=1:xx=1;97:*.pdf=1;91:*.doc=%s:*.docx=%s:*.odt=%s:*.xls=1;92:*.xlsx=1;92:*.csv=1;92:*.tsv=1;92:*.ppt=1;91:*.pptx=1;91:*.md=1;97:*.txt=0:*.json=1;93:*.toml=%s:*.yaml=%s:*.yml=%s:*.py=1;92:*.lua=%s:*.rs=1;93:*.go=%s:*.ps1=1;92:*.cmd=1;92:*.bat=1;92:*.ahk=1;92:*.sh=1;92:*.zip=1;93:*.rar=1;93:*.7z=1;93:*.png=1;93:*.jpg=1;93:*.jpeg=1;93:*.webp=1;93:*.gif=1;93:*.mp4=1;95:*.mkv=1;95:*.mp3=1;95:*.flac=1;95:*.opus=1;95:*.lnk=%s",
		eza_dir_code, eza_lnk_code, eza_doc_code, eza_doc_code, eza_doc_code,
		eza_doc_code, eza_doc_code, eza_doc_code, eza_doc_code, eza_doc_code, eza_lnk_code
	)
})

-- ==============================================================================
-- 3. ORDENAMIENTO AUTOMATICO POR RUTA DESDE orden-carpetas.toml
-- ==============================================================================
local function expand_env_path(p)
	if not p then return "" end
	local s = tostring(p)
	local home = os.getenv("USERPROFILE") or os.getenv("HOME") or ""
	if s:sub(1, 1) == "~" and (s == "~" or s:sub(2, 2) == "/" or s:sub(2, 2) == "\\") then
		s = home .. s:sub(2)
	end
	s = s:gsub("%%([%w_]+)%%", function(var)
		return os.getenv(var) or ("%" .. var .. "%")
	end)
	return s
end

local function normalize_path_key(p)
	if not p then return "" end
	return expand_env_path(p):gsub("\\", "/"):gsub("/+$", ""):lower()
end

local function load_folder_sort_rules()
	local cfg = {
		default = { orden = "natural", reversa = false, carpetas_primero = true },
		folders = {},
	}
	local f = io.open(CONFIG_DIR .. "\\orden-carpetas.toml", "r")
	if not f then return cfg end
	local content = strip_toml_comments(f:read("*a"))
	f:close()

	local def_block = content:match("%[por_defecto%](.-)%[%[carpeta%]%]") or content:match("%[por_defecto%](.*)")
	if def_block then
		local o = def_block:match('orden%s*=%s*"([^"]+)"')
		local r = def_block:match('reversa%s*=%s*(%a+)')
		local d = def_block:match('carpetas_primero%s*=%s*(%a+)')
		if o then cfg.default.orden = o end
		if r then cfg.default.reversa = (r == "true") end
		if d then cfg.default.carpetas_primero = (d == "true") end
	end

	for block in content:gmatch("%[%[carpeta%]%]([^%[]*)") do
		local ruta = block:match('ruta%s*=%s*"([^"]+)"')
		if ruta then
			local o = block:match('orden%s*=%s*"([^"]+)"') or cfg.default.orden
			local r = block:match('reversa%s*=%s*(%a+)')
			local d = block:match('carpetas_primero%s*=%s*(%a+)')
			cfg.folders[normalize_path_key(ruta)] = {
				orden = o,
				reversa = (r ~= nil) and (r == "true") or cfg.default.reversa,
				carpetas_primero = (d ~= nil) and (d == "true") or cfg.default.carpetas_primero,
			}
		end
	end

	return cfg
end

local sort_rules = load_folder_sort_rules()

local function apply_folder_sort_rule()
	local cwd = cx and cx.active and cx.active.current and cx.active.current.cwd
	if not cwd then return end
	local key = normalize_path_key(tostring(cwd))
	local rule = sort_rules.folders[key] or sort_rules.default

	local pref = cx.active.pref
	if pref then
		local cur_sort = tostring(pref.sort_by or "")
		local cur_rev = (pref.sort_reverse == true)
		local cur_dir = (pref.sort_dir_first == true)
		if cur_sort ~= rule.orden or cur_rev ~= rule.reversa or cur_dir ~= rule.carpetas_primero then
			ya.emit("sort", {
				rule.orden,
				reverse = rule.reversa,
				dir_first = rule.carpetas_primero,
			})
		end
	end
end

ps.sub("cd", apply_folder_sort_rule)
ps.sub("tab", apply_folder_sort_rule)

-- ==============================================================================
-- 4. CONFIGURACION DE BARRA SUPERIOR E INFERIOR (YATLINE)
-- ==============================================================================
require("yatline"):setup({
	section_separator = { open = "", close = "" },
	part_separator = { open = "", close = "" },
	inverse_separator = { open = "", close = "" },
	show_background = false,

	style_a = {
		bg = pal.normal_bg,
		fg = (pal.normal_fg:sub(1, 1) == "#") and pal.normal_fg or "black",
		bg_mode = {
			normal = pal.normal_bg,
			select = pal.select_bg,
			un_set = pal.unset_bg,
		},
	},
	style_b = { bg = "brightblack", fg = "brightwhite" },
	style_c = { bg = "reset", fg = "brightwhite" },

	permissions_t_fg = "green",
	permissions_r_fg = "yellow",
	permissions_w_fg = "red",
	permissions_x_fg = "cyan",
	permissions_s_fg = "brightwhite",

	selected = { icon = "󰻭", fg = "yellow" },
	copied = { icon = "", fg = "green" },
	cut = { icon = "", fg = "red" },

	files = { icon = "", fg = pal.normal_bg },
	filtereds = { icon = "", fg = pal.select_bg },

	total = { icon = "󰮍", fg = "yellow" },
	success = { icon = "", fg = "green" },
	failed = { icon = "", fg = "red" },

	header_line = {
		left = {
			section_a = {
				{ type = "line", name = "tabs" },
			},
			section_b = {},
			section_c = {
				{ type = "coloreds", name = "string_based_component", params = { "search_query", pal.select_bg, { " " } } },
				{ type = "coloreds", name = "string_based_component", params = { "filter_query", pal.select_bg, { " " } } },
				{ type = "coloreds", name = "string_based_component", params = { "finder_query", pal.select_bg, { " " } } },
			},
		},
		right = {
			section_a = {
				{ type = "string", name = "date", params = { "%A, %d %B %Y" } },
			},
			section_b = {
				{ type = "string", name = "date", params = { "%H:%M" } },
			},
			section_c = {
				{ type = "coloreds", name = "sort_and_status" },
			},
		},
	},
	status_line = {
		left = {
			section_a = {
				{ type = "string", name = "tab_mode" },
			},
			section_b = {},
			section_c = {
				{ type = "string", name = "hovered_path" },
				{ type = "coloreds", name = "shared_count" },
			},
		},
		right = {
			section_a = {
				{ type = "string", name = "cursor_position" },
			},
			section_b = {
				{ type = "string", name = "cursor_percentage" },
			},
			section_c = {
				{ type = "string", name = "hovered_file_extension", params = { true } },
				{ type = "coloreds", name = "hovered_summary" },
				{ type = "coloreds", name = "permissions" },
			},
		},
	},
})

require("tab-colors"):setup()
require("pin-tabs"):setup()

-- ==============================================================================
-- 5. INDICADORES: METRICAS ABAJO JUNTO A "DIR" Y ORDEN/OCULTOS ARRIBA
-- ==============================================================================
local function format_bytes_quick(b)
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

if Yatline then
	-- Abajo a la derecha (contiguo a "dir"): métricas exclusivas del elemento seleccionado (hovered)
	function Yatline.coloreds.get:hovered_summary()
		local hovered = cx and cx.active and cx.active.current and cx.active.current.hovered
		if not hovered then return nil end

		local h_url = tostring(hovered.url)
		local h_clean = h_url:gsub("[/\\]+$", "")
		local cha = hovered.cha
		local is_dir = cha and cha.is_dir
		local is_lnk = (h_clean:sub(-4):lower() == ".lnk")

		local n_dirs = 0
		local n_files = 0
		local size_str = "0 B"
		local is_calculating = false
		local is_shallow = false

		if is_dir or is_lnk then
			local stats = dir_stats:get_stats(h_clean)
			if stats and stats.dirs ~= nil then
				n_dirs = stats.dirs or 0
				n_files = stats.files or 0
				size_str = stats.size or "0 B"
				is_shallow = (stats.shallow == true)
			else
				is_calculating = true
			end
		else
			local b = tonumber(cha and cha.len) or (hovered:size() or 0)
			size_str = format_bytes_quick(b)
			return {
				{ string.format("󰋊 %s", size_str), "yellow" },
			}
		end

		if is_calculating then
			return {
				{ " ...", pal.normal_bg },
				{ "   ...", pal.select_bg },
				{ "  󰋊 ...", "yellow" },
			}
		else
			local pfx = is_shallow and "~" or ""
			return {
				{ string.format(" %s%d", pfx, n_dirs), pal.normal_bg },
				{ string.format("   %s%d", pfx, n_files), pal.select_bg },
				{ string.format("  󰋊 %s%s", pfx, size_str), "yellow" },
			}
		end
	end

	-- Indicador de seleccion y portapapeles sincronizado entre instancias de Windows Terminal
	local shared_clip_cache = { ts = 0, mode = "none", count = 0 }
	_G.YAZI_CLEAR_SHARED_CLIP_CACHE = function()
		shared_clip_cache.ts = os.time()
		shared_clip_cache.mode = "none"
		shared_clip_cache.count = 0
	end
	local function read_shared_clip()
		local now = os.time()
		if (now - shared_clip_cache.ts) < 3 then
			return shared_clip_cache.mode, shared_clip_cache.count
		end
		shared_clip_cache.ts = now
		local tmp = os.getenv("TEMP")
		if not tmp then
			return "none", 0
		end
		local f = io.open(tmp .. "\\yazi_clip_shared.txt", "r")
		if not f then
			shared_clip_cache.mode, shared_clip_cache.count = "none", 0
			return "none", 0
		end
		local line = f:read("*l") or ""
		f:close()
		local m, c, fts = line:match("^(%a+)|(%d+)|(%d+)$")
		c = tonumber(c) or 0
		fts = tonumber(fts) or 0
		if not m or c <= 0 or (now - fts) > 1800 then
			shared_clip_cache.mode, shared_clip_cache.count = "none", 0
		else
			shared_clip_cache.mode, shared_clip_cache.count = m, c
		end
		return shared_clip_cache.mode, shared_clip_cache.count
	end

	function Yatline.coloreds.get:shared_count()
		local num_selected = #cx.active.selected
		local num_yanked = #cx.yanked
		local is_cut = cx.yanked.is_cut

		if num_yanked == 0 then
			local smode, scount = read_shared_clip()
			if scount > 0 and (smode == "copy" or smode == "cut") then
				num_yanked = scount
				is_cut = (smode == "cut")
			end
		end

		local ycfg = Yatline.config
		local yanked_fg = is_cut and ycfg.cut.fg or ycfg.copied.fg
		local yanked_icon = is_cut and ycfg.cut.icon or ycfg.copied.icon

		return {
			{ string.format("%s %d", ycfg.selected.icon, num_selected), ycfg.selected.fg },
			{ " ", yanked_fg },
			{ string.format("%s %d", yanked_icon, num_yanked), yanked_fg },
		}
	end

	-- Arriba a la derecha: modo de ordenamiento activo (natural ↑, fecha ↓) y alerta de ocultos (󰈈)
	function Yatline.coloreds.get:sort_and_status()
		local pref = cx and cx.active and cx.active.pref
		if not pref or not pref.sort_by then return nil end

		local sort_map = {
			natural      = "natural",
			alphabetical = "alfa",
			mtime        = "fecha",
			btime        = "creado",
			size         = "tamaño",
			extension    = "ext",
			random       = "azar",
		}
		local s_name = sort_map[tostring(pref.sort_by)] or tostring(pref.sort_by)
		local arrow = pref.sort_reverse and "↓" or "↑"
		local res = {
			{ string.format("󰒺 %s %s", s_name, arrow), pal.select_bg },
		}

		if not pref.show_hidden then
			local cwd_obj = cx and cx.active and cx.active.current and cx.active.current.cwd
			local cwd = cwd_obj and tostring(cwd_obj) or nil
			if cwd and dir_stats:has_cwd_hidden(cwd) then
				table.insert(res, { "  󰈈", "red" })
			end
		end

		return res
	end
end

-- ==============================================================================
-- 5B. VENTANA MODAL INTERACTIVA REUTILIZABLE (CONFLICTOS, ABRIR CON, TEMAS)
-- ==============================================================================
if Modal and Modal.redraw then
	local orig_modal_redraw = Modal.redraw
	local sel_fg = (pal.normal_fg and pal.normal_fg:sub(1, 1) == "#") and pal.normal_fg or "black"

	Modal.redraw = function(self)
		local widgets = orig_modal_redraw(self) or {}
		local m = _G.YAZI_CONFLICT_MODAL
		if m and m.active and self._area and self._area.w > 36 and self._area.h > 10 then
			local total_opts = #m.options
			local box_w = math.min(self._area.w - 4, math.max(58, (m.max_len or 52) + 10))
			local box_h = math.min(self._area.h - 2, total_opts + 7)
			local box_x = math.max(0, math.floor((self._area.w - box_w) / 2))
			local box_y = math.max(0, math.floor((self._area.h - box_h) / 2))

			local box_area = ui.Rect({ x = box_x, y = box_y, w = box_w, h = box_h })
			local inner_area = box_area:pad(ui.Pad(1, 2, 1, 2))
			local max_visible = math.max(1, box_h - 7)
			local cur = m.cursor or 1
			local start_idx = 1
			if total_opts > max_visible then
				start_idx = math.max(1, math.min(cur - math.floor(max_visible / 2), total_opts - max_visible + 1))
			end
			local end_idx = math.min(total_opts, start_idx + max_visible - 1)

			local icon = m.icon or "󰀦"
			local lines = {
				ui.Line({
					ui.Span(" " .. icon .. "  " .. (m.title or "SELECTOR") .. " "):style(ui.Style():fg(pal.normal_bg):bold()),
				}):align(ui.Align.CENTER),
				ui.Line({
					ui.Span(m.subtitle or ""):style(ui.Style():bold()),
				}):align(ui.Align.CENTER),
				ui.Line(""),
			}

			for idx = start_idx, end_idx do
				local opt = m.options[idx]
				local is_sel = (idx == cur)
				if is_sel then
					local label = string.format(" ▸ %s  %s ", opt.key_hint or "", opt.desc or "")
					table.insert(lines, ui.Line({
						ui.Span(label):style(ui.Style():fg(sel_fg):bg(pal.normal_bg):bold()),
					}))
				else
					table.insert(lines, ui.Line({
						ui.Span("   " .. (opt.key_hint or "") .. "  "):style(ui.Style():fg(pal.select_bg):bold()),
						ui.Span(opt.desc or ""),
					}))
				end
			end

			table.insert(lines, ui.Line(""))
			table.insert(lines, ui.Line({
				ui.Span("↑/↓ o j/k: Mover  ·  1-9/Enter: Confirmar  ·  Esc: Cancelar"):style(ui.Style():dim()),
			}):align(ui.Align.CENTER))

			table.insert(widgets, ui.Clear(box_area))
			table.insert(widgets, ui.Border(ui.Edge.ALL):area(box_area):type(ui.Border.ROUNDED):style(ui.Style():fg(pal.normal_bg):bold()))
			table.insert(widgets, ui.Text(lines):area(inner_area))
		end

		local cm = _G.YAZI_CREATE_MODAL
		if cm and cm.active and self._area and self._area.w > 44 and self._area.h > 12 then
			local box_w = math.min(self._area.w - 4, 64)
			local box_h = 5
			local input_y = math.floor((self._area.h - 3) / 2)
			local box_x = math.max(0, math.floor((self._area.w - box_w) / 2))
			local box_y = math.min(self._area.h - box_h, input_y + 3)

			local box_area = ui.Rect({ x = box_x, y = box_y, w = box_w, h = box_h })
			local inner_area = box_area:pad(ui.Pad(1, 2, 1, 2))
			local border_color = cm.empty and pal.normal_bg or (cm.is_dir and pal.normal_bg or pal.select_bg)

			local lines = {}
			if cm.empty then
				table.insert(lines, ui.Line({
					ui.Span(" 󰝰 CARPETA "):style(ui.Style():fg(sel_fg):bg(pal.normal_bg):bold()),
					ui.Span(" sin extensión o /   "),
					ui.Span("  ARCHIVO "):style(ui.Style():fg(sel_fg):bg(pal.select_bg):bold()),
					ui.Span(" con .ext"),
				}):align(ui.Align.CENTER))
				table.insert(lines, ui.Line(""))
				table.insert(lines, ui.Line({
					ui.Span("Ej: informes · notas.md · 2026/borrador.txt   ·   Esc: Cancelar"):style(ui.Style():dim()),
				}):align(ui.Align.CENTER))
			else
				local badge_text = cm.is_dir
					and (cm.has_nested and " 󰝰 CARPETAS ANIDADAS " or " 󰝰 SE CREARÁ COMO CARPETA ")
					or (cm.has_nested and "  ARCHIVO (+ SUBCARPETAS) " or "  SE CREARÁ COMO ARCHIVO ")
				local badge_bg = cm.is_dir and pal.normal_bg or pal.select_bg

				local preview_target = cm.clean or cm.item_name or ""
				local max_prev = math.max(12, box_w - 14)
				if #preview_target > max_prev then
					preview_target = "..." .. preview_target:sub(-max_prev + 3)
				end

				table.insert(lines, ui.Line({
					ui.Span(badge_text):style(ui.Style():fg(sel_fg):bg(badge_bg):bold()),
				}):align(ui.Align.CENTER))
				table.insert(lines, ui.Line({
					ui.Span("Destino: "):style(ui.Style():dim()),
					ui.Span(preview_target):style(ui.Style():fg(badge_bg):bold()),
				}):align(ui.Align.CENTER))
				table.insert(lines, ui.Line({
					ui.Span("Enter: Crear ahora  ·  Añade / al final para forzar carpeta  ·  Esc: Cancelar"):style(ui.Style():dim()),
				}):align(ui.Align.CENTER))
			end

			table.insert(widgets, ui.Clear(box_area))
			table.insert(widgets, ui.Border(ui.Edge.ALL):area(box_area):type(ui.Border.ROUNDED):style(ui.Style():fg(border_color):bold()))
			table.insert(widgets, ui.Text(lines):area(inner_area))
		end
		return widgets
	end
end

-- ==============================================================================
-- 6. JERARQUIA VISUAL Y TABULACION SUTIL DE ARCHIVOS SUELTOS
-- ==============================================================================
-- Inserta una tabulacion sutil de 2 espacios antes del icono y nombre de archivos
-- regulares (no carpetas), destacando la jerarquia frente a los directorios al ras.
if Entity and Entity.children_add then
	Entity:children_add(function(self)
		if self._file and self._file.cha and not self._file.cha.is_dir then
			return "  "
		end
		return ""
	end, 1500)
end

-- ==============================================================================
-- 7. FORMATO DE FECHA EN LINEMODE (MTIME / BTIME): DD/MM/AAAA HH:MM
-- ==============================================================================
-- Sobrescribe el formato por defecto de Yazi (%m/%d %H:%M sin ano en el ano actual)
-- para mostrar siempre dia/mes/ano y hora al ordenar o mostrar por fecha.
if Linemode then
	local function format_linemode_date(raw_time)
		local time = math.floor(raw_time or 0)
		if time <= 0 then
			return ""
		end
		local ok, formatted = pcall(os.date, "%d/%m/%Y %H:%M", time)
		return (ok and type(formatted) == "string") and formatted or ""
	end

	function Linemode:mtime()
		local cha = self._file and self._file.cha
		return format_linemode_date(cha and cha.mtime)
	end

	function Linemode:btime()
		local cha = self._file and self._file.cha
		return format_linemode_date(cha and cha.btime)
	end
end

require("duckdb"):setup()
require("projects"):setup({
	save = {
		method = "lua"
	}
})

-- Registro de instancia activa para control remoto (Obsidian, scripts, etc.)
pcall(function()
	local tmp = os.getenv("TEMP")
	if tmp then
		local f = io.open(tmp .. "\\yazi_current_instance.id", "w")
		if f then
			local instId = "1"
			if ya and ya.id then
				instId = tostring(ya.id("app") or ya.id() or "1")
			end
			f:write(instId)
			f:close()
		end
	end
end)
