local M = {}

function Linemode:full_info()
	if not self or not self._file then
		return ui and ui.Line and ui.Line("") or ""
	end

	local file = self._file
	local cha = file.cha

	-- a) Tamaño dinámico para archivos o conteo de ítems para carpetas
	local size_str = "-"
	if cha and cha.is_dir then
		local count = nil
		if cx and cx.active and type(cx.active.history) == "function" then
			local ok, folder = pcall(function() return cx.active:history(file.url) end)
			if ok and folder and folder.files then
				count = #folder.files
			end
		end
		if count ~= nil then
			size_str = string.format("%d items", count)
		else
			size_str = "-"
		end
	else
		local size = nil
		if type(file.size) == "function" then
			local ok, s = pcall(function() return file:size() end)
			if ok and type(s) == "number" then
				size = s
			end
		end
		if not size and cha and cha.len and type(cha.len) == "number" then
			size = cha.len
		end
		size = size or 0

		local KB = 1024
		local MB = 1024 * KB
		local GB = 1024 * MB

		if size < MB then
			size_str = string.format("%d KB", math.floor(size / KB + 0.5))
		elseif size < 1000 * MB then
			size_str = string.format("%.1f MB", size / MB)
		else
			size_str = string.format("%.1f GB", size / GB)
		end
	end

	-- b) Fecha de modificación (DD/MM/AA HH:MM) con fallback mtime/btime
	local date_str = "--/--/-- --:--"
	if cha then
		local time = cha.mtime or cha.btime
		if time and type(time) == "number" and time > 0 then
			local ok, res = pcall(os.date, "%d/%m/%y %H:%M", math.floor(time))
			if ok and type(res) == "string" then
				date_str = res
			end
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
