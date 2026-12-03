--- @sync entry
--- @since 25.12.29
--- Colores personalizados para pestanas de Yatline y carpetas madre exactas
--- desde colores-pestanas.toml (modo por rutas o modo degradado fijo 1..9).

local M = {}

local DEFAULT_CONFIG_DIR = os.getenv("YAZI_CONFIG_HOME") or ((os.getenv("APPDATA") or "") .. "\\yazi\\config")

local DEFAULT_GRADIENT = {
	"#00c853",
	"#00e676",
	"#76ff03",
	"#c6ff00",
	"#fff000",
	"#ffc400",
	"#ff9100",
	"#ff3d00",
	"#ff0000",
}

local ANSI_TO_HEX = {
	blue = "#0055ff",
	lightblue = "#38bdf8",
	green = "#00ff33",
	lightgreen = "#4ade80",
	cyan = "#00f0ff",
	lightcyan = "#22d3ee",
	magenta = "#d500ff",
	lightmagenta = "#e879f9",
	yellow = "#fff000",
	lightyellow = "#fde047",
	red = "#ff0000",
	lightred = "#f87171",
	white = "#ffffff",
	brightwhite = "#ffffff",
	black = "#1e293b",
	brightblack = "#475569",
}

local function trim(s)
	return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function expand_and_normalize(path)
	if not path or path == "" then
		return ""
	end
	local s = tostring(path)
	if s:sub(1, 1) == "~" then
		local home = os.getenv("USERPROFILE") or os.getenv("HOME") or ""
		if home ~= "" and (s == "~" or s:sub(2, 2) == "/" or s:sub(2, 2) == "\\") then
			s = home .. s:sub(2)
		end
	end
	s = s:gsub("%%([%w_]+)%%", function(var)
		return os.getenv(var) or ("%" .. var .. "%")
	end)
	s = s:gsub("\\", "/"):gsub("/+$", ""):lower()
	return s
end

