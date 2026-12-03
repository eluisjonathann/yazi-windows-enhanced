--- @since 26.5.6
--- Previsualizador de PDF compatible con rutas largas (>260 caracteres) en Windows.
--- Para rutas normales delega al previsualizador nativo `pdf`; para rutas largas usa `\\?\` con pdftoppm.

local M = {}

local function to_extended_win_path(raw_path)
	local p = tostring(raw_path or ""):gsub("/", "\\")
	if p:sub(1, 4) == "\\\\?\\" then
		return p
	end
	if p:sub(1, 2) == "\\\\" then
		return "\\\\?\\UNC\\" .. p:sub(3)
	end
	if p:match("^%a:\\") then
		return "\\\\?\\" .. p
	end
	return p
end

local function is_long_path(job)
	local p = tostring(job.file.path or job.file.url or "")
	return #p >= 240
end

function M:peek(job)
	if not is_long_path(job) then
		local ok, builtin = pcall(require, "pdf")
		if ok and builtin and builtin.peek then
			return builtin:peek(job)
		end
	end

	local cache = ya.file_cache(job)
	if not cache then
		return
	end

	if not fs.cha(cache) then
		local ok, err = self:preload(job)
		if not ok then
			if err then
				ya.preview_widget(job, {
					ui.Text(tostring(err)):area(job.area):wrap(ui.Wrap.YES),
				})
			end
			return
		end
	end

	if fs.cha(cache) then
		ya.image_show(cache, job.area)
		ya.preview_widget(job, {})
	end
end

function M:seek(job)
	local ok, builtin = pcall(require, "pdf")
	if ok and builtin and builtin.seek then
		return builtin:seek(job)
	end

	local h = cx.active.current.hovered
	if h and h.url == job.file.url then
		local step = rt and rt.preview and rt.preview.skip or 1
		ya.emit("peek", {
			math.max(0, cx.active.preview.skip + (job.units or 0) * step),
			only_if = job.file.url,
		})
	end
end

function M:preload(job)
	if not is_long_path(job) then
		local ok, builtin = pcall(require, "pdf")
		if ok and builtin and builtin.preload then
			return builtin:preload(job)
		end
	end

	local cache = ya.file_cache(job)
	if not cache then
		return true
	end

	local cha = fs.cha(cache)
	if cha and cha.len > 0 then
		return true
	end

	local page = tostring((job.skip or 0) + 1)
	local pdf_path = to_extended_win_path(job.file.path or job.file.url)
	local cache_str = tostring(cache)
	local tmp_prefix = cache_str .. "_tmp"
	local tmp_png = tmp_prefix .. ".png"

	local output, err = Command("pdftoppm")
		:arg({
			"-singlefile",
			"-f", page,
			"-l", page,
			"-r", "150",
			"-png",
			pdf_path,
			tmp_prefix,
		})
		:output()

	if not output then
		return false, Err("Failed to start `pdftoppm`: %s", err)
	elseif not output.status.success then
		local stderr = tostring(output.stderr or "")
		if stderr:find("Wrong page range", 1, true) or stderr:find("is greater than", 1, true) then
			if (job.skip or 0) > 0 then
				ya.emit("peek", { math.max(0, job.skip - 1), only_if = job.file.url, upper_bound = true })
			end
			return false
		end
		return false, Err("Failed to convert PDF to image, stderr: %s", stderr)
	end

	if fs.cha(Url(tmp_png)) then
		os.remove(cache_str)
		local renamed, ren_err = os.rename(tmp_png, cache_str)
		if not renamed then
			return false, Err("Failed to move PDF preview cache: %s", ren_err)
		end
	end

	return true
end

return M
