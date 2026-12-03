local M = {}

-- Table mapping Windows-1252 single-byte characters (0x80 - 0x9F) to UTF-8
local CP1252_MAP = {
	[0x80] = "\226\130\172", -- €
	[0x82] = "\226\128\154", -- ‚
	[0x83] = "\198\146",     -- ƒ
	[0x84] = "\226\128\158", -- „
	[0x85] = "\226\128\166", -- …
	[0x86] = "\226\128\160", -- †
	[0x87] = "\226\128\161", -- ‡
	[0x88] = "\203\134",     -- ˆ
	[0x89] = "\226\128\176", -- ‰
	[0x8A] = "\197\160",     -- Š
	[0x8B] = "\226\128\185", -- ‹
	[0x8C] = "\197\146",     -- Œ
	[0x8E] = "\197\189",     -- Ž
	[0x91] = "\226\128\152", -- ‘
	[0x92] = "\226\128\153", -- ’
	[0x93] = "\226\128\156", -- “
	[0x94] = "\226\128\157", -- ”
	[0x95] = "\226\128\162", -- •
	[0x96] = "\226\128\147", -- –
	[0x97] = "\226\128\148", -- —
	[0x98] = "\203\156",     -- ˜
	[0x99] = "\226\132\162", -- ™
	[0x9A] = "\197\161",     -- š
	[0x9B] = "\226\128\186", -- ›
	[0x9C] = "\197\147",     -- œ
	[0x9E] = "\197\190",     -- ž
	[0x9F] = "\197\184",     -- Ÿ
}

local function is_valid_utf8(s)
	local len = #s
	local i = 1
	while i <= len do
		local c1 = string.byte(s, i)
		if c1 < 128 then
			i = i + 1
		elseif c1 >= 194 and c1 <= 223 then
			if i + 1 > len then return false end
			local c2 = string.byte(s, i + 1)
			if c2 < 128 or c2 > 191 then return false end
			i = i + 2
		elseif c1 == 224 then
			if i + 2 > len then return false end
			local c2, c3 = string.byte(s, i + 1, i + 2)
			if c2 < 160 or c2 > 191 or c3 < 128 or c3 > 191 then return false end
			i = i + 3
		elseif (c1 >= 225 and c1 <= 236) or (c1 >= 238 and c1 <= 239) then
			if i + 2 > len then return false end
			local c2, c3 = string.byte(s, i + 1, i + 2)
			if c2 < 128 or c2 > 191 or c3 < 128 or c3 > 191 then return false end
			i = i + 3
		elseif c1 == 237 then
			if i + 2 > len then return false end
			local c2, c3 = string.byte(s, i + 1, i + 2)
			if c2 < 128 or c2 > 159 or c3 < 128 or c3 > 191 then return false end
			i = i + 3
		elseif c1 == 240 then
			if i + 3 > len then return false end
			local c2, c3, c4 = string.byte(s, i + 1, i + 3)
			if c2 < 144 or c2 > 191 or c3 < 128 or c3 > 191 or c4 < 128 or c4 > 191 then return false end
			i = i + 4
		elseif c1 >= 241 and c1 <= 243 then
			if i + 3 > len then return false end
			local c2, c3, c4 = string.byte(s, i + 1, i + 3)
			if c2 < 128 or c2 > 191 or c3 < 128 or c3 > 191 or c4 < 128 or c4 > 191 then return false end
			i = i + 4
		elseif c1 == 244 then
			if i + 3 > len then return false end
			local c2, c3, c4 = string.byte(s, i + 1, i + 3)
			if c2 < 128 or c2 > 143 or c3 < 128 or c3 > 191 or c4 < 128 or c4 > 191 then return false end
			i = i + 4
		else
			return false
		end
	end
	return true
end

