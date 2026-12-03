local M = {}

local KB = 1024
local MB = 1024 * KB
local GB = 1024 * MB

-- Caché en memoria para formateo de fechas (evita invocar strftime en cada fotograma de render)
local date_cache = {}
local date_cache_count = 0

local function format_date_cached(time)
	local ts = math.floor(time)
	local bucket = math.floor(ts / 60)
	local cached = date_cache[bucket]
	if cached then
		return cached
	end
	local ok, res = pcall(os.date, "%d/%m/%y %H:%M", ts)
	local str = (ok and type(res) == "string") and res or "--/--/-- --:--"
	if date_cache_count > 2000 then
		date_cache = {}
		date_cache_count = 0
	end
	date_cache[bucket] = str
	date_cache_count = date_cache_count + 1
	return str
end

function Linemode:full_info()
	local file = self and self._file
	if not file then
		return ""
	end

	local cha = file.cha

	-- a) Tamaño dinámico para archivos o conteo de ítems para carpetas
	local size_str = "-"
	if cha and cha.is_dir then
		local active = cx and cx.active
		local hist_fn = active and active.history
		if type(hist_fn) == "function" then
			local ok, folder = pcall(hist_fn, active, file.url)
			if ok and folder and folder.files then
				size_str = string.format("%d items", #folder.files)
			end
		end
	else
		local size = cha and cha.len
		if type(size) ~= "number" then
			local size_fn = file.size
			if type(size_fn) == "function" then
				local ok, s = pcall(size_fn, file)
				if ok and type(s) == "number" then
					size = s
				end
			end
		end
		size = size or 0

		if size == 0 then
			size_str = "0 KB"
		elseif size < MB then
			size_str = string.format("%d KB", math.max(1, math.floor(size / KB + 0.5)))
		elseif size < 1000 * MB then
			size_str = string.format("%.1f MB", size / MB)
		else
			size_str = string.format("%.1f GB", size / GB)
		end
	end

	-- b) Fecha de modificación (DD/MM/AA HH:MM) con caché en memoria
	local date_str = "--/--/-- --:--"
	if cha then
		local time = cha.mtime or cha.btime
		if type(time) == "number" and time > 0 then
			date_str = format_date_cached(time)
		end
	end

	-- Formato alineado de 2 columnas: Tamaño / Ítems | Fecha de modificación
	local formatted = string.format("%8s | %14s", size_str, date_str)

	if ui and ui.Line then
		return ui.Line(formatted)
	end
	return formatted
end

Linemode["full-info"] = Linemode.full_info
Linemode.custom = Linemode.full_info

function M:setup()
end

return M
