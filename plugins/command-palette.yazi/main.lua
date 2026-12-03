--- @since 26.5.6
--- Paleta de Comandos y Directorio Interactivo de Atajos y Funcionalidades (<F1>)
--- - Sincronizado en vivo con keymap.toml (cualquier atajo nuevo aparece automaticamente)
--- - Combina atajos propios, combos nativos clave de Yazi, sub-atajos de plugins y archivos .toml
--- - Filtros rapidos por categoria: F1 Todo · F2 Navegacion · F3 Archivos · F4 Busqueda/Vistas · F5 Herramientas/Config
--- - Enter ejecuta la accion / navega / abre archivo de config; Esc solo cierra tras consultar.

local M = {}

local CONFIG_DIR = os.getenv("YAZI_CONFIG_HOME") or ((os.getenv("APPDATA") or "") .. "\\yazi\\config")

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

local function win_quote(s)
	return '"' .. tostring(s):gsub('"', '\\"') .. '"'
end

local function sanitize_tsv(s)
	return tostring(s or ""):gsub("[\t\r\n]+", " "):gsub("^%s+", ""):gsub("%s+$", "")
end

local function expand_home(path)
	local s = tostring(path or ""):gsub('^"', ""):gsub('"$', "")
	if s:sub(1, 1) == "~" then
		local home = os.getenv("USERPROFILE") or os.getenv("HOME") or ""
		if s == "~" then
			return home
		elseif s:sub(2, 2) == "/" or s:sub(2, 2) == "\\" then
			return home .. s:sub(2)
		end
	end
	return s
end