local function cp1252_to_utf8(s)
	local t = {}
	local len = #s
	for i = 1, len do
		local b = string.byte(s, i)
		if b < 128 then
			t[#t + 1] = string.char(b)
		elseif b >= 128 and b <= 159 then
			t[#t + 1] = CP1252_MAP[b] or string.char(194, b)
		elseif b >= 160 and b <= 191 then
			t[#t + 1] = string.char(194, b)
		else
			t[#t + 1] = string.char(195, b - 64)
		end
	end
	return table.concat(t)
end

local function utf16le_to_utf8(s)
	local t = {}
	local len = #s
	local i = (s:sub(1, 2) == "\255\254") and 3 or 1
	while i + 1 <= len do
		local b1, b2 = string.byte(s, i, i + 1)
		local cp = b1 + b2 * 256
		i = i + 2
		if cp >= 0xD800 and cp <= 0xDBFF and i + 1 <= len then
			local b3, b4 = string.byte(s, i, i + 1)
			local low = b3 + b4 * 256
			if low >= 0xDC00 and low <= 0xDFFF then
				i = i + 2
				cp = 0x10000 + (cp - 0xD800) * 1024 + (low - 0xDC00)
			end
		end

		if cp < 128 then
			t[#t + 1] = string.char(cp)
		elseif cp < 2048 then
			local c1 = 192 + math.floor(cp / 64)
			local c2 = 128 + (cp % 64)
			t[#t + 1] = string.char(c1, c2)
		elseif cp < 65536 then
			local c1 = 224 + math.floor(cp / 4096)
			local c2 = 128 + (math.floor(cp / 64) % 64)
			local c3 = 128 + (cp % 64)
			t[#t + 1] = string.char(c1, c2, c3)
		else
			local c1 = 240 + math.floor(cp / 262144)
			local c2 = 128 + (math.floor(cp / 4096) % 64)
			local c3 = 128 + (math.floor(cp / 64) % 64)
			local c4 = 128 + (cp % 64)
			t[#t + 1] = string.char(c1, c2, c3, c4)
		end
	end
	return table.concat(t)
end

local function utf16be_to_utf8(s)
	local t = {}
	local len = #s
	local i = (s:sub(1, 2) == "\254\255") and 3 or 1
	while i + 1 <= len do
		local b1, b2 = string.byte(s, i, i + 1)
		local cp = b1 * 256 + b2
		i = i + 2
		if cp >= 0xD800 and cp <= 0xDBFF and i + 1 <= len then
			local b3, b4 = string.byte(s, i, i + 1)
			local low = b3 * 256 + b4
			if low >= 0xDC00 and low <= 0xDFFF then
				i = i + 2
				cp = 0x10000 + (cp - 0xD800) * 1024 + (low - 0xDC00)
			end
		end

		if cp < 128 then
			t[#t + 1] = string.char(cp)
		elseif cp < 2048 then
			local c1 = 192 + math.floor(cp / 64)
			local c2 = 128 + (cp % 64)
			t[#t + 1] = string.char(c1, c2)
		elseif cp < 65536 then
			local c1 = 224 + math.floor(cp / 4096)
			local c2 = 128 + (math.floor(cp / 64) % 64)
			local c3 = 128 + (cp % 64)
			t[#t + 1] = string.char(c1, c2, c3)
		else
			local c1 = 240 + math.floor(cp / 262144)
			local c2 = 128 + (math.floor(cp / 4096) % 64)
			local c3 = 128 + (math.floor(cp / 64) % 64)
			local c4 = 128 + (cp % 64)
			t[#t + 1] = string.char(c1, c2, c3, c4)
		end
	end
	return table.concat(t)
end

local function prepare_markdown_file(job)
	local url_str = tostring(job.file.url)
	local f = io.open(url_str, "rb")
	if not f then
		return url_str
	end
	local raw = f:read("*a")
	f:close()

	if not raw or #raw == 0 then
		return url_str
	end

	local utf8_content = nil
	if raw:sub(1, 3) == "\239\187\191" then
		-- UTF-8 with BOM: strip BOM
		local stripped = raw:sub(4)
		if is_valid_utf8(stripped) then
			utf8_content = stripped
		else
			utf8_content = cp1252_to_utf8(stripped)
		end
	elseif raw:sub(1, 2) == "\255\254" then
		-- UTF-16 LE
		utf8_content = utf16le_to_utf8(raw)
	elseif raw:sub(1, 2) == "\254\255" then
		-- UTF-16 BE
		utf8_content = utf16be_to_utf8(raw)
	elseif not is_valid_utf8(raw) then
		-- Non-UTF-8 (ANSI / Windows-1252 / ISO-8859-1)
		utf8_content = cp1252_to_utf8(raw)
	end

	if utf8_content then
		local cache = ya.file_cache(job)
		local cache_path = cache and (tostring(cache) .. "_utf8.md")
		if not cache_path then
			local temp_dir = os.getenv("TEMP") or os.getenv("TMP") or "."
			local hash_name = ya.hash and ya.hash(url_str) or "preview"
			cache_path = temp_dir .. "\\yazi_glow_" .. hash_name .. ".md"
		end

		local out_f = io.open(cache_path, "wb")
		if not out_f and cache then
			local temp_dir = os.getenv("TEMP") or os.getenv("TMP") or "."
			local hash_name = ya.hash and ya.hash(url_str) or "preview"
			cache_path = temp_dir .. "\\yazi_glow_" .. hash_name .. ".md"
			out_f = io.open(cache_path, "wb")
		end

		if out_f then
			out_f:write(utf8_content)
			out_f:close()
			return cache_path
		end
	end

	return url_str
end

local EMPTY_FILE_HEADER = {
	[[▄▀█ █▀█ █▀▀ █░█ █ █░█ █▀█]],
	[[█▀█ █▀▄ █▄▄ █▀█ █ ▀▄▀ █▄█]],
}

local EMPTY_BANNER_BIG = {
	[[██╗   ██╗ █████╗  ██████╗██╗ ██████╗ ]],
	[[██║   ██║██╔══██╗██╔════╝██║██╔═══██╗]],
	[[██║   ██║███████║██║     ██║██║   ██║]],
	[[╚██╗ ██╔╝██╔══██║██║     ██║██║   ██║]],
	[[ ╚████╔╝ ██║  ██║╚██████╗██║╚██████╔╝]],
	[[  ╚═══╝  ╚═╝  ╚═╝ ╚═════╝╚═╝ ╚═════╝ ]],
}

local EMPTY_BANNER_SMALL = {
	[[█░█ ▄▀█ █▀▀ █ █▀█]],
	[[▀▄▀ █▀█ █▄▄ █ █▄█]],
}

local function render_empty_markdown(job)
	local area = job.area
	local use_big = (area.w >= 38)
	local banner = use_big and EMPTY_BANNER_BIG or EMPTY_BANNER_SMALL

	local lines = {}
	local total_h = #EMPTY_FILE_HEADER + #banner + 4
	local top_pad = math.max(1, math.floor((area.h - total_h) / 2))

	for _ = 1, top_pad do
		table.insert(lines, ui.Line(""))
	end

	for _, text in ipairs(EMPTY_FILE_HEADER) do
		table.insert(lines, ui.Line({
			ui.Span(text):style(ui.Style():fg("magenta"):bold())
		}))
	end

	table.insert(lines, ui.Line(""))

	for _, text in ipairs(banner) do
		table.insert(lines, ui.Line({
			ui.Span(text):style(ui.Style():fg("cyan"):bold())
		}))
	end

	table.insert(lines, ui.Line(""))
	table.insert(lines, ui.Line({
		ui.Span("  SIN CONTENIDO  ·  0 BYTES"):style(ui.Style():fg("yellow"):bold())
	}))

	ya.preview_widget(job, {
		ui.Text(lines):area(area):align(ui.Align.CENTER),
	})
end

local get_render_env = ya.sync(function(_, cache_key)
	_G.YAZI_GLOW_CACHE = _G.YAZI_GLOW_CACHE or {}
	local style = (_G.YAZI_WINDOWS_IS_LIGHT == true) and "light" or "dark"
	local epoch = _G.YAZI_PREVIEW_EPOCH or 0
	local cached = cache_key and _G.YAZI_GLOW_CACHE[cache_key] or nil
	return style, epoch, cached
end)

local save_glow_cache = ya.sync(function(_, cache_key, lines)
	_G.YAZI_GLOW_CACHE = _G.YAZI_GLOW_CACHE or {}
	_G.YAZI_GLOW_CACHE_ORDER = _G.YAZI_GLOW_CACHE_ORDER or {}
	if not _G.YAZI_GLOW_CACHE[cache_key] then
		table.insert(_G.YAZI_GLOW_CACHE_ORDER, cache_key)
		if #_G.YAZI_GLOW_CACHE_ORDER > 25 then
			local oldest = table.remove(_G.YAZI_GLOW_CACHE_ORDER, 1)
			if oldest then
				_G.YAZI_GLOW_CACHE[oldest] = nil
			end
		end
	end
	_G.YAZI_GLOW_CACHE[cache_key] = lines
end)

local function render_cached_slice(job, all_lines)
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
	local slice = {}
	for idx = start_idx, end_idx do
		slice[#slice + 1] = all_lines[idx]
	end
	local content = table.concat(slice, "\n"):gsub("\t", "  ")
	ya.preview_widget(job, { ui.Text.parse(content):area(job.area) })
end

function M:peek(job)
	-- Si el archivo markdown esta vacio, mostrar banner gigante de vacio
	if job.file.cha and job.file.cha.len == 0 then
		return render_empty_markdown(job)
	end

	-- For large markdown files (>150 KB), fallback to fast native code previewer
	if job.file.cha and job.file.cha.len > 150000 then
		return require("code"):peek(job)
	end

	local preview_width = job.area and job.area.w or 55
	local url_str = tostring(job.file.url)
	local mtime = (job.file.cha and math.floor(tonumber(job.file.cha.mtime) or 0)) or 0
	local len = (job.file.cha and tonumber(job.file.cha.len)) or 0

	local style, epoch = get_render_env(nil)
	local cache_key = string.format("%s|%d|%d|%d|%s|%d", url_str, mtime, len, preview_width, style, epoch)
	local _, _, cached_lines = get_render_env(cache_key)
	if cached_lines then
		return render_cached_slice(job, cached_lines)
	end

	-- Debounce ligero al aterrizar en un .md para no lanzar glow en navegacion rapida
	if (job.skip or 0) == 0 then
		ya.sleep(0.04)
	end

	local target_file = prepare_markdown_file(job)

	local output, _ = Command("glow")
		:arg("--style")
		:arg(style)
		:arg("--width")
		:arg(tostring(preview_width))
		:arg(target_file)
		:env("CLICOLOR_FORCE", "1")
		:stdin(Command.NULL)
		:stdout(Command.PIPED)
		:stderr(Command.PIPED)
		:output()

	if not output or not output.status or not output.status.success then
		return require("code"):peek(job)
	end

	local raw_out = (output.stdout or ""):gsub("\r\n", "\n"):gsub("\r", "\n")
	local all_lines = {}
	for ln in (raw_out .. "\n"):gmatch("(.-)\n") do
		all_lines[#all_lines + 1] = ln
	end
	if #all_lines > 0 and all_lines[#all_lines] == "" then
		table.remove(all_lines, #all_lines)
	end

	save_glow_cache(cache_key, all_lines)
	return render_cached_slice(job, all_lines)
end

function M:seek(job)
	local h = cx.active.current.hovered
	if not h or h.url ~= job.file.url then
		return
	end
	ya.emit('peek', {
		math.max(0, cx.active.preview.skip + job.units),
		only_if = job.file.url,
	})
end

return M
