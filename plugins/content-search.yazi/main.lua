--- @since 26.5.6
--- Buscador inteligente de contenido dentro de archivos y PDFs (rga / rg + fzf + bat/pdftotext)
--- - Progresivo por niveles (BFS): busca primero Nivel 1 -> Nivel 2 -> Nivel 3+
--- - Bloqueo estricto en unidades cloud/streaming (G:, H:, \\): solo disco local
--- - Atajos en vivo dentro de fzf: F1 (nivel actual), F2 (progresivo), F3 (todo recursivo),
---   Ctrl-t (solo texto rg), Ctrl-r (PDFs/Office/texto rga), Ctrl-/ (vista previa)

local M = {}

local get_cwd = ya.sync(function()
	if cx and cx.active and cx.active.current and cx.active.current.cwd then
		return tostring(cx.active.current.cwd)
	end
	return nil
end)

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

local function is_cloud_or_network(path)
	if not path or path == "" then
		return false
	end
	local clean = path:gsub("^\\\\%?\\UNC\\", "\\\\"):gsub("^\\\\%?\\", "")
	local first_two = clean:sub(1, 2):upper()
	return (first_two == "G:" or first_two == "H:" or first_two == "\\\\")
end

local function win_quote(s)
	return '"' .. tostring(s):gsub('"', '\\"') .. '"'
end

function M:entry(job)
	local cwd = get_cwd()
	if not cwd or cwd == "" then
		return
	end

	-- Bloqueo estricto en unidades cloud/streaming (G:, H:, red UNC)
	if is_cloud_or_network(cwd) then
		ya.notify({
			title = "Búsqueda bloqueada en nube/streaming",
			content = "Deshabilitada en G:, H: y rutas de red para evitar descargas masivas. Solo disco local.",
			level = "warn",
			timeout = 4,
		})
		return
	end

	local args = job and job.args or {}
	local mode_arg = args[1]

	-- Guardia Cloud para búsquedas nativas de Yazi (s = fd, S = rg)
	if mode_arg == "native-fd" then
		ya.emit("search", { via = "fd" })
		return
	elseif mode_arg == "native-rg" then
		ya.emit("search", { via = "rg" })
		return
	end

	local initial_mode = (mode_arg == "rg") and "rg" or "rga"
	local exe = get_clip_exe()
	local q_exe = exe:find(" ", 1, true) and win_quote(exe) or exe
	local q_cwd = win_quote(cwd)

	local cmd_auto      = q_exe .. " smart-search auto auto " .. q_cwd .. " {q}"
	local cmd_rga_smart = q_exe .. " smart-search rga smart " .. q_cwd .. " {q}"
	local cmd_rga_local = q_exe .. " smart-search rga local " .. q_cwd .. " {q}"
	local cmd_rga_all   = q_exe .. " smart-search rga all "   .. q_cwd .. " {q}"
	local cmd_rg_smart  = q_exe .. " smart-search rg smart "  .. q_cwd .. " {q}"
	local cmd_preview   = q_exe .. " search-preview " .. q_cwd .. " {}"

	local initial_prompt = (initial_mode == "rg")
		and " Texto [rg] · progresivo > "
		or  " Todo [rga] PDFs/Office/Texto · progresivo > "

	local header = "F1: Nivel actual · F2: Progresivo · F3: Recursivo · Ctrl-t: Solo texto [rg] · Ctrl-r: PDFs+Office [rga] · Ctrl-/: Preview"

	local permit = (ui and ui.hide) and ui.hide() or nil

	local child, err = Command("fzf")
		:arg({
			"--ansi",
			"--disabled",
			"--layout=reverse",
			"--border=rounded",
			"--height=100%",
			"--info=inline-right",
			"--prompt=" .. initial_prompt,
			"--header=" .. header,
			"--border-label= Busqueda Inteligente de Contenido [Disco Local] ",
			"--border-label-pos=3",
			"--preview-window=right:55%:wrap:border-left",
			"--preview=" .. cmd_preview,
			"--bind=change:reload:" .. cmd_auto,
			"--bind=f1:change-prompt( Nivel actual [rga] > )+reload(" .. cmd_rga_local .. ")",
			"--bind=f2:change-prompt( Todo [rga] · progresivo > )+reload(" .. cmd_rga_smart .. ")",
			"--bind=f3:change-prompt( Todo recursivo [rga] > )+reload(" .. cmd_rga_all .. ")",
			"--bind=ctrl-t:change-prompt( Solo texto [rg] · progresivo > )+reload(" .. cmd_rg_smart .. ")",
			"--bind=ctrl-r:change-prompt( Todo [rga] PDFs/Office/Texto · progresivo > )+reload(" .. cmd_rga_smart .. ")",
			"--bind=ctrl-/:toggle-preview",
		})
		:cwd(cwd)
		:stdin(Command.NULL)
		:stdout(Command.PIPED)
		:stderr(Command.INHERIT)
		:spawn()

	if not child then
		if permit then permit:drop() end
		ya.notify({
			title = "Búsqueda de contenido",
			content = "No se pudo iniciar fzf: " .. tostring(err),
			level = "error",
			timeout = 4,
		})
		return
	end

	local output, wait_err = child:wait_with_output()
	if permit then permit:drop() end

	if not output or not output.status or not output.status.success then
		local code = output and output.status and output.status.code or nil
		if wait_err then
			ya.notify({
				title = "Búsqueda de contenido",
				content = "Error al ejecutar fzf: " .. tostring(wait_err),
				level = "error",
				timeout = 4,
			})
		elseif code and code ~= 130 and code ~= 1 then
			ya.notify({
				title = "Búsqueda de contenido",
				content = "fzf terminó con código de error: " .. tostring(code),
				level = "error",
				timeout = 4,
			})
		end
		return
	end

	local raw_line = (output.stdout or ""):gsub("[\r\n]+$", "")
	if raw_line == "" then
		return
	end

	-- Quitar codigos ANSI y extraer ruta antes de :numero_linea:
	local clean = raw_line:gsub("\27%[[0-9;]*[a-zA-Z]", "")
	local rel_path = clean:match("^(%a:[^:]+):%d+:") or clean:match("^([^:]+):%d+:")
	if not rel_path or rel_path == "" then
		return
	end

	rel_path = rel_path:gsub("^%.\\", ""):gsub("^%./", "")

	local full_path
	if rel_path:match("^%a:[/\\]") or rel_path:match("^\\\\") then
		full_path = rel_path
	else
		full_path = cwd:gsub("[/\\]+$", "") .. "\\" .. rel_path:gsub("/", "\\")
	end

	ya.emit("reveal", { full_path })
end

return M