-- ==============================================================================
-- UTILIDADES DE COLOR HEX (#rrggbb)
-- ==============================================================================
local function parse_hex(color)
	if type(color) ~= "string" then
		return nil
	end
	local mapped = ANSI_TO_HEX[color:lower()] or color
	local r, g, b = mapped:match("^#(%x%x)(%x%x)(%x%x)$")
	if not r then
		return nil
	end
	return tonumber(r, 16), tonumber(g, 16), tonumber(b, 16)
end

local function clamp_byte(n)
	n = math.floor(n + 0.5)
	if n < 0 then return 0 end
	if n > 255 then return 255 end
	return n
end

local function to_hex(r, g, b)
	return string.format("#%02x%02x%02x", clamp_byte(r), clamp_byte(g), clamp_byte(b))
end

local function auto_contrast_fg(hex_bg)
	local r, g, b = parse_hex(hex_bg)
	if not r then
		return "#ffffff"
	end
	local lum = (0.2126 * r + 0.7152 * g + 0.0722 * b) / 255
	return (lum > 0.56) and "#000000" or "#ffffff"
end

local function complementary_pin_colors(color_base, use_neutral)
	if use_neutral then
		return "#0b0f19", "#ffffff"
	end
	local r, g, b = parse_hex(color_base)
	if not r then
		return "#0b0f19", "#ffffff"
	end
	local chroma = math.max(r, g, b) - math.min(r, g, b)
	local pin_bg
	if chroma < 45 then
		pin_bg = "#ff1744"
	else
		pin_bg = to_hex(255 - r, 255 - g, 255 - b)
	end
	return pin_bg, auto_contrast_fg(pin_bg)
end

local function resolve_pinned_dot_fg(bg_color, preferred_fg)
	local r, g, b = parse_hex(bg_color)
	if r and r > 110 and g < 60 and b < 70 then
		return "#ffffff"
	end
	return preferred_fg or "#ff1744"
end

local function derive_inactive_bg(hex_base, dim_ratio)
	dim_ratio = tonumber(dim_ratio) or 0.0
	if dim_ratio <= 0.001 then
		return hex_base
	end
	local r, g, b = parse_hex(hex_base)
	if not r then
		return hex_base
	end
	if dim_ratio > 0.70 then dim_ratio = 0.70 end
	local factor = 1.0 - dim_ratio
	return to_hex(r * factor, g * factor, b * factor)
end

local function utf8_char_count(s)
	if not s then return 0 end
	if utf8 and utf8.len then
		local n = utf8.len(s)
		if n then return n end
	end
	local _, count = s:gsub("[^\128-\191]", "")
	return count
end

local function format_tab_text(raw_text, target_width, symmetric)
	if target_width <= 0 then
		return ""
	end
	local truncated = ui.truncate(raw_text, { max = target_width })
	if not symmetric then
		return truncated
	end
	local cur_len = utf8_char_count(truncated)
	if cur_len < target_width then
		return truncated .. string.rep(" ", target_width - cur_len)
	end
	return truncated
end

-- ==============================================================================
-- PARSER TOML LIGERO PARA colores-pestanas.toml
-- ==============================================================================
local function parse_kv(line)
	local key, val = line:match("^([%w_]+)%s*=%s*(.+)$")
	if not key then
		return nil, nil
	end
	val = trim(val)
	local str_val = val:match('^"(.-)"%s*#?.*$') or val:match("^'(.-)'%s*#?.*$")
	if str_val ~= nil then
		return key, str_val
	end
	local bare = val:match("^([^#%s]+)")
	if bare == "true" then
		return key, true
	elseif bare == "false" then
		return key, false
	end
	local num = tonumber(bare)
	if num ~= nil then
		return key, num
	end
	return key, bare
end

local function load_config(config_path)
	local cfg = {
		modos = {
			por_rutas = true,
			por_degradado_pestanas = false,
		},
		general = {
			respetar_modo = true,
			subcarpetas = true,
			atenuacion_inactiva = 0.52,
			letra_pestanas = nil,
			letra_activa_oscuro = "#000000",
			letra_activa_claro = "#ffffff",
			letra_inactiva_oscuro = "#e2e8f0",
			letra_inactiva_claro = "#ffffff",
			ancho_simetrico = true,
			ancho_pestana = 12,
			subrayar_activa = false,
			pin_numero_activa = false,
			pin_numero_neutro = true,
			indicador_activa = "",
			icono_fijada = "•",
			color_fijada = "#ff1744",
			colorear_carpetas_madre = false,
			atenuar_columna_padre = false,
		},
		degradado = {},
		rules = {},
		exact_rules = {},
		exact_names = {},
	}

	for i, c in ipairs(DEFAULT_GRADIENT) do
		cfg.degradado[i] = c
	end

	local f = io.open(config_path, "r")
	if not f then
		return cfg
	end
	local raw = f:read("*a")
	f:close()

	local section = nil
	local current_rule = nil

	local function flush_rule()
		if current_rule and current_rule.ruta and current_rule.ruta ~= "" then
			local key = expand_and_normalize(current_rule.ruta)
			local base_color = current_rule.color or current_rule.bg
			if key ~= "" and base_color and base_color ~= "" then
				local rule = {
					key = key,
					color = base_color,
					fg = current_rule.fg,
					inactivo_bg = current_rule.inactivo_bg,
					inactivo_fg = current_rule.inactivo_fg,
					_custom_inact_bg = (current_rule.inactivo_bg ~= nil),
					icono = current_rule.icono,
					subcarpetas = (current_rule.subcarpetas ~= nil) and current_rule.subcarpetas or cfg.general.subcarpetas,
				}
				cfg.rules[#cfg.rules + 1] = rule
				cfg.exact_rules[key] = rule
				local basename = key:match("([^/]+)$")
				if basename and basename ~= "" then
					cfg.exact_names[basename] = true
				end
			end
		end
		current_rule = nil
	end

	for line in raw:gmatch("[^\r\n]+") do
		local t = trim(line)
		if t ~= "" and t:sub(1, 1) ~= "#" then
			if t:match("^%[modos%]") then
				flush_rule()
				section = "modos"
			elseif t:match("^%[general%]") then
				flush_rule()
				section = "general"
			elseif t:match("^%[degradado%]") then
				flush_rule()
				section = "degradado"
			elseif t:match("^%[%[ruta%]%]") then
				flush_rule()
				section = "ruta"
				current_rule = {}
			elseif t:match("^%[") then
				flush_rule()
				section = nil
			else
				local k, v = parse_kv(t)
				if k ~= nil then
					if section == "modos" then
						if k == "por_rutas" and type(v) == "boolean" then
							cfg.modos.por_rutas = v
						elseif k == "por_degradado_pestanas" and type(v) == "boolean" then
							cfg.modos.por_degradado_pestanas = v
						end
					elseif section == "general" then
						if k == "respetar_modo" and type(v) == "boolean" then
							cfg.general.respetar_modo = v
						elseif k == "subcarpetas" and type(v) == "boolean" then
							cfg.general.subcarpetas = v
						elseif k == "atenuacion_inactiva" and type(v) == "number" then
							cfg.general.atenuacion_inactiva = v
						elseif k == "letra_pestanas" and type(v) == "string" and v ~= "" then
							cfg.general.letra_pestanas = v
						elseif k == "letra_activa_oscuro" and type(v) == "string" and v ~= "" then
							cfg.general.letra_activa_oscuro = v
						elseif k == "letra_activa_claro" and type(v) == "string" and v ~= "" then
							cfg.general.letra_activa_claro = v
						elseif k == "letra_inactiva_oscuro" and type(v) == "string" and v ~= "" then
							cfg.general.letra_inactiva_oscuro = v
						elseif k == "letra_inactiva_claro" and type(v) == "string" and v ~= "" then
							cfg.general.letra_inactiva_claro = v
						elseif k == "ancho_simetrico" and type(v) == "boolean" then
							cfg.general.ancho_simetrico = v
						elseif k == "ancho_pestana" and type(v) == "number" and v >= 6 then
							cfg.general.ancho_pestana = math.floor(v)
						elseif k == "subrayar_activa" and type(v) == "boolean" then
							cfg.general.subrayar_activa = v
						elseif k == "pin_numero_activa" and type(v) == "boolean" then
							cfg.general.pin_numero_activa = v
						elseif k == "pin_numero_neutro" and type(v) == "boolean" then
							cfg.general.pin_numero_neutro = v
						elseif k == "indicador_activa" and type(v) == "string" then
							cfg.general.indicador_activa = v
						elseif k == "icono_fijada" and type(v) == "string" then
							cfg.general.icono_fijada = v
						elseif k == "color_fijada" and type(v) == "string" and v ~= "" then
							cfg.general.color_fijada = v
						elseif k == "colorear_carpetas_madre" and type(v) == "boolean" then
							cfg.general.colorear_carpetas_madre = v
						elseif k == "atenuar_columna_padre" and type(v) == "boolean" then
							cfg.general.atenuar_columna_padre = v
						end
					elseif section == "degradado" then
						local idx = tonumber(k:match("^p(%d+)$"))
						if idx and idx >= 1 and idx <= 9 and type(v) == "string" and v ~= "" then
							cfg.degradado[idx] = v
						end
					elseif section == "ruta" and current_rule then
						current_rule[k] = v
					end
				end
			end
		end
	end
	flush_rule()

	for _, rule in ipairs(cfg.rules) do
		if not rule._custom_inact_bg then
			rule.inactivo_bg = derive_inactive_bg(rule.color, cfg.general.atenuacion_inactiva)
		end
	end

	return cfg
end

local function match_rule(cwd_key, rules)
	if cwd_key == "" then
		return nil
	end
	local best = nil
	local best_len = -1

	for _, rule in ipairs(rules) do
		local k = rule.key
		local matched = false
		if cwd_key == k then
			matched = true
		elseif rule.subcarpetas then
			if cwd_key:sub(1, #k + 1) == k .. "/" then
				matched = true
			end
		end

		if matched and #k > best_len then
			best = rule
			best_len = #k
		end
	end

	return best
end

local function apply_style(span, style)
	if not style then
		return span
	end
	if style.fg and style.fg ~= "" then
		span:fg(style.fg)
	end
	if style.bg and style.bg ~= "" then
		span:bg(style.bg)
	end
	if style.bold then
		span:bold()
	end
	if style.underline then
		span:underline()
	end
	return span
end

local function get_mode_bg(mode, style_a)
	if mode and mode.is_select then
		return style_a.bg_mode.select
	elseif mode and mode.is_unset then
		return style_a.bg_mode.un_set
	else
		return style_a.bg_mode.normal
	end
end

local function reverse_list(arr)
	local out = {}
	for i = #arr, 1, -1 do
		out[#out + 1] = arr[i]
	end
	return out
end

local state = {
	config_path = DEFAULT_CONFIG_DIR .. "\\colores-pestanas.toml",
	cfg = nil,
	entity_hooked = false,
}

function M:reload()
	state.cfg = load_config(state.config_path)
end

local function resolve_active_mode(cfg)
	if cfg.modos.por_rutas then
		return "rutas"
	elseif cfg.modos.por_degradado_pestanas then
		return "degradado"
	end
	return "desactivado"
end

-- ==============================================================================
-- HOOK 1: BARRA DE PESTANAS EN YATLINE
-- ==============================================================================
local function install_yatline_override()
	if not Yatline or not Yatline.line or not Yatline.line.get then
		return
	end

	function Yatline.line.get:tabs(side)
		side = side or "left"
		local is_right = (side == "right")

		local cfg = state.cfg or load_config(state.config_path)
		local ycfg = Yatline.config
		local total_tabs = #cx.tabs
		local active_idx = cx.tabs.idx
		local active_mode = resolve_active_mode(cfg)
		local is_light_win = (_G.YAZI_WINDOWS_IS_LIGHT == true)
		local active_fg_default = cfg.general.letra_pestanas
			or (is_light_win and cfg.general.letra_activa_claro or cfg.general.letra_activa_oscuro)
			or (is_light_win and "#ffffff" or "#000000")
		local inactive_fg_default = is_light_win
			and (cfg.general.letra_inactiva_claro or "#ffffff")
			or (cfg.general.letra_inactiva_oscuro or "#e2e8f0")
		if (cfg.general.atenuacion_inactiva or 0) <= 0.05 then
			inactive_fg_default = active_fg_default
		end

		local default_c_bg = ycfg.show_background and ycfg.style_c.bg or "reset"
		local target_width = cfg.general.ancho_pestana or ycfg.tab_width or 12
		local symmetric = (cfg.general.ancho_simetrico == true)
		local resolved = {}

		for i = 1, total_tabs do
			local tab = cx.tabs[i]
			local is_active = (i == active_idx)
			local is_pinned = (_G.YAZI_IS_TAB_PINNED and _G.YAZI_IS_TAB_PINNED(tab)) == true
			local cwd = tab and tab.current and tab.current.cwd and tostring(tab.current.cwd) or ""
			local cwd_key = expand_and_normalize(cwd)

			local mode_bg = get_mode_bg(tab and tab.mode, ycfg.style_a)
			local is_special_mode = tab and tab.mode and (tab.mode.is_select or tab.mode.is_unset)

			local custom_color = nil
			local custom_fg = nil
			local custom_inact_bg = nil
			local custom_inact_fg = nil
			local custom_icon = nil

			if not (is_active and cfg.general.respetar_modo and is_special_mode) then
				if active_mode == "rutas" then
					local rule = match_rule(cwd_key, cfg.rules)
					if rule then
						custom_color = rule.color
						custom_fg = rule.fg or active_fg_default
						custom_inact_bg = rule.inactivo_bg
						custom_inact_fg = rule.inactivo_fg or inactive_fg_default
						custom_icon = rule.icono
					end
				elseif active_mode == "degradado" then
					local slot = math.min(math.max(i, 1), #cfg.degradado)
					local gcolor = cfg.degradado[slot]
					if gcolor then
						custom_color = gcolor
						custom_fg = active_fg_default
						custom_inact_bg = derive_inactive_bg(gcolor, cfg.general.atenuacion_inactiva)
						custom_inact_fg = inactive_fg_default
					end
				end
			end

			local bg, fg, bold, underline, pin_bg, pin_fg
			if custom_color then
				if is_active then
					bg = custom_color
					fg = custom_fg or active_fg_default
					bold = true
					underline = cfg.general.subrayar_activa
				else
					bg = custom_inact_bg or default_c_bg
					fg = custom_inact_fg or inactive_fg_default
					bold = false
					underline = false
				end
			else
				local base_theme_accent = (ycfg.style_a and ycfg.style_a.bg_mode and ycfg.style_a.bg_mode.normal) or mode_bg
				local theme_active_fg = cfg.general.letra_pestanas or (ycfg.style_a and ycfg.style_a.fg) or active_fg_default
				if is_active then
					bg = mode_bg
					fg = theme_active_fg
					bold = true
					underline = cfg.general.subrayar_activa
				else
					-- Mimetizado exacto con la lista de carpetas en modo oscuro y claro:
					-- fondo transparente ("reset") y letra en negrita del color principal del tema.
					bg = "reset"
					fg = base_theme_accent
					bold = true
					underline = false
				end
			end

			-- Badge limpio (neutro por defecto) en el numero de la pestana activa
			if is_active and cfg.general.pin_numero_activa then
				pin_bg, pin_fg = complementary_pin_colors(bg, cfg.general.pin_numero_neutro ~= false)
			end

			local icon = (custom_icon and custom_icon ~= "") and (custom_icon .. " ") or ""
			local tab_name = tab and tab.name or ""
			if is_pinned and _G.YAZI_GET_PINNED_ROOT then
				local pinned_root = _G.YAZI_GET_PINNED_ROOT(tab)
				if pinned_root and pinned_root ~= "" then
					local clean_root = tostring(pinned_root):gsub("\\", "/")
					tab_name = clean_root:match("^[A-Za-z]:/$") and clean_root or (clean_root:match("([^/]+)$") or tab_name)
				end
			end
			local num_str = tostring(i)

			resolved[i] = {
				num_str = num_str,
				icon = icon,
				tab_name = tab_name,
				is_active = is_active,
				is_pinned = is_pinned,
				bg = bg,
				fg = fg,
				bold = bold,
				underline = underline,
				pin_bg = pin_bg,
				pin_fg = pin_fg,
			}
		end

		local pin_dot_char = (cfg.general.icono_fijada and cfg.general.icono_fijada ~= "") and cfg.general.icono_fijada or "•"
		local pin_dot_color = cfg.general.color_fijada or "#ff1744"

		local lines = {}
		for i = 1, total_tabs do
			local r = resolved[i]
			local next_bg = (i < total_tabs) and resolved[i + 1].bg or default_c_bg

			local pad_style = { fg = r.fg, bg = (r.bg ~= "reset") and r.bg or nil }
			local text_style = {
				fg = r.fg,
				bg = (r.bg ~= "reset") and r.bg or nil,
				bold = r.bold,
				underline = r.underline,
			}

			local tab_line
			if r.is_active and r.pin_bg and target_width > 4 and not is_right then
				local badge_spans
				if r.is_pinned then
					badge_spans = {
						apply_style(ui.Span(pin_dot_char), { fg = pin_dot_color, bg = r.pin_bg, bold = true }),
						apply_style(ui.Span(r.num_str .. " "), { fg = r.pin_fg, bg = r.pin_bg, bold = true }),
					}
				else
					badge_spans = {
						apply_style(ui.Span(" " .. r.num_str .. " "), { fg = r.pin_fg, bg = r.pin_bg, bold = true }),
					}
				end
				local gap_span = apply_style(ui.Span(" "), pad_style)
				local name_width = math.max(1, target_width - #r.num_str - 2)
				local name_text = format_tab_text(r.icon .. r.tab_name, name_width, symmetric)
				local name_span = apply_style(ui.Span(name_text), text_style)
				local inner = apply_style(ui.Span(string.rep(" ", ycfg.padding.inner)), pad_style)
				local elems = {}
				for _, bs in ipairs(badge_spans) do elems[#elems + 1] = bs end
				elems[#elems + 1] = gap_span
				elems[#elems + 1] = name_span
				elems[#elems + 1] = inner
				tab_line = ui.Line(elems)
			else
				local raw_label = r.num_str
				if target_width > 2 then
					local prefix = (r.is_active and cfg.general.indicador_activa or "")
					raw_label = prefix .. r.num_str .. " " .. r.icon .. r.tab_name
				end
				local text = format_tab_text(raw_label, target_width, symmetric)
				local outer
				if r.is_pinned and not is_right then
					local dot_fg = resolve_pinned_dot_fg(r.bg, pin_dot_color)
					outer = apply_style(ui.Span(pin_dot_char), { fg = dot_fg, bg = (r.bg ~= "reset") and r.bg or nil, bold = true })
				else
					outer = apply_style(ui.Span(string.rep(" ", ycfg.padding.outer)), pad_style)
				end
				local inner = apply_style(ui.Span(string.rep(" ", ycfg.padding.inner)), pad_style)
				local label = apply_style(ui.Span(text), text_style)
				tab_line = is_right and ui.Line({ inner, label, outer }) or ui.Line({ outer, label, inner })
			end

			local sep_char
			local sep_style = {}

			if r.bg == next_bg then
				sep_char = is_right and ycfg.part_separator.open or ycfg.part_separator.close
				sep_style.fg = (r.fg and r.fg ~= "") and r.fg or ycfg.style_c.fg
				if r.bg ~= "reset" then
					sep_style.bg = r.bg
				end
			elseif r.bg ~= "reset" and next_bg ~= "reset" then
				sep_char = is_right and ycfg.section_separator.open or ycfg.section_separator.close
				sep_style.fg = r.bg
				sep_style.bg = next_bg
			elseif r.bg == "reset" and next_bg ~= "reset" then
				sep_char = is_right and ycfg.inverse_separator.open or ycfg.inverse_separator.close
				sep_style.fg = next_bg
				sep_style.bg = "reset"
			else
				sep_char = is_right and ycfg.section_separator.open or ycfg.section_separator.close
				sep_style.fg = r.bg
			end

			local sep_span = apply_style(ui.Span(sep_char), sep_style)
			if is_right then
				lines[#lines + 1] = ui.Line({ sep_span, tab_line })
			else
				lines[#lines + 1] = ui.Line({ tab_line, sep_span })
			end
		end

		return is_right and ui.Line(reverse_list(lines)) or ui.Line(lines)
	end
end

-- ==============================================================================
-- HOOK 2: CARPETAS MADRE EXACTAS (FAST-PATH O(1) PARA 120 FPS)
-- ==============================================================================
local function install_entity_override()
	if state.entity_hooked or not Entity then
		return
	end
	state.entity_hooked = true

	local function get_exact_dir_rule(file)
		local cfg = state.cfg
		if not cfg or not cfg.general.colorear_carpetas_madre or resolve_active_mode(cfg) ~= "rutas" then
			return nil
		end
		if not file or not file.cha or not file.cha.is_dir or file.is_hovered then
			return nil
		end
		-- Descarte O(1) por nombre base antes de convertir file.url a string
		local fname = file.name
		if not fname or not cfg.exact_names[fname:lower()] then
			return nil
		end
		local url = file.url
		if not url then
			return nil
		end
		return cfg.exact_rules[expand_and_normalize(tostring(url))]
	end

	local function is_in_parent_column(file)
		if not file or not file.url or not cx or not cx.active or not cx.active.current or not cx.active.current.cwd then
			return false
		end
		local fparent = file.url.parent
		if not fparent then
			return false
		end
		return tostring(fparent) ~= tostring(cx.active.current.cwd)
	end

	if Entity.style then
		local orig_style = Entity.style
		function Entity:style(...)
			local st = orig_style(self, ...)
			local cfg = state.cfg
			local file = self._file
			local dim_parent = cfg and cfg.general.atenuar_columna_padre
			local in_parent = dim_parent and file and not file.is_hovered and is_in_parent_column(file)
			local rule = get_exact_dir_rule(file)
			if rule and rule.color then
				local colored = (st or ui.Style()):fg(rule.color):bold()
				return in_parent and colored:dim() or colored
			end
			if in_parent then
				return (st or ui.Style()):dim()
			end
			return st
		end
	end

	if Entity.icon then
		local orig_icon = Entity.icon
		function Entity:icon(...)
			local cfg = state.cfg
			local file = self._file
			local dim_parent = cfg and cfg.general.atenuar_columna_padre
			local in_parent = dim_parent and file and not file.is_hovered and is_in_parent_column(file)
			local rule = get_exact_dir_rule(file)
			if rule and rule.color then
				local ic = file:icon()
				if ic and ic.text then
					local sp = ui.Span(ic.text .. " "):fg(rule.color)
					return in_parent and sp:dim() or sp
				end
			end
			if in_parent then
				local ic = file:icon()
				if ic and ic.text then
					local sp = ui.Span(ic.text .. " ")
					if ic.style then sp = sp:style(ic.style) end
					return sp:dim()
				end
			end
			return orig_icon(self, ...)
		end
	end
end

function M:setup(opts)
	if opts and opts.config_path then
		state.config_path = opts.config_path
	end
	state.cfg = load_config(state.config_path)
	install_yatline_override()
	install_entity_override()
end

function M:entry(job)
	local action = job and job.args and job.args[1]
	if action == "reload" or action == "reload-silent" or not action then
		state.cfg = load_config(state.config_path)
		if ui and ui.render then
			ui.render()
		elseif ya and ya.render then
			ya.render()
		end
		if action ~= "reload-silent" then
			ya.notify({
				title = "Tab Colors",
				content = "Configuracion recargada desde colores-pestanas.toml",
				timeout = 1.8,
				level = "info",
			})
		end
	end
end

return M
