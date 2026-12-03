--- @since 26.5.6
--- Previsualizador de documentos (.docx, .odt, .epub, .rtf) con pandoc + cache de scroll instantaneo.
--- Protegido contra descargas grandes en unidades cloud (G:, H:, \\) y compatible con rutas >260 chars.

local M = {}

local MAX_LOCAL_BYTES = 25 * 1024 * 1024 -- 25 MB en disco local
local MAX_CLOUD_BYTES = 5 * 1024 * 1024  -- 5 MB en nube/streaming

local function is_cloud_or_network(path)
	if not path or path == "" then return false end
	local first_two = path:sub(1, 2):upper()
	return first_two == "G:" or first_two == "H:" or first_two == "\\\\"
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

local function get_pandoc_exe()
	local tools_bin = os.getenv("YAZI_TOOLS_BIN")
	if tools_bin and tools_bin ~= "" then
		local candidate = tools_bin:gsub("[/\\]+$", "") .. "\\pandoc.exe"
		local f = io.open(candidate, "r")
		if f then
			f:close()
			return candidate
		end
	end
	return "pandoc"
end

local function resolve_safe_path(raw_path)
	local win_path = tostring(raw_path or ""):gsub("/", "\\")
	if #win_path < 240 then
		return win_path
	end
	local out, _ = Command(get_clip_exe())
		:arg({ "short-path", win_path })
		:stdin(Command.NULL)
		:stdout(Command.PIPED)
		:stderr(Command.NULL)
		:output()
	if out and out.status and out.status.success then
		local s = (out.stdout or ""):gsub("^%s+", ""):gsub("%s+$", "")
		if s ~= "" then
			return s
		end
	end
	return win_path
end

local get_cache_entry = ya.sync(function(_, key)
	_G.YAZI_DOC_CACHE = _G.YAZI_DOC_CACHE or {}
	return _G.YAZI_DOC_CACHE[key], (_G.YAZI_PREVIEW_EPOCH or 0)
end)

local get_epoch = ya.sync(function()
	return _G.YAZI_PREVIEW_EPOCH or 0
end)

local set_cache_entry = ya.sync(function(_, key, lines)
	_G.YAZI_DOC_CACHE = _G.YAZI_DOC_CACHE or {}
	_G.YAZI_DOC_CACHE_ORDER = _G.YAZI_DOC_CACHE_ORDER or {}
	if not _G.YAZI_DOC_CACHE[key] then
		table.insert(_G.YAZI_DOC_CACHE_ORDER, key)
		if #_G.YAZI_DOC_CACHE_ORDER > 20 then
			local oldest = table.remove(_G.YAZI_DOC_CACHE_ORDER, 1)
			if oldest then
				_G.YAZI_DOC_CACHE[oldest] = nil
			end
		end
	end
	_G.YAZI_DOC_CACHE[key] = lines
end)

local function format_size(b)
	b = tonumber(b) or 0
	if b < 1024 then return string.format("%d B", b) end
	if b < 1024 * 1024 then return string.format("%.1f KB", b / 1024) end
	return string.format("%.1f MB", b / (1024 * 1024))
end

local function render_notice(job, title, lines_body)
	local area = job.area
	local lines = {
		ui.Line(""),
		ui.Line({ ui.Span("  " .. title):style(ui.Style():fg("cyan"):bold()) }),
		ui.Line({ ui.Span("  " .. string.rep("─", math.max(10, math.min(50, area.w - 4)))):style(ui.Style():dim()) }),
		ui.Line(""),
	}
	for _, txt in ipairs(lines_body) do
		table.insert(lines, ui.Line({ ui.Span("  " .. txt) }))
	end
	ya.preview_widget(job, { ui.Text(lines):area(area):wrap(ui.Wrap.YES) })
end