local function format_keys(on_raw)
	local parts = {}
	for tok in on_raw:gmatch('"([^"]+)"') do
		local nice = tok
			:gsub("^<C%-([a-zA-Z])>$", "Ctrl+%1")
			:gsub("^<C%-Down>$", "Ctrl+↓")
			:gsub("^<C%-Up>$", "Ctrl+↑")
			:gsub("^<C%-Right>$", "Ctrl+→")
			:gsub("^<C%-Left>$", "Ctrl+←")
			:gsub("^<C%-Space>$", "Ctrl+Space")
			:gsub("^<A%-([a-zA-Z])>$", "Alt+%1")
			:gsub("^<Enter>$", "Enter")
			:gsub("^<Esc>$", "Esc")
			:gsub("^<Right>$", "→")
			:gsub("^<Left>$", "←")
			:gsub("^<F(%d+)>$", "F%1")
		parts[#parts + 1] = nice
	end
	return table.concat(parts, " ")
end

local function parse_keymap_entries()
	local items = {}
	local f = io.open(CONFIG_DIR .. "\\keymap.toml", "r")
	if not f then
		return items
	end
	local content = f:read("*a")
	f:close()

	local cur = nil
	local function flush()
		if cur and cur.on and cur.run then
			items[#items + 1] = cur
		end
		cur = nil
	end

	for line in content:gmatch("[^\r\n]+") do
		local t = line:match("^%s*(.-)%s*$")
		if t ~= "" and t:sub(1, 1) ~= "#" then
			if t:match("^%[%[mgr%.prepend_keymap%]%]") then
				flush()
				cur = {}
			elseif t:match("^%[") then
				flush()
			elseif cur then
				local on_v = t:match("^on%s*=%s*(.+)$")
				local run_v = t:match("^run%s*=%s*(.+)$")
				local desc_v = t:match('^desc%s*=%s*"(.-)"$') or t:match("^desc%s*=%s*'(.-)'$")
				if on_v then
					cur.on = on_v
				elseif run_v then
					cur.run = run_v
				elseif desc_v then
					cur.desc = desc_v
				end
			end
		end
	end
	flush()
	return items
end

local function extract_first_run(run_raw)
	if not run_raw then return "" end
	local t = run_raw:match("^%s*(.-)%s*$")
	if t:sub(1, 1) == "[" then
		local q1 = t:match("^%[%s*'([^']+)'") or t:match('^%[%s*"([^"]+)"')
		return q1 or t
	end
	local single = t:match("^'(.-)'$") or t:match('^"(.-)"$')
	return single or t
end

local function classify_keymap_entry(keys, run_raw, desc)
	local r = run_raw or ""
	local k = keys or ""

	-- Ignorar entradas puramente tecnicas o el propio F1
	if r:find("noop", 1, true) or k == "F12" or k == "F1" then
		return nil
	end

	-- 1. Navegacion directa cd
	local cd_target = extract_first_run(r):match("^cd%s+(.+)$")
	if cd_target then
		return {
			cat_code = "nav",
			cat_label = "Navegación",
			keys = k,
			title = desc or ("Ir a " .. cd_target),
			act_type = "cd",
			act_arg = cd_target,
			detail = "Salto instantáneo a carpeta frecuente definido en keymap.toml.||Combinación: pulsa " .. k .. " en secuencia rápida.",
		}
	end

	-- 2. Busqueda de contenido rga / rg / fd
	if r:find("content-search", 1, true) then
		if r:find("native-fd", 1, true) then
			return {
				cat_code = "search",
				cat_label = "Búsqueda",
				keys = k,
				title = desc or "Buscar archivos por nombre (fd)",
				act_type = "plugin",
				act_arg = "content-search|native-fd",
				detail = "Busca recursivamente archivos y carpetas por nombre usando fd.||Protección Cloud: bloqueado automáticamente en G:, H: y rutas de red.",
			}
		elseif r:find("native-rg", 1, true) then
			return {
				cat_code = "search",
				cat_label = "Búsqueda",
				keys = k,
				title = desc or "Buscar contenido nativo en lista (rg)",
				act_type = "plugin",
				act_arg = "content-search|native-rg",
				detail = "Filtra archivos que contienen texto usando ripgrep nativo de Yazi.||Protección Cloud: bloqueado automáticamente en G:, H: y rutas de red.",
			}
		elseif r:find("-- rg", 1, true) then
			return {
				cat_code = "search",
				cat_label = "Búsqueda",
				keys = k,
				title = desc or "Buscar dentro de texto/código (rg + fzf)",
				act_type = "plugin",
				act_arg = "content-search|rg",
				detail = "Buscador progresivo por niveles (BFS) en texto y código con vista previa bat.||Sub-atajos dentro de fzf:||  F1: Solo nivel actual  ·  F2: Progresivo  ·  F3: Recursivo total||  Ctrl-t: Solo texto (rg)  ·  Ctrl-r: PDFs+Office (rga)  ·  Ctrl-/: Preview||  Multi-palabra: lógica AND  ·  \"frase exacta\": literal||Solo disco local (bloqueado en G:/H:/red).",
			}
		else
			return {
				cat_code = "search",
				cat_label = "Búsqueda",
				keys = k,
				title = desc or "Buscar dentro de PDFs, Office y texto (rga + fzf)",
				act_type = "plugin",
				act_arg = "content-search|rga",
				detail = "Buscador inteligente dentro de PDFs, Word, Excel, PowerPoint, EPUB y texto.||Sub-atajos dentro de fzf:||  F1: Solo nivel actual  ·  F2: Progresivo  ·  F3: Recursivo total||  Ctrl-t: Solo texto (rg)  ·  Ctrl-r: PDFs+Office (rga)  ·  Ctrl-/: Preview||  Multi-palabra: lógica AND  ·  \"frase exacta\": literal||Solo disco local (bloqueado en G:/H:/red).",
			}
		end
	end

	-- 3. Filtro inteligente
	if r:find("smart-filter", 1, true) then
		return {
			cat_code = "search",
			cat_label = "Búsqueda",
			keys = k,
			title = desc or "Filtrar vista actual en tiempo real",
			act_type = "plugin",
			act_arg = "smart-filter",
			detail = "Filtra la carpeta actual en vivo desde el cuadro inferior sin tapar la lista.||  Enter con 1 carpeta: entra directo y limpia filtro.||  Enter con varios ítems: fija el filtro para navegar.||  Esc: limpia filtro.",
		}
	end

	-- 4. Toggle pane (Vistas)
	if r:find("toggle-pane", 1, true) then
		local arg = r:find("min-preview", 1, true) and "min-preview" or "max-preview"
		return {
			cat_code = "view",
			cat_label = "Vistas",
			keys = k,
			title = desc or "Alternar tamaño de vista previa",
			act_type = "plugin",
			act_arg = "toggle-pane|" .. arg,
			detail = (arg == "max-preview")
				and "Maximiza la 3ra columna a pantalla completa para leer PDFs, Markdown, Excel o Word.||Vuelve a pulsar M para restaurar el layout 3 columnas."
				or "Oculta la 3ra columna para dar más ancho a los nombres de archivo.||Vuelve a pulsar Alt+p para mostrarla.",
		}
	end

	-- 5. Selector de temas
	if r:find("theme-picker", 1, true) then
		return {
			cat_code = "view",
			cat_label = "Vistas",
			keys = k,
			title = desc or "Selector interactivo de temas (flavors)",
			act_type = "plugin",
			act_arg = "theme-picker",
			detail = "Cambia el flavor activo en theme.toml sincronizado con el modo Claro/Oscuro de Windows.||Usa ↑/↓, j/k o 1-9 y Enter para guardar (reinicia Yazi para aplicar).",
		}
	end

	-- 6. Recarga total F5
	if r:find("auto-refresh", 1, true) or k == "F5" then
		return {
			cat_code = "view",
			cat_label = "Vistas",
			keys = k,
			title = desc or "Recarga total (carpeta, métricas y 3ra columna)",
			act_type = "plugin",
			act_arg = "auto-refresh|hard-refresh",
			detail = "Relee cambios externos del disco (Explorador, Antigravity, editores), invalida caché de vista previa (Markdown/Word/código), recarga dir-stats y colores-pestanas.toml.",
		}
	end

	-- 7. Abrir con...
	if r:find("open-with", 1, true) then
		return {
			cat_code = "tools",
			cat_label = "Herramientas",
			keys = k,
			title = desc or "Abrir archivo con... (selector por categorías)",
			act_type = "plugin",
			act_arg = "open-with",
			detail = "Abre un menú modal con los programas configurados en programas-abrir.toml según la extensión.||Opción 1 siempre es la app predeterminada de Windows. Compatible con rutas >260 caracteres.",
		}
	end

	-- 8. Explorador y Windows Terminal
	if r:find("open-explorer", 1, true) then
		return {
			cat_code = "tools",
			cat_label = "Herramientas",
			keys = k,
			title = desc or "Abrir carpeta en Explorador de Windows",
			act_type = "plugin",
			act_arg = "open-explorer",
			detail = "Abre o enfoca la carpeta actual como pestaña en tu ventana única del Explorador de Windows (vía AutoHotkey).",
		}
	end
	if r:find("wt.exe", 1, true) then
		return {
			cat_code = "tools",
			cat_label = "Herramientas",
			keys = k,
			title = desc or "Abrir nueva pestaña de Windows Terminal aquí",
			act_type = "shell_orphan",
			act_arg = "wt.exe -w 0 nt -d .",
			detail = "Lanza una nueva pestaña de terminal en el directorio actual sin cerrar Yazi.",
		}
	end

	-- 9. Proyectos (sesiones de pestanas)
	if r:find("projects save", 1, true) then
		return {
			cat_code = "tools",
			cat_label = "Herramientas",
			keys = k,
			title = desc or "Guardar sesión actual de pestañas (proyecto)",
			act_type = "plugin",
			act_arg = "projects|save",
			detail = "Guarda todas tus pestañas abiertas con una tecla para restaurarlas después con w l.",
		}
	end
	if r:find("projects load", 1, true) then
		return {
			cat_code = "tools",
			cat_label = "Herramientas",
			keys = k,
			title = desc or "Cargar sesión guardada de pestañas (proyecto)",
			act_type = "plugin",
			act_arg = "projects|load",
			detail = "Restaura un conjunto de pestañas previamente guardado con w s.",
		}
	end

	-- 10. What-size
	if r:find("what-size", 1, true) then
		return {
			cat_code = "tools",
			cat_label = "Herramientas",
			keys = k,
			title = desc or "Calcular tamaño del elemento o selección",
			act_type = "plugin",
			act_arg = "what-size",
			detail = "Calcula el peso total del archivo, carpeta o selección visual actual.",
		}
	end

	-- 10b. Fijar pestanas (pin-tabs)
	if r:find("pin-tabs", 1, true) then
		if r:find("close", 1, true) then
			return {
				cat_code = "view",
				cat_label = "Vistas",
				keys = k,
				title = desc or "Cerrar pestaña actual (protegida si está fijada)",
				act_type = "plugin",
				act_arg = "pin-tabs|close",
				detail = "Cierra la pestaña actual si NO está fijada. Si está fijada con t p, bloquea el cierre y muestra aviso.",
			}
		elseif r:find("create", 1, true) then
			return {
				cat_code = "nav",
				cat_label = "Navegación",
				keys = k,
				title = desc or "Crear nueva pestaña al final (respetando fijadas a la izquierda)",
				act_type = "plugin",
				act_arg = "pin-tabs|create",
				detail = "Abre una nueva pestaña en la carpeta actual ubicándola al final de la barra, sin alterar los números 1..N de tus pestañas fijadas.",
			}
		elseif r:find("home", 1, true) then
			return {
				cat_code = "nav",
				cat_label = "Navegación",
				keys = k,
				title = desc or "Volver a la carpeta raíz original de la pestaña fijada",
				act_type = "plugin",
				act_arg = "pin-tabs|home",
				detail = "Retorna instantáneamente a la carpeta original donde fijaste la pestaña con t p (estilo FreeCommander).||Útil cuando exploras subcarpetas o saltas temporalmente con atajos g ...",
			}
		else
			return {
				cat_code = "view",
				cat_label = "Vistas",
				keys = k,
				title = desc or "Fijar / desfijar raíz de la pestaña actual (estilo FreeCommander)",
				act_type = "plugin",
				act_arg = "pin-tabs|toggle",
				detail = "Fija la carpeta actual como raíz inmutable de la pestaña con un puntito rojo (•).||  - Se apila a la izquierda (1..N) para conservar números fijos (desactivable en 1 línea: APILAR_FIJADAS_IZQUIERDA).||  - Conserva fijo el nombre de la pestaña fijada aunque entres a subcarpetas.||  - Permite entrar a subcarpetas pero bloquea subir más allá de la raíz con ← / h.||  - Ctrl+Space vuelve en cualquier momento a la carpeta raíz fijada.||  - Bloquea Ctrl+c y Ctrl+w para evitar cierres accidentales.||  - Al reiniciar Yazi siempre restaura las carpetas raíz originales desde pestanas-fijas.toml.",
			}
		end
	end

	-- 11. Smart-create
	if r:find("smart-create", 1, true) then
		return {
			cat_code = "files",
			cat_label = "Archivos",
			keys = k,
			title = desc or "Crear carpeta o archivo inteligente",
			act_type = "plugin",
			act_arg = "smart-create",
			detail = "Cuadro centrado con tarjeta en vivo:||  Sin extensión (o con / al final) -> Crea CARPETA (soporta rutas anidadas a/b/c).||  Con .extensión (notas.md, script.py) -> Crea ARCHIVO.",
		}
	end

	-- 12. Portapapeles
	if r:find("clipboard", 1, true) then
		local act = r:match("%-%-action=([%w_]+)") or ""
		if act == "copy" then
			return {
				cat_code = "files",
				cat_label = "Archivos",
				keys = k,
				title = desc or "Copiar archivo(s) al portapapeles de Windows",
				act_type = "info",
				act_arg = "",
				detail = "Copia la selección (o el archivo bajo el cursor) tanto a Yazi como al portapapeles nativo de Windows.||Puedes pegar en otra ventana de Yazi o en Explorador/WhatsApp/Word.",
			}
		elseif act == "cut" then
			return {
				cat_code = "files",
				cat_label = "Archivos",
				keys = k,
				title = desc or "Cortar archivo(s) para mover al instante",
				act_type = "info",
				act_arg = "",
				detail = "Marca archivos para mover con latencia cero en el mismo volumen NTFS (MoveFileEx/fs.rename) o copiar + Papelera entre discos.",
			}
		elseif act == "paste" then
			return {
				cat_code = "files",
				cat_label = "Archivos",
				keys = k,
				title = desc or "Pegar desde portapapeles (con selector de conflictos)",
				act_type = "plugin",
				act_arg = "clipboard|--action=paste",
				detail = "Pega archivos copiados/cortados desde Yazi o desde Windows Explorer.||Si hay duplicados, abre modal interactivo (Reemplazar a Papelera / Renombrar _1 / Omitir).",
			}
		elseif act == "jump" then
			return {
				cat_code = "nav",
				cat_label = "Navegación",
				keys = k,
				title = desc or "Ir directamente a la ruta del portapapeles",
				act_type = "plugin",
				act_arg = "clipboard|--action=jump",
				detail = "Lee una ruta o enlace file:/// / Markdown del portapapeles y salta a esa carpeta o ubica el archivo exacto.",
			}
		end
	end

	-- 13. Enlaces .lnk / Junction / Apertura GUI
	if r:find("plugin lnk", 1, true) then
		local act = r:match("%-%-action=([%w_]+)") or "open"
		if act == "create" then
			return {
				cat_code = "files",
				cat_label = "Archivos",
				keys = k,
				title = desc or "Crear acceso directo .lnk de Windows",
				act_type = "plugin",
				act_arg = "lnk|--action=create",
				detail = "Crea un archivo .lnk apuntando al archivo/carpeta copiada o seleccionada.||Luego puedes entrar con Enter y volver exactamente al origen con ← o h.",
			}
		elseif act == "create_junction" then
			return {
				cat_code = "files",
				cat_label = "Archivos",
				keys = k,
				title = desc or "Crear Punto de Unión NTFS (Junction)",
				act_type = "plugin",
				act_arg = "lnk|--action=create_junction",
				detail = "Crea un Junction Point NTFS sobre carpetas locales seleccionadas o copiadas.",
			}
		elseif act == "open_gui" then
			return {
				cat_code = "files",
				cat_label = "Archivos",
				keys = k,
				title = desc or "Abrir en editor GUI (Mowl / Notepad++ / App)",
				act_type = "plugin",
				act_arg = "lnk|--action=open_gui",
				detail = "Markdown/txt -> Mowl · Código/config -> Notepad++ (-nosession) · PDF/Office/Multimedia -> App predeterminada.||Soporta selección múltiple y rutas >260 caracteres.",
			}
		elseif act == "leave" then
			return {
				cat_code = "nav",
				cat_label = "Navegación",
				keys = k,
				title = desc or "Subir carpeta o retornar de acceso directo (.lnk/.url)",
				act_type = "info",
				act_arg = "",
				detail = "Si entraste mediante un .lnk o .url local, regresa exactamente a la carpeta de origen; en caso contrario sube al directorio padre.",
			}
		else
			return {
				cat_code = "files",
				cat_label = "Archivos",
				keys = k,
				title = desc or "Abrir / Entrar inteligente (carpetas, .lnk, .url, Micro)",
				act_type = "info",
				act_arg = "",
				detail = "Entra a carpetas, resuelve accesos directos .lnk y .url locales, abre texto en Micro y binarios/PDF/Office en su app predeterminada.",
			}
		end
	end

	-- 14. Salto proporcional y jump-to-char
	if r:find("proportional-jump", 1, true) then
		return {
			cat_code = "nav",
			cat_label = "Navegación",
			keys = k,
			title = desc or "Salto proporcional 33% con frontera carpetas/archivos",
			act_type = "info",
			act_arg = "",
			detail = "Avanza o retrocede el 33% de la lista actual deteniéndose exactamente en la frontera entre carpetas y archivos.",
		}
	end
	if r:find("jump-to-char", 1, true) then
		return {
			cat_code = "nav",
			cat_label = "Navegación",
			keys = k,
			title = desc or "Saltar al primer archivo por inicial",
			act_type = "plugin",
			act_arg = "jump-to-char",
			detail = "Pulsa Ctrl+f seguido de cualquier letra para saltar al instante al elemento que empieza con esa letra.",
		}
	end

	-- 15. Otros atajos personalizados (F2, R, D, Esc, g 0)
	local act_type = "info"
	local act_arg = ""
	local cat_code = "files"
	local cat_label = "Archivos"
	local detail = "Atajo personalizado configurado en keymap.toml."

	if k == "g 0" then
		cat_code, cat_label = "nav", "Navegación"
		act_type, act_arg = "yazi", "arrow|-99999999"
		detail = "Salta inmediatamente al primer elemento de la lista (reemplaza el gg nativo, que ahora abre tu Centro de Acción)."
	elseif k == "D" then
		detail = "Protección de seguridad: tanto d como D envían archivos a la Papelera de Reciclaje de Windows (borrado permanente neutralizado)."
	elseif k == "Esc" then
		detail = "Cancela selección visual, limpia filtros/búsquedas, hace unyank y pone a cero el contador compartido del portapapeles."
	elseif k == "F2" then
		act_type, act_arg = "yazi", "rename|before_ext"
		detail = "Renombra el archivo o carpeta posicionando el cursor justo antes de la extensión."
	elseif k == "R" then
		act_type, act_arg = "yazi", "rename|empty_stem"
		detail = "Borra el nombre base dejando intacta la extensión para escribir uno nuevo desde cero."
	end

	return {
		cat_code = cat_code,
		cat_label = cat_label,
		keys = k,
		title = desc or extract_first_run(r),
		act_type = act_type,
		act_arg = act_arg,
		detail = detail,
	}
end

local function build_curated_entries()
	local cfg = CONFIG_DIR
	return {
		-- Combos nativos clave de Yazi
		{
			cat_code = "nav",
			cat_label = "Navegación",
			keys = "Z",
			title = "Saltar a carpeta frecuente con Zoxide (fuzzy)",
			act_type = "yazi",
			act_arg = "plugin|zoxide",
			detail = "Abre el historial inteligente de carpetas más visitadas con fzf + zoxide.",
		},
		{
			cat_code = "nav",
			cat_label = "Navegación",
			keys = "z",
			title = "Buscar y saltar a subcarpeta/archivo con fzf",
			act_type = "yazi",
			act_arg = "plugin|fzf",
			detail = "Búsqueda difusa rápida dentro del directorio actual (usar preferiblemente en disco local).",
		},
		{
			cat_code = "nav",
			cat_label = "Navegación",
			keys = "G",
			title = "Ir al último elemento de la lista (Fin)",
			act_type = "yazi",
			act_arg = "arrow|99999999",
			detail = "Salta al final de la carpeta actual. Para ir al inicio usa g 0.",
		},
		{
			cat_code = "nav",
			cat_label = "Navegación",
			keys = "t t / t r / t p",
			title = "Pestañas: nueva (t t), renombrar (t r), fijar (t p), cambiar (1-9)",
			act_type = "yazi",
			act_arg = "tab_create|current",
			detail = "Gestión de pestañas en Yazi:||  t t: Crear nueva pestaña en carpeta actual||  t r: Renombrar pestaña actual||  t p: Fijar / desfijar raíz de pestaña (tope con ←/h + Ctrl+Space vuelve a raíz)||  1..9: Ir directo a pestaña N  ·  [ / ]: Anterior / siguiente||  Ctrl+c / Ctrl+w: Cerrar pestaña (bloqueado en fijadas)||  Enter aquí crea una pestaña nueva.",
		},
		{
			cat_code = "files",
			cat_label = "Archivos",
			keys = "Space / v / Ctrl+a",
			title = "Selección múltiple y modo visual (lotes)",
			act_type = "info",
			act_arg = "",
			detail = "Combina estos atajos antes de copiar (y), cortar (x), borrar (d) o abrir GUI (Ctrl+→):||  Espacio: Seleccionar/deseleccionar y bajar||  v: Modo selección visual continua (mueve con ↑/↓)||  Ctrl+a: Seleccionar todos los archivos||  Ctrl+r: Invertir selección  ·  Esc: Limpiar selección.",
		},
		{
			cat_code = "files",
			cat_label = "Archivos",
			keys = "c c / c d / c f",
			title = "Copiar ruta completa, carpeta o nombre como texto",
			act_type = "info",
			act_arg = "",
			detail = "Copia metadatos como texto al portapapeles:||  c c: Ruta completa del archivo||  c d: Ruta de la carpeta contenedora||  c f: Nombre de archivo con extensión||  c n: Nombre de archivo sin extensión.",
		},
		{
			cat_code = "files",
			cat_label = "Archivos",
			keys = "d",
			title = "Enviar archivo(s) seleccionados a la Papelera",
			act_type = "info",
			act_arg = "",
			detail = "Envía a la Papelera de Reciclaje de Windows de forma segura (pide confirmación).||Tanto d como D son seguros (sin borrado permanente).",
		},
		{
			cat_code = "search",
			cat_label = "Búsqueda",
			keys = "/ y ? (n / N)",
			title = "Buscar rápido en carpeta actual (adelante / atrás)",
			act_type = "info",
			act_arg = "",
			detail = "Resalta coincidencias sin ocultar el resto de archivos:||  /: Buscar hacia adelante  ·  ?: Buscar hacia atrás||  n: Siguiente coincidencia  ·  N: Coincidencia anterior.",
		},
		{
			cat_code = "view",
			cat_label = "Vistas",
			keys = ".",
			title = "Mostrar / ocultar archivos ocultos (.git, .agents, .env)",
			act_type = "yazi",
			act_arg = "hidden|toggle",
			detail = "Alterna la visibilidad de archivos ocultos. Cuando hay ocultos en la carpeta actual aparece el ojo rojo en la barra superior.",
		},
		{
			cat_code = "view",
			cat_label = "Vistas",
			keys = "J / K",
			title = "Desplazar vista previa (3ra columna: Markdown, Word, código, PDF)",
			act_type = "info",
			act_arg = "",
			detail = "Desplaza el contenido de la 3ra columna sin salir del archivo:||  Shift+J (J): Bajar en la vista previa||  Shift+K (K): Subir en la vista previa||  Consejo: combínalo con M para leer a pantalla completa.",
		},
		{
			cat_code = "view",
			cat_label = "Vistas",
			keys = "Tab",
			title = "Inspeccionar propiedades / metadatos del elemento (spot)",
			act_type = "yazi",
			act_arg = "spot",
			detail = "Abre la tarjeta detallada del archivo o carpeta bajo el cursor (tipo MIME, permisos, tamaño, metadatos).",
		},
		{
			cat_code = "view",
			cat_label = "Vistas",
			keys = ", m / , s / , n",
			title = "Ordenar por fecha (, m), tamaño (, s), natural (, n), ext (, e)",
			act_type = "info",
			act_arg = "",
			detail = "Coma (,) + letra cambia el ordenamiento (en MAYÚSCULA invierte el orden):||  , n / , N: Natural  ·  , m / , M: Fecha modificación||  , b / , B: Fecha creación  ·  , s / , S: Tamaño||  , e / , E: Extensión  ·  , a / , A: Alfabético.",
		},
		{
			cat_code = "view",
			cat_label = "Vistas",
			keys = ", M",
			title = "Ordenar por más recientes primero (fecha descendente)",
			act_type = "yazi",
			act_arg = "sort|mtime_rev",
			detail = "Acción directa para ver arriba los archivos modificados más recientemente.",
		},
		{
			cat_code = "view",
			cat_label = "Vistas",
			keys = ", S",
			title = "Ordenar por más pesados primero (tamaño descendente)",
			act_type = "yazi",
			act_arg = "sort|size_rev",
			detail = "Acción directa para ubicar rápidamente los archivos más grandes.",
		},
		{
			cat_code = "view",
			cat_label = "Vistas",
			keys = ", n",
			title = "Restaurar orden natural ascendente",
			act_type = "yazi",
			act_arg = "sort|natural",
			detail = "Vuelve al ordenamiento natural estándar.",
		},
		{
			cat_code = "tools",
			cat_label = "Herramientas",
			keys = "; y :",
			title = "Ejecutar comando shell rápido (; libre / : bloqueante)",
			act_type = "info",
			act_arg = "",
			detail = "Ejecuta un comando directo en la carpeta actual:||  ;: Interactivo / segundo plano  ·  :: Bloqueante (espera que termine).",
		},
		{
			cat_code = "tools",
			cat_label = "Herramientas",
			keys = "w",
			title = "Abrir Gestor de Tareas en segundo plano",
			act_type = "yazi",
			act_arg = "tasks:show",
			detail = "Muestra copias, extracciones o preloads activos o fallidos (lo que aparece como 'N left' en la barra inferior).",
		},
		{
			cat_code = "tools",
			cat_label = "Herramientas",
			keys = "~",
			title = "Abrir ayuda nativa completa de Yazi (lista cruda)",
			act_type = "yazi",
			act_arg = "help",
			detail = "Conserva el visor nativo de Yazi con todos los atajos internos sin filtrar.",
		},
		-- Archivos de configuracion declarativa
		{
			cat_code = "config",
			cat_label = "Config",
			keys = "Config",
			title = "Editar atajos de teclado (keymap.toml)",
			act_type = "open_cfg",
			act_arg = cfg .. "\\keymap.toml",
			detail = "Define tus rutas g ..., atajos de plugins y protecciones.||Esta paleta F1 lee este archivo automáticamente en vivo.",
		},
		{
			cat_code = "config",
			cat_label = "Config",
			keys = "Config",
			title = "Editar colores de pestañas y carpetas madre (colores-pestanas.toml)",
			act_type = "open_cfg",
			act_arg = cfg .. "\\colores-pestanas.toml",
			detail = "Controla los colores fosforescentes por ruta, ancho simétrico, pin de pestaña activa y modo degradado.||Se recarga en caliente con F5.",
		},
		{
			cat_code = "config",
			cat_label = "Config",
			keys = "Config",
			title = "Ver pestañas fijadas guardadas (pestanas-fijas.toml)",
			act_type = "open_cfg",
			act_arg = cfg .. "\\pestanas-fijas.toml",
			detail = "Lista persistente de pestañas fijadas con t p (se actualiza automáticamente al fijar/desfijar o navegar dentro de ellas).",
		},
		{
			cat_code = "config",
			cat_label = "Config",
			keys = "Config",
			title = "Editar programas de 'Abrir con' (programas-abrir.toml)",
			act_type = "open_cfg",
			act_arg = cfg .. "\\programas-abrir.toml",
			detail = "Lista de aplicaciones por categoría para la tecla O (video, audio, pdf, word, excel, imagen, código, comprimidos).",
		},
		{
			cat_code = "config",
			cat_label = "Config",
			keys = "Config",
			title = "Editar ordenamiento automático por carpeta (orden-carpetas.toml)",
			act_type = "open_cfg",
			act_arg = cfg .. "\\orden-carpetas.toml",
			detail = "Define qué carpetas se ordenan automáticamente por fecha/tamaño (ej. Downloads por fecha reciente).",
		},
		{
			cat_code = "config",
			cat_label = "Config",
			keys = "Config",
			title = "Editar tema activo e iconos centralizados (theme.toml)",
			act_type = "open_cfg",
			act_arg = cfg .. "\\theme.toml",
			detail = "Selector de flavor dark/light (sincronizado con tecla T) e iconos personalizados para carpetas y extensiones.",
		},
		{
			cat_code = "config",
			cat_label = "Config",
			keys = "Config",
			title = "Editar reglas generales, openers y previewers (yazi.toml)",
			act_type = "open_cfg",
			act_arg = cfg .. "\\yazi.toml",
			detail = "Configura ratio de columnas, scrolloff, cuadros [input], openers y previewers (eza, duckdb, pandoc, glow, pdf-preview, code-preview).",
		},
		{
			cat_code = "config",
			cat_label = "Config",
			keys = "Config",
			title = "Ver lógica principal, Yatline y modales (init.lua)",
			act_type = "open_cfg",
			act_arg = cfg .. "\\init.lua",
			detail = "Archivo de arranque Lua: barra superior/inferior Yatline, sincronización de flavor, métricas y ventanas modales.",
		},
	}
end

local function write_catalog_tsv(entries)
	local tmp = os.getenv("TEMP") or os.getenv("TMP") or CONFIG_DIR
	local path = tmp .. "\\yazi_command_palette.tsv"
	local f = io.open(path, "wb")
	if not f then
		return nil
	end
	for idx, it in ipairs(entries) do
		local row = table.concat({
			tostring(idx),
			sanitize_tsv(it.cat_code),
			sanitize_tsv(it.cat_label),
			sanitize_tsv(it.keys),
			sanitize_tsv(it.title),
			sanitize_tsv(it.act_type),
			sanitize_tsv(it.act_arg),
			sanitize_tsv(it.detail),
		}, "\t")
		f:write(row .. "\n")
	end
	f:close()
	return path
end

local function execute_entry(entry)
	if not entry then return end
	local t = entry.act_type
	local a = entry.act_arg or ""

	if t == "cd" then
		local target = expand_home(a):gsub("\\", "/")
		ya.emit("cd", { Url(target) })
		return
	end

	if t == "open_cfg" then
		local target = a:gsub("\\", "/")
		ya.emit("reveal", { Url(target) })
		return
	end

	if t == "shell_orphan" then
		ya.emit("shell", { a, orphan = true })
		return
	end

	if t == "plugin" then
		local name, arg = a:match("^([^|]+)|(.*)$")
		if name then
			ya.emit("plugin", { name, arg })
		else
			ya.emit("plugin", { a })
		end
		return
	end

	if t == "yazi" then
		if a == "arrow|-99999999" then
			ya.emit("arrow", { -99999999 })
		elseif a == "arrow|99999999" then
			ya.emit("arrow", { 99999999 })
		elseif a == "tab_create|current" then
			ya.emit("tab_create", { current = true })
		elseif a == "hidden|toggle" then
			ya.emit("hidden", { "toggle" })
		elseif a == "spot" then
			ya.emit("spot", {})
		elseif a == "tasks:show" then
			ya.emit("tasks:show", {})
		elseif a == "help" then
			ya.emit("help", {})
		elseif a == "rename|before_ext" then
			ya.emit("rename", { cursor = "before_ext" })
		elseif a == "rename|empty_stem" then
			ya.emit("rename", { empty = "stem", cursor = "start" })
		elseif a == "plugin|zoxide" then
			ya.emit("plugin", { "zoxide" })
		elseif a == "plugin|fzf" then
			ya.emit("plugin", { "fzf" })
		elseif a == "sort|mtime_rev" then
			ya.emit("sort", { "mtime", reverse = true, dir_first = true })
		elseif a == "sort|size_rev" then
			ya.emit("sort", { "size", reverse = true, dir_first = true })
		elseif a == "sort|natural" then
			ya.emit("sort", { "natural", reverse = false, dir_first = true })
		end
		return
	end

	-- Modo referencia informativa
	ya.notify({
		title = "Atajo: " .. (entry.keys or ""),
		content = entry.title or "Usa este atajo directamente sobre la lista de Yazi",
		timeout = 3.2,
		level = "info",
	})
end

function M:entry()
	local catalog = {}

	-- 1. Cargar en vivo desde keymap.toml
	local km_entries = parse_keymap_entries()
	local seen_sig = {}
	for _, raw in ipairs(km_entries) do
		local keys = format_keys(raw.on)
		local item = classify_keymap_entry(keys, raw.run, raw.desc)
		if item then
			-- Evitar duplicar exactamente la misma accion en la lista si es alias secundario de teclas iguales
			local sig = item.keys .. "|" .. item.title
			if not seen_sig[sig] then
				seen_sig[sig] = true
				catalog[#catalog + 1] = item
			end
		end
	end

	-- 2. Agregar combos nativos utiles y accesos a archivos .toml
	for _, cur in ipairs(build_curated_entries()) do
		catalog[#catalog + 1] = cur
	end

	local tsv_path = write_catalog_tsv(catalog)
	if not tsv_path then
		ya.notify({
			title = "Paleta de Comandos",
			content = "No se pudo generar el índice temporal de atajos.",
			level = "error",
			timeout = 3,
		})
		return
	end

	local exe = get_clip_exe()
	local q_exe = exe:find(" ", 1, true) and win_quote(exe) or exe
	local q_tsv = win_quote(tsv_path)

	local cmd_all     = q_exe .. " palette-list " .. q_tsv .. " all"
	local cmd_nav     = q_exe .. " palette-list " .. q_tsv .. " nav"
	local cmd_files   = q_exe .. " palette-list " .. q_tsv .. " files"
	local cmd_sv      = q_exe .. " palette-list " .. q_tsv .. " searchview"
	local cmd_tc      = q_exe .. " palette-list " .. q_tsv .. " toolsconfig"
	local cmd_preview = q_exe .. " palette-preview " .. q_tsv .. " {1}"

	local header = "Enter: Ejecutar/Ir · Esc: Cerrar · F1: Todo · F2: Navegación · F3: Archivos · F4: Búsqueda/Vistas · F5: Herramientas/Config"

	local permit = (ui and ui.hide) and ui.hide() or nil

	local child, err = Command("fzf")
		:arg({
			"--ansi",
			"--delimiter=\t",
			"--with-nth=2..",
			"--layout=reverse",
			"--border=rounded",
			"--height=100%",
			"--info=inline-right",
			"--prompt=   Paleta [Todo] > ",
			"--header=" .. header,
			"--border-label= Directorio de Atajos, Herramientas y Comandos [F1] ",
			"--border-label-pos=3",
			"--preview-window=right:46%:wrap:border-left",
			"--preview=" .. cmd_preview,
			"--bind=start:reload:" .. cmd_all,
			"--bind=f1:change-prompt(   Paleta [Todo] > )+reload(" .. cmd_all .. ")",
			"--bind=f2:change-prompt( 󰉋  Paleta [Navegación] > )+reload(" .. cmd_nav .. ")",
			"--bind=f3:change-prompt(   Paleta [Archivos] > )+reload(" .. cmd_files .. ")",
			"--bind=f4:change-prompt(   Paleta [Búsqueda y Vistas] > )+reload(" .. cmd_sv .. ")",
			"--bind=f5:change-prompt(   Paleta [Herramientas y Config] > )+reload(" .. cmd_tc .. ")",
		})
		:stdin(Command.NULL)
		:stdout(Command.PIPED)
		:stderr(Command.INHERIT)
		:spawn()

	if not child then
		if permit then permit:drop() end
		ya.notify({
			title = "Paleta de Comandos",
			content = "No se pudo abrir fzf: " .. tostring(err),
			level = "error",
			timeout = 4,
		})
		return
	end

	local output, _ = child:wait_with_output()
	if permit then permit:drop() end

	if not output or not output.status or not output.status.success then
		return
	end

	local raw_line = (output.stdout or ""):gsub("[\r\n]+$", "")
	if raw_line == "" then
		return
	end

	local id_str = raw_line:match("^(%d+)\t")
	local id_num = tonumber(id_str)
	if id_num and catalog[id_num] then
		execute_entry(catalog[id_num])
	end
end

return M