local function render_slice(job, all_lines)
	local limit = math.max(1, job.area.h)
	local total = #all_lines
	local skip = job.skip or 0

	if skip > 0 and skip >= total then
		ya.emit("peek", {
			math.max(0, total - limit),
			only_if = job.file.url,
			upper_bound = true,
		})
		return
	end

	local start_idx = skip + 1
	local end_idx = math.min(total, skip + limit)
	local out = {}
	for i = start_idx, end_idx do
		local ln = all_lines[i] or ""
		if i == 1 then
			table.insert(out, ui.Line({ ui.Span(ln):style(ui.Style():fg("cyan"):bold()) }))
		elseif i == 2 then
			table.insert(out, ui.Line({ ui.Span(ln):style(ui.Style():dim()) }))
		else
			table.insert(out, ui.Line(ln))
		end
	end

	ya.preview_widget(job, { ui.Text(out):area(job.area) })
end

function M:peek(job)
	local url_str = tostring(job.file.url)
	local cha = job.file.cha
	local len = (cha and tonumber(cha.len)) or 0
	local mtime = (cha and math.floor(tonumber(cha.mtime) or 0)) or 0
	local name = tostring(job.file.name or url_str:match("([^/\\]+)$") or "Documento")

	if len == 0 then
		return render_notice(job, "Documento vacío", { name, "Sin contenido (0 bytes)." })
	end

	local is_cloud = is_cloud_or_network(url_str)
	local max_bytes = is_cloud and MAX_CLOUD_BYTES or MAX_LOCAL_BYTES
	if len > max_bytes then
		return render_notice(job, "Vista previa omitida por tamaño", {
			"Archivo: " .. name,
			"Tamaño: " .. format_size(len),
			is_cloud and "Protección Cloud activa en G:/H: (límite 5 MB)." or "Supera el límite de previsualización rápida (25 MB).",
			"Pulsa Enter o O para abrirlo con su aplicación.",
		})
	end

	local width = math.max(32, math.min(120, (job.area and job.area.w or 60) - 2))
	local epoch = get_epoch()
	local cache_key = string.format("%s|%d|%d|%d|%d", url_str, mtime, len, width, epoch)

	local cached = get_cache_entry(cache_key)
	if cached then
		return render_slice(job, cached)
	end

	if (job.skip or 0) == 0 then
		ya.sleep(0.08)
	end

	local safe_path = resolve_safe_path(url_str)
	local ext = (name:match("%.([^%.]+)$") or ""):lower()

	local args = {
		"-t", "plain",
		"--wrap=auto",
		"--columns=" .. tostring(width),
		safe_path,
	}

	local output, err = Command(get_pandoc_exe())
		:arg(args)
		:stdin(Command.NULL)
		:stdout(Command.PIPED)
		:stderr(Command.PIPED)
		:output()

	if not output or not output.status or not output.status.success then
		local detail = err and tostring(err) or (output and output.stderr or "Error al convertir con pandoc")
		return render_notice(job, "No se pudo previsualizar (" .. ext:upper() .. ")", {
			name,
			detail:sub(1, 220),
			"Pulsa Enter o O para abrirlo con Word / visor predeterminado.",
		})
	end

	local header = string.format("󰈙 %s  (%s · %s)", name, ext:upper(), format_size(len))
	local sep = string.rep("─", math.min(width, 60))
	local all_lines = { header, sep, "" }

	local raw = (output.stdout or ""):gsub("\r\n", "\n"):gsub("\r", "\n"):gsub("\t", "  ")
	for line in (raw .. "\n"):gmatch("(.-)\n") do
		table.insert(all_lines, line)
		if #all_lines >= 2500 then
			table.insert(all_lines, "")
			table.insert(all_lines, "... [Vista previa truncada a 2500 líneas — abre el documento para ver el resto]")
			break
		end
	end

	set_cache_entry(cache_key, all_lines)
	return render_slice(job, all_lines)
end

function M:seek(job)
	local h = cx.active.current.hovered
	if not h or h.url ~= job.file.url then
		return
	end
	ya.emit("peek", {
		math.max(0, cx.active.preview.skip + (job.units or 0)),
		only_if = job.file.url,
	})
end

return M
