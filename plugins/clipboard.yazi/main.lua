--- @since 25.12.29

---@class ClipboardJobArgs
---@field action string
---@field notify_unknown_display_server? boolean

---@class ClipboardJob
---@field args ClipboardJobArgs

---@class ClipboardRunCommandOpts
---@field capture_output? boolean
---@field stdout? Stdio
---@field stderr? Stdio
---@field allow_failure? boolean

---@alias ClipboardDisplayServer "x11"|"wayland"|"unknown"
---@alias ClipboardConflictChoice "overwrite"|"rename"|"skip"

local function write_shared_clip_state(mode, count)
	local tmp = os.getenv("TEMP")
	if not tmp then return end
	local f = io.open(tmp .. "\\yazi_clip_shared.txt", "wb")
	if f then
		f:write(string.format("%s|%d|%d\n", mode or "none", tonumber(count) or 0, os.time()))
		f:close()
	end
end

---@param state table
---@return string[]
local get_yanked_paths = ya.sync(function(state)
	local paths = {}

	-- 1. If visual selection exists in active tab
	if cx and cx.active and cx.active.selected then
		for k, v in pairs(cx.active.selected) do
			local url = (type(k) == "userdata" and k) or (type(v) == "userdata" and v) or v.url or (type(k) == "string" and k) or v
			local p = tostring(url)
			if p and p ~= "" and p ~= "true" and p ~= "false" then
				table.insert(paths, p)
			end
		end
		if #paths > 0 then
			return paths
		end
	end

	-- 2. Check cx.yanked
	if cx and cx.yanked then
		for k, v in pairs(cx.yanked) do
			local url = (type(k) == "userdata" and k) or (type(v) == "userdata" and v) or v.url or (type(k) == "string" and k) or v
			local p = tostring(url)
			if p and p ~= "" and p ~= "true" and p ~= "false" then
				table.insert(paths, p)
			end
		end
		if #paths > 0 then
			return paths
		end
	end

	-- 3. If no yanked/selected paths, fallback to current hovered file
	if cx and cx.active and cx.active.current and cx.active.current.hovered then
		table.insert(paths, tostring(cx.active.current.hovered.url))
	end

	return paths
end)

---@param state table
---@return string
local get_cwd = ya.sync(function(state)
	return tostring(cx.active.current.cwd)
end)

local get_internal_yanked = ya.sync(function(state)
	local paths = {}
	local is_cut = false
	if cx and cx.yanked then
		pcall(function()
			is_cut = cx.yanked.is_cut or false
		end)
		pcall(function()
			for k, v in pairs(cx.yanked) do
				local url = (type(k) == "userdata" and k) or (type(v) == "userdata" and v) or (type(v) == "table" and v.url) or (type(k) == "string" and k) or v
				local p = tostring(url)
				if p and p ~= "" and p ~= "true" and p ~= "false" then
					table.insert(paths, p)
				end
			end
		end)
	end
	return { paths = paths, is_cut = is_cut }
end)

---@class ClipboardPlugin
---@field notify_unknown_display_server boolean
local M = {
	notify_unknown_display_server = false,
}

function M:get_exe_path()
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

local show_conflict_modal = ya.sync(function(_, modal_data)
	_G.YAZI_CONFLICT_MODAL = modal_data
	if ui and ui.render then
		ui.render()
	else
		ya.render()
	end
end)

local move_conflict_modal = ya.sync(function(_, delta)
	local m = _G.YAZI_CONFLICT_MODAL
	if not m or not m.options or #m.options == 0 then
		return 1
	end
	local count = #m.options
	m.cursor = ((m.cursor - 1 + delta) % count) + 1
	if ui and ui.render then
		ui.render()
	else
		ya.render()
	end
	return m.cursor
end)

local close_conflict_modal = ya.sync(function()
	if _G.YAZI_CONFLICT_MODAL then
		_G.YAZI_CONFLICT_MODAL = nil
		if ui and ui.render then
			ui.render()
		else
			ya.render()
		end
	end
end)

local clear_shared_cache_sync = ya.sync(function()
	if _G.YAZI_CLEAR_SHARED_CLIP_CACHE then
		_G.YAZI_CLEAR_SHARED_CLIP_CACHE()
	end
	if ui and ui.render then
		ui.render()
	else
		ya.render()
	end
end)

local function parse_action(job)
	if not job or not job.args then return nil end
	if job.args.action then return job.args.action end
	if type(job.args) == "table" then
		for _, v in ipairs(job.args) do
			local str = tostring(v)
			local act = str:match("%-%-action=([%w_]+)") or str:match("^%-%-([%w_]+)") or str:match("^([%w_]+)$")
			if act == "copy" or act == "cut" or act == "paste" or act == "jump" or act == "goto" or act == "clear_shared" then
				return act
			end
		end
	end
	return nil
end

-- Desactivado el volcado sincrónico a disco por cada tecla para máxima fluidez
local function log_debug(_) end

---@param job ClipboardJob
---@return nil
function M:entry(job)
	self.notify_unknown_display_server = job.args and job.args.notify_unknown_display_server or false

	local action = parse_action(job)

	if action == "copy" then
		return self:copy(false)
	elseif action == "cut" then
		return self:copy(true)
	elseif action == "paste" then
		local ok, err = pcall(function()
			return self:paste()
		end)
		close_conflict_modal()
		if not ok then
			ya.err("Clipboard", "Fatal paste error", tostring(err))
			return self:notify_error("Error crítico al pegar: " .. tostring(err))
		end
	elseif action == "jump" or action == "goto" then
		local ok, err = pcall(function()
			return self:jump()
		end)
		if not ok then
			ya.err("Clipboard", "Fatal jump error", tostring(err))
			return self:notify_error("Error al ir a la ruta del portapapeles: " .. tostring(err))
		end
	elseif action == "clear_shared" then
		write_shared_clip_state("none", 0)
		clear_shared_cache_sync()
		return
	else
		return self:notify_error("Unknown action: " .. tostring(action or (job.args and job.args.action)))
	end
end

---@param is_cut? boolean
---@return nil
function M:copy(is_cut)
	local display_server = "unknown"
	if ya.target_os() == "linux" then
		display_server = self:linux_display_server()
	end
	ya.dbg("Clipboard", "os", ya.target_os(), "display_server", display_server)

	local paths = get_yanked_paths()
	log_debug("M:copy paths count: " .. #paths .. ", first: " .. tostring(paths[1]))
	ya.dbg("Clipboard", "files", paths)
	if #paths == 0 then
		log_debug("No files to copy")
		return self:notify_error("No files to copy")
	end

	local cmd, err = nil, nil
	local args = paths
	if ya.target_os() == "linux" then
		cmd, err = self:copy_linux_cmd()
		if cmd then
			args = {}
			for _, p in ipairs(paths) do
				table.insert(args, self:path_to_file_uri(p))
			end
		end
	elseif ya.target_os() == "macos" then
		cmd, err = self:copy_macos_cmd()
	elseif ya.target_os() == "windows" then
		cmd, err = self:copy_windows_cmd(args)
	else
		err = "Unsupported OS: " .. ya.target_os()
	end
	if err == "Unknown display server" then
		ya.dbg("Clipboard", "Unknown display server detected")
		if not self.notify_unknown_display_server then
			return
		end
	end
	if err then
		log_debug("Copy failed prep: " .. tostring(err))
		ya.err("Clipboard", "Copy failed", err)
		return self:notify_error("Copy failed: " .. err)
	end

	ya.dbg("Clipboard", "cmd", cmd)

	if ya.target_os() == "windows" then
		local exe_path = self:get_exe_path()
		local mode_arg = is_cut and "cut-file" or "copy-file"
		log_debug("Spawning exe: " .. exe_path .. " with " .. mode_arg .. " and temp: " .. tostring(cmd))
		local child, spawn_err = Command(exe_path):arg(mode_arg):arg(cmd):stderr(Command.PIPED):spawn()
		if spawn_err or not child then
			pcall(os.remove, cmd)
			log_debug("spawn error: " .. tostring(spawn_err))
			return self:notify_error("Failed to spawn yazi-clip: " .. tostring(spawn_err))
		end
		local output, wait_err = child:wait_with_output()
		pcall(os.remove, cmd)
		if not output or not output.status or not output.status.success then
			local err_detail = (output and output.stderr and output.stderr ~= "") and output.stderr or tostring(wait_err or "exit != 0")
			log_debug("yazi-clip copy/cut failed: " .. err_detail)
			return self:notify_error("Error en portapapeles de Windows: " .. err_detail)
		end
		log_debug("Copy finished for: " .. tostring(paths[1]))
		write_shared_clip_state(is_cut and "cut" or "copy", #paths)
		local fname = paths[1]:gsub("[\\/]+$", ""):match("([^\\/]+)$") or paths[1]
		local info = #paths == 1 and fname or (#paths .. " archivos")
		ya.notify({
			title = "Portapapeles",
			content = (is_cut and "Cortado: " or "Copiado: ") .. info,
			timeout = 2.5,
			level = "info",
		})
		return
	end

	local sh_args = { "-c", cmd, "--" }
	for _, arg in ipairs(args) do
		table.insert(sh_args, arg)
	end

	local run_opts = nil
	if ya.target_os() == "linux" and self:linux_display_server() == "wayland" then
		run_opts = {
			capture_output = false,
			stdout = Command.NULL,
			stderr = Command.NULL,
		}
	end
	local _, err = self:run_command("sh", sh_args, run_opts)
	if err then
		return self:notify_error(err)
	end
end

---@return string? cmd
---@return string? err
function M:copy_linux_cmd()
	if self:linux_display_server() == "x11" then
		return self:copy_x11_cmd()
	elseif self:linux_display_server() == "wayland" then
		return self:copy_wayland_cmd()
	else
		return nil, "Unknown display server"
	end
end

---@return string cmd
---@return nil err
function M:copy_macos_cmd()
	local cmd = [[osascript - "$@" <<END_SCRIPT
use framework "Foundation"
use framework "AppKit"
use scripting additions

on run argv
  set pasteboard to (current application's NSPasteboard's generalPasteboard())
  pasteboard's clearContents()

  set urlArray to (current application's NSMutableArray's array())
  repeat with path in argv
    set nsPath to (current application's NSString's stringWithString_(path))
    set nsURL to (current application's |NSURL|'s fileURLWithPath_(nsPath))
    (urlArray's addObject_(nsURL))
  end repeat
  pasteboard's writeObjects_(urlArray)

  set previousDelimiters to AppleScript's text item delimiters
  set AppleScript's text item delimiters to linefeed
  set joinedPaths to (argv as text)
  set AppleScript's text item delimiters to previousDelimiters

  set joinedString to (current application's NSString's stringWithString_(joinedPaths))
  pasteboard's setString_forType_(joinedString, current application's NSPasteboardTypeString)
end run
END_SCRIPT]]
	return cmd, nil
end

---@return ClipboardDisplayServer
function M:linux_display_server()
	local xdg_session_type = os.getenv("XDG_SESSION_TYPE")
	if xdg_session_type == "wayland" or xdg_session_type == "x11" then
		return xdg_session_type
	end
	if os.getenv("WAYLAND_DISPLAY") then
		return "wayland"
	end
	if os.getenv("DISPLAY") then
		return "x11"
	end

	return "unknown"
end

---@param program string
---@param args? string|string[]
---@param opts? ClipboardRunCommandOpts
---@return Output? output
---@return string? err
function M:run_command(program, args, opts)
	opts = opts or {}
	local cmd = Command(program)
	if args then
		if type(args) == "table" then
			cmd = cmd:args(args)
		else
			cmd = cmd:arg(args)
		end
	end

	local output, err
	if opts.capture_output == false then
		if opts.stdout then
			cmd = cmd:stdout(opts.stdout)
		end
		if opts.stderr then
			cmd = cmd:stderr(opts.stderr)
		end

		local child
		child, err = cmd:spawn()
		if not err then
			local status
			status, err = child:wait()
			if not err then
				output = { status = status, stdout = "", stderr = "" }
			end
		end
	else
		output, err = cmd:output()
	end

	if err then
		ya.err("Clipboard", program .. " failed", err)
		return nil, "Run command failed: " .. tostring(err)
	end

	local status = output and output.status
	if status and status.success then
		return output, nil
	end
	if opts.allow_failure then
		return output, nil
	end
	if output then
		ya.err("Clipboard", program .. " failed", status and status.code, output.stdout, output.stderr)
	end
	return nil, "Run command failed: " .. program .. " exited with code " .. tostring(status and status.code)
end

---@return string? cmd
---@return string? err
function M:copy_x11_cmd()
	return [[printf '%s\r\n' "$@" | xclip -i -selection clipboard -t text/uri-list]], nil
end

---@return string? cmd
---@return string? err
function M:copy_wayland_cmd()
	return [[printf '%s\r\n' "$@" | wl-copy -t text/uri-list]], nil
end

---@param paths string[]
---@return string? cmd
---@return string? err
function M:copy_windows_cmd(paths)
	local tmp = os.getenv("TEMP") .. "\\clipboard_yazi_" .. os.time() .. "_" .. math.random(100000, 999999) .. ".txt"
	local f = io.open(tmp, "wb")
	if not f then
		return nil, "Failed to create temp file: " .. tmp
	end
	for _, p in ipairs(paths) do
		local clean_p = p
		if clean_p:match("^file://") then
			clean_p = clean_p:gsub("^file:///", ""):gsub("^file://", ""):gsub("%%(%x%x)", function(hex)
				return string.char(tonumber(hex, 16))
			end)
			clean_p = clean_p:gsub("^/+", "")
		end
		clean_p = clean_p:gsub("/", "\\")
		f:write(clean_p .. "\r\n")
	end
	f:close()

	return tmp, nil
end

---@return nil
function M:paste()
	log_debug("M:paste entered")
	local win_paths, win_cut, err = nil, false, nil
	if ya.target_os() == "linux" then
		win_paths, err = self:paste_linux()
	elseif ya.target_os() == "macos" then
		win_paths, err = self:paste_macos()
	elseif ya.target_os() == "windows" then
		win_paths, win_cut, err = self:paste_windows()
	else
		err = "Unsupported OS: " .. ya.target_os()
	end
	if not self.notify_unknown_display_server and err == "Unknown display server" then
		return
	end
	if err then
		return self:notify_error("Paste failed: " .. err)
	end

	local internal = get_internal_yanked()
	local internal_paths = internal and internal.paths or {}
	local internal_cut = internal and internal.is_cut or false

	local paths = win_paths
	local is_cut = false

	if win_paths and #win_paths > 0 then
		paths = win_paths
		if win_cut then
			is_cut = true
		else
			-- If win_cut is false, only fallback to internal_cut if internal_paths matches win_paths
			if internal_cut and #internal_paths > 0 then
				local match_all = true
				local int_set = {}
				for _, ip in ipairs(internal_paths) do
					int_set[ip:gsub("[/\\]", "/"):lower():gsub("/+$", "")] = true
				end
				for _, wp in ipairs(win_paths) do
					local norm_wp = wp:gsub("[/\\]", "/"):lower():gsub("/+$", "")
					if not int_set[norm_wp] then
						match_all = false
						break
					end
				end
				if match_all then
					is_cut = true
				end
			end
		end
	else
		paths = internal_paths
		is_cut = internal_cut
	end

	log_debug(string.format("paste start: paths=%d, win_cut=%s, int_cut=%s, is_cut=%s",
		paths and #paths or 0, tostring(win_cut), tostring(internal_cut), tostring(is_cut)
	))

	if not paths or #paths == 0 then
		ya.notify({
			title = "Portapapeles",
			content = "No hay archivos en el portapapeles",
			timeout = 2.5,
			level = "warn",
		})
		return
	end

	ya.dbg("Clipboard", "paste paths", paths)

	local cwd_url = Url(get_cwd())
	local plan = {}
	local conflict_count = 0
	local seen = {}

	for _, src in ipairs(paths) do
		local clean_src = tostring(src):gsub("[\\/]+$", "")
		local norm_key = clean_src:lower()
		if not seen[norm_key] and clean_src ~= "" then
			seen[norm_key] = true
			local name = clean_src:match("([^\\/]+)$")
			if name then
				local dest_url = cwd_url:join(name)
				local dest = tostring(dest_url)
				local exists = fs.cha(dest_url) ~= nil

				local norm_src = clean_src:gsub("[/\\]", "/"):lower():gsub("/+$", "")
				local norm_dest = dest:gsub("[/\\]", "/"):lower():gsub("/+$", "")
				local is_same_file = (norm_src == norm_dest)

				local is_same_file_cut = false

				if is_same_file and is_cut then
					is_same_file_cut = true
					exists = false
				elseif exists then
					conflict_count = conflict_count + 1
				end

				table.insert(plan, {
					src = clean_src,
					name = name,
					dest_url = dest_url,
					dest = dest,
					exists = exists,
					is_same_file = is_same_file,
					is_same_file_cut = is_same_file_cut,
				})
			end
		end
	end

	if #plan == 0 then
		return
	end

	local batch_action = nil
	if conflict_count > 1 then
		local all_same_file = true
		for _, it in ipairs(plan) do
			if it.exists and not it.is_same_file then
				all_same_file = false
				break
			end
		end
		batch_action = self:prompt_batch_conflict(conflict_count, all_same_file)
		if batch_action == "cancel" then
			ya.notify({
				title = "Portapapeles",
				content = "Operación cancelada",
				timeout = 2,
				level = "info",
			})
			return
		end
	elseif conflict_count == 1 then
		batch_action = "step_by_step"
	end

	local copied = 0
	local skipped = 0
	local same_dir_count = 0
	local errors = {}
	local current_conflict = 0
	local last_target_dest = nil

	for _, item in ipairs(plan) do
		local decision = "proceed"
		local target_dest = item.dest

		if item.is_same_file_cut then
			same_dir_count = same_dir_count + 1
			copied = copied + 1
			goto continue
		elseif item.exists then
			if batch_action == "replace_all" then
				decision = item.is_same_file and "rename" or "replace"
			elseif batch_action == "rename_all" then
				decision = "rename"
			elseif batch_action == "skip_all" then
				decision = "skip"
			elseif batch_action == "step_by_step" then
				current_conflict = current_conflict + 1
				local preview_new_name = self:unique_name(cwd_url, item.name):match("([^\\/]+)$") or (item.name .. "_1")
				decision = self:prompt_single_conflict(item.name, preview_new_name, item.is_same_file, current_conflict, conflict_count)
				if decision == "cancel" then
					ya.notify({
						title = "Portapapeles",
						content = "Operación detenida por el usuario",
						timeout = 2,
						level = "warn",
					})
					break
				end
			end

			if decision == "skip" then
				skipped = skipped + 1
				goto continue
			elseif decision == "rename" then
				target_dest = self:unique_name(cwd_url, item.name)
			elseif decision == "replace" then
				local norm_src = item.src:gsub("[/\\]", "/"):lower():gsub("/+$", "")
				local norm_dest = item.dest:gsub("[/\\]", "/"):lower():gsub("/+$", "")
				if norm_src ~= norm_dest then
					if not self:recycle_path(item.dest) then
						table.insert(errors, item.name .. ": destino bloqueado (no se pudo enviar a Papelera)")
						goto continue
					end
				else
					target_dest = self:unique_name(cwd_url, item.name)
				end
			end
		end

		local norm_src = item.src:gsub("[/\\]", "/"):lower():gsub("/+$", "")
		local norm_target = target_dest:gsub("[/\\]", "/"):lower():gsub("/+$", "")
		local ok, op_err = true, nil

		if norm_src ~= norm_target then
			if is_cut then
				ok, op_err = self:move_path(item.src, target_dest)
			else
				ok, op_err = self:copy_path(item.src, target_dest)
			end
		end

		if ok then
			copied = copied + 1
			last_target_dest = target_dest
		else
			local action_label = is_cut and "move" or "copy"
			ya.err("Clipboard", action_label .. " failed", item.src, tostring(op_err))
			table.insert(errors, item.name .. ": " .. tostring(op_err))
		end
		::continue::
	end

	if is_cut and copied > 0 and ya.target_os() == "windows" then
		local exe_path = self:get_exe_path()
		local clear_child = Command(exe_path):arg("clear"):spawn()
		if clear_child then clear_child:wait() end
		write_shared_clip_state("none", 0)
	end

	if copied > 0 then
		ya.emit("unyank", {})
		ya.emit("refresh", {})
		if last_target_dest then
			ya.emit("reveal", { Url(last_target_dest:gsub("\\", "/")) })
		end
		ya.emit("plugin", { "dir-stats", "silent-refresh" })
	end

	if same_dir_count > 0 and same_dir_count == #plan and is_cut then
		ya.notify({
			title = "Portapapeles",
			content = "El archivo ya se encuentra en este directorio",
			timeout = 2.5,
			level = "info",
		})
	elseif copied > 0 or skipped > 0 then
		local parts = {}
		local action_name = is_cut and "Movido: " or "Pegado: "
		if copied > 0 then
			table.insert(parts, action_name .. copied .. " elemento(s)")
		end
		if skipped > 0 then
			table.insert(parts, "Omitido: " .. skipped .. " elemento(s)")
		end
		ya.notify({
			title = "Portapapeles",
			content = table.concat(parts, ", "),
			timeout = 2.5,
			level = "info",
		})
	end
	if #errors > 0 then
		self:notify_error("Error al pegar:\n" .. table.concat(errors, "\n"))
	end
end

function M:run_interactive_selector(title, subtitle, options, default_cursor)
	local cursor = default_cursor or 1
	local max_len = math.max(#title, #subtitle)
	for _, opt in ipairs(options) do
		local row_len = #(opt.key_hint or "") + #(opt.desc or "") + 6
		if row_len > max_len then
			max_len = row_len
		end
	end

	show_conflict_modal({
		active = true,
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
				table.insert(cands, { on = k, act = "pick", idx = idx })
			end
		end
	end

	while true do
		local picked = ya.which({ cands = cands, silent = true })
		if not picked then
			close_conflict_modal()
			return "cancel"
		end

		local cand = cands[picked]
		if cand.act == "down" then
			cursor = move_conflict_modal(1)
		elseif cand.act == "up" then
			cursor = move_conflict_modal(-1)
		elseif cand.act == "confirm" then
			close_conflict_modal()
			return options[cursor] and options[cursor].value or "cancel"
		elseif cand.act == "pick" and cand.idx and options[cand.idx] then
			close_conflict_modal()
			return options[cand.idx].value
		elseif cand.act == "cancel" then
			close_conflict_modal()
			return "cancel"
		end
	end
end

---@param count integer
---@param all_same_file? boolean
---@return "replace_all"|"rename_all"|"step_by_step"|"skip_all"|"cancel"
function M:prompt_batch_conflict(count, all_same_file)
	local title = string.format("CONFLICTO MULTIPLE (%d ELEMENTOS)", count)
	if all_same_file then
		local subtitle = "Los elementos copiados están en esta misma carpeta:"
		local options = {
			{ key_hint = "[1 / r]", desc = "Duplicar todos con nuevo nombre (_1)", value = "rename_all",   keys = { "1", "r", "n" } },
			{ key_hint = "[2 / u]", desc = "Revisar y decidir uno por uno",        value = "step_by_step", keys = { "2", "u" } },
			{ key_hint = "[3 / o]", desc = "Omitir todos los existentes",          value = "skip_all",     keys = { "3", "o", "s" } },
			{ key_hint = "[4 / c]", desc = "Cancelar operación",                   value = "cancel",       keys = { "4", "c" } },
		}
		return self:run_interactive_selector(title, subtitle, options, 1)
	else
		local subtitle = string.format("Se detectaron %d elementos que ya existen en el destino:", count)
		local options = {
			{ key_hint = "[1 / t]", desc = "Reemplazar todos (enviar actuales a Papelera)", value = "replace_all",  keys = { "1", "t" } },
			{ key_hint = "[2 / r]", desc = "Renombrar todos automáticamente (_1)",          value = "rename_all",   keys = { "2", "r", "n" } },
			{ key_hint = "[3 / u]", desc = "Revisar y decidir uno por uno",                 value = "step_by_step", keys = { "3", "u" } },
			{ key_hint = "[4 / o]", desc = "Omitir todos los duplicados",                   value = "skip_all",     keys = { "4", "o", "s" } },
			{ key_hint = "[5 / c]", desc = "Cancelar operación",                            value = "cancel",       keys = { "5", "c" } },
		}
		return self:run_interactive_selector(title, subtitle, options, 1)
	end
end

---@param name string
---@param preview_new_name string
---@param is_same_file? boolean
---@param current_idx? integer
---@param total_conflicts? integer
---@return "replace"|"rename"|"skip"|"cancel"
function M:prompt_single_conflict(name, preview_new_name, is_same_file, current_idx, total_conflicts)
	local step_tag = (total_conflicts and total_conflicts > 1 and current_idx)
		and string.format(" (%d/%d)", current_idx, total_conflicts)
		or ""

	if is_same_file then
		local title = "DUPLICAR EN LA MISMA CARPETA" .. step_tag
		local subtitle = string.format("'%s' ya se encuentra aquí. ¿Qué deseas hacer?", name)
		local options = {
			{ key_hint = "[1 / n]", desc = string.format("Crear copia como '%s'", preview_new_name), value = "rename", keys = { "1", "n", "r" } },
			{ key_hint = "[2 / o]", desc = "Omitir este elemento",                                   value = "skip",   keys = { "2", "o", "s" } },
			{ key_hint = "[3 / c]", desc = "Cancelar operación",                                     value = "cancel", keys = { "3", "c" } },
		}
		return self:run_interactive_selector(title, subtitle, options, 1)
	else
		local title = "CONFLICTO AL PEGAR" .. step_tag
		local subtitle = string.format("'%s' ya existe en esta carpeta:", name)
		local options = {
			{ key_hint = "[1 / r]", desc = "Reemplazar (enviar existente a Papelera)",             value = "replace", keys = { "1", "r" } },
			{ key_hint = "[2 / n]", desc = string.format("Renombrar como '%s'", preview_new_name), value = "rename",  keys = { "2", "n" } },
			{ key_hint = "[3 / o]", desc = "Omitir este elemento",                                 value = "skip",    keys = { "3", "o", "s" } },
			{ key_hint = "[4 / c]", desc = "Cancelar operación",                                   value = "cancel",  keys = { "4", "c" } },
		}
		return self:run_interactive_selector(title, subtitle, options, 1)
	end
end

---@param cwd_url Url
---@param name string
---@return string
function M:unique_name(cwd_url, name)
	local base, ext = name:match("^(.+)(%.[^.]+)$")
	if not base then
		base = name
		ext = ""
	end
	local i = 1
	while true do
		local candidate = string.format("%s_%d%s", base, i, ext)
		local candidate_url = cwd_url:join(candidate)
		if not fs.cha(candidate_url) then
			return tostring(candidate_url)
		end
		i = i + 1
	end
end

---@param path string
---@return boolean ok
function M:recycle_path(path)
	if not path or path == "" then return false end
	local clean_path = tostring(path):gsub("/", "\\")
	log_debug("recycle_path starting for: " .. clean_path)

	if ya.target_os() == "windows" then
		local exe_path = self:get_exe_path()
		local child, err = Command(exe_path):arg("delete-file"):arg(clean_path):spawn()
		if child then
			local status, wait_err = child:wait()
			log_debug("recycle_path yazi-clip code: " .. tostring(status and status.code or wait_err))
			if status and status.success then
				return true
			end
		else
			log_debug("recycle_path spawn error: " .. tostring(err))
		end

		-- Fallback seguro a PowerShell hacia la Papelera de Reciclaje (Directiva 2)
		local ps_cmd = string.format(
			[[Add-Type -AssemblyName Microsoft.VisualBasic; $p = '%s'; if (Test-Path -LiteralPath $p) { if ((Get-Item -LiteralPath $p) -is [System.IO.DirectoryInfo]) { [Microsoft.VisualBasic.FileIO.FileSystem]::DeleteDirectory($p, 'OnlyErrorDialogs', 'SendToRecycleBin') } else { [Microsoft.VisualBasic.FileIO.FileSystem]::DeleteFile($p, 'OnlyErrorDialogs', 'SendToRecycleBin') } }]],
			clean_path:gsub("'", "''")
		)
		local ps_child, ps_err = Command("powershell.exe"):arg("-NoProfile"):arg("-NonInteractive"):arg("-Command"):arg(ps_cmd):spawn()
		if ps_child then
			local ps_status = ps_child:wait()
			log_debug("recycle_path powershell fallback status: " .. tostring(ps_status and ps_status.code))
			return ps_status and ps_status.success
		end
		return false
	else
		local url = Url(path:gsub("\\", "/"))
		return fs.remove(url)
	end
end

local function get_volume_root(p)
	local s = tostring(p or ""):gsub("/", "\\")
	local drive = s:match("^([A-Za-z]:)")
	if drive then return drive:upper() end
	local unc = s:match("^(\\\\[^\\]+\\[^\\]+)")
	return unc and unc:lower() or ""
end

---@param src string
---@param dest string
---@return boolean ok
---@return string? err
function M:move_path(src, dest)
	local src_url = Url(src:gsub("\\", "/"))
	local dest_url = Url(dest:gsub("\\", "/"))

	-- 1. Intento nativo asíncrono ultra-rápido en Rust Tokio (fs.rename)
	-- En el mismo volumen NTFS, es un renombramiento instantáneo (< 1ms) a nivel MFT.
	local ok, rename_err = fs.rename(src_url, dest_url)
	if ok then
		log_debug(string.format("move_path fs.rename instantaneo ok: %s -> %s", src, dest))
		return true, nil
	end

	log_debug(string.format("fs.rename no pudo completar ('%s' -> '%s'): %s. Probando fallback Win32.", src, dest, tostring(rename_err)))

	-- 2. Fallback de Win32 nativo en C# con yazi-clip.exe move-file (reintentos ante bloqueos transitorios)
	local clip_err = nil
	if ya.target_os() == "windows" then
		local exe_path = self:get_exe_path()
		local child, err = Command(exe_path)
			:arg("move-file")
			:arg(src:gsub("/", "\\"))
			:arg(dest:gsub("/", "\\"))
			:stderr(Command.PIPED)
			:spawn()
		if child then
			local output, wait_err = child:wait_with_output()
			local status = output and output.status
			log_debug("yazi-clip move-file status: " .. tostring(status and status.code or wait_err))
			if status and status.success then
				return true, nil
			end
			local stderr_txt = output and (output.stderr or ""):gsub("%s+$", "") or ""
			if stderr_txt ~= "" then
				clip_err = stderr_txt
			end
		elseif err then
			clip_err = tostring(err)
		end
	end

	-- En el mismo volumen (C:, G:, H:), nunca degradar un fallo de bloqueo a copia + borrado
	local src_root = get_volume_root(src)
	local dest_root = get_volume_root(dest)
	if src_root ~= "" and src_root == dest_root then
		return false, clip_err or tostring(rename_err or "Carpeta o archivo bloqueado por otro proceso")
	end

	-- 3. Fallback seguro entre volúmenes distintos (cross-device): copiar y enviar origen a Papelera
	local copy_ok, copy_err = self:copy_path(src, dest)
	if not copy_ok then
		return false, "Fallo al mover entre unidades: " .. tostring(copy_err)
	end

	if ya.target_os() == "windows" then
		if not self:recycle_path(src) then
			return false, "Copiado al destino, pero no se pudo enviar el origen a Papelera (bloqueado)"
		end
	else
		local cha = fs.cha(src_url)
		local kind = (cha and cha.is_dir) and "dir_all" or "file"
		fs.remove(kind, src_url)
	end

	return true, nil
end

---@param src string
---@param dest string
---@return boolean ok
---@return string? err
function M:copy_path(src, dest)
	local src_url = Url(src:gsub("\\", "/"))
	local dest_url = Url(dest:gsub("\\", "/"))
	local cha, err = fs.cha(src_url)
	if not cha then
		return false, "cannot stat: " .. tostring(err)
	end

	if cha.is_dir then
		return self:copy_dir(src_url, dest_url)
	else
		local ok, copy_err = fs.copy(src_url, dest_url)
		if ok then
			return true, nil
		else
			return false, tostring(copy_err)
		end
	end
end

---@param src_url Url
---@param dest_url Url
---@return boolean ok
---@return string? err
function M:copy_dir(src_url, dest_url)
	if ya.target_os() == "windows" then
		local src_win = tostring(src_url):gsub("/", "\\")
		local dest_win = tostring(dest_url):gsub("/", "\\")
		local child, _ = Command("robocopy")
			:arg({ src_win, dest_win, "/E", "/COPY:DAT", "/DCOPY:DAT", "/MT:8", "/R:0", "/W:0", "/NFL", "/NDL", "/NJH", "/NJS" })
			:stdin(Command.NULL)
			:stdout(Command.NULL)
			:stderr(Command.NULL)
			:spawn()
		if child then
			local status = child:wait()
			-- En robocopy los codigos 0..7 representan copia exitosa sin errores criticos
			if status and status.code and status.code < 8 then
				return true, nil
			end
		end
	end

	local ok, err = fs.create("dir_all", dest_url)
	if not ok then
		return false, "mkdir failed: " .. tostring(err)
	end

	local entries, read_err = fs.read_dir(src_url, {})
	if not entries then
		return false, "read_dir failed: " .. tostring(read_err)
	end

	for _, entry in ipairs(entries) do
		local name = tostring(entry.url):gsub("[\\/]+$", ""):match("([^\\/]+)$")
		if name then
			local child_dest = dest_url:join(name)
			if entry.cha.is_dir then
				local ok, dir_err = self:copy_dir(entry.url, child_dest)
				if not ok then
					return false, dir_err
				end
			else
				local ok, copy_err = fs.copy(entry.url, child_dest)
				if not ok then
					return false, tostring(copy_err)
				end
			end
		end
	end

	return true, nil
end

---@return string[]? paths
---@return string? err
function M:paste_macos()
	local output, err = self:run_command("osascript", {
		"-e",
		[[
use framework "Foundation"
use framework "AppKit"
use scripting additions

set pasteboard to (current application's NSPasteboard's generalPasteboard())
set urlArray to (pasteboard's readObjectsForClasses_options_({current application's |NSURL|}, missing value))

if urlArray is missing value then return ""

set pathList to {}
repeat with u in urlArray
  set end of pathList to (u's |path|() as text)
end repeat

set AppleScript's text item delimiters to (character id 0)
return pathList as text
]],
	})
	if err then
		return nil, err
	end

	local stdout = (output and output.stdout or ""):gsub("%s+$", "")
	if stdout == "" then
		return {}, nil
	end
	local paths = {}
	for path in stdout:gmatch("[^%z]+") do
		local path = path:gsub("%s+$", "")
		if path ~= "" then
			table.insert(paths, path)
		end
	end
	return paths, nil
end

---@return string[]? paths
---@return string? err
function M:paste_linux()
	if self:linux_display_server() == "x11" then
		return self:paste_x11()
	elseif self:linux_display_server() == "wayland" then
		return self:paste_wayland()
	else
		return nil, "Unknown display server"
	end
end

---@return string[]? paths
---@return string? err
function M:paste_x11()
	local output, err = self:run_command(
		"xclip",
		{ "-o", "-selection", "clipboard", "-t", "text/uri-list" },
		{ allow_failure = true }
	)
	if err then
		return nil, err
	end
	if not (output and output.status.success) then
		return {}, nil
	end
	return self:parse_uri_list(output.stdout), nil
end

---@return string[]? paths
---@return string? err
function M:paste_wayland()
	local output, err = self:run_command("wl-paste", { "-t", "text/uri-list" }, { allow_failure = true })
	if err then
		return nil, err
	end
	if not (output and output.status.success) then
		return {}, nil
	end
	return self:parse_uri_list(output.stdout), nil
end

---@return string[]? paths
---@return boolean is_cut
---@return string? err
function M:paste_windows()
	local exe_path = self:get_exe_path()
	local child, err = Command(exe_path):arg("paste"):stdout(Command.PIPED):spawn()
	if err or not child then
		return nil, false, err or "Failed to spawn yazi-clip"
	end
	local output = child:wait_with_output()
	if not output or not output.status.success then
		return nil, false, "yazi-clip paste failed"
	end

	local stdout = (output.stdout or ""):gsub("%s+$", "")
	if stdout == "" then
		return {}, false, nil
	end
	local paths = {}
	local is_cut = false
	for line in stdout:gmatch("[^\r\n]+") do
		local trimmed = line:gsub("^%s+", ""):gsub("%s+$", "")
		if trimmed:match("^MODE:MOVE") then
			is_cut = true
		elseif trimmed ~= "" and not trimmed:find("^MODE:") then
			table.insert(paths, (trimmed:gsub("\\", "/")))
		end
	end
	return paths, is_cut, nil
end

---@param text? string
---@return string[]
function M:parse_uri_list(text)
	if not text or text == "" then
		return {}
	end
	local paths = {}
	for line in text:gmatch("[^\r\n]+") do
		if line:sub(1, 1) ~= "#" then
			local path = line:match("^file://[^/]*(/.+)")
			if path then
				path = path:gsub("%%(%x%x)", function(hex)
					return string.char(tonumber(hex, 16))
				end)
				table.insert(paths, path)
			end
		end
	end
	return paths
end

---@param path string
---@return string
function M:path_to_file_uri(path)
	local encoded = path:gsub("([^A-Za-z0-9/_.~-])", function(c)
		return string.format("%%%02X", string.byte(c))
	end)
	return "file://" .. encoded
end

---@return nil
function M:jump()
	log_debug("M:jump entered")
	local raw_target = nil

	if ya.target_os() == "windows" then
		local exe_path = self:get_exe_path()
		local child, err = Command(exe_path):arg("get-path"):stdout(Command.PIPED):spawn()
		if not err and child then
			local output = child:wait_with_output()
			if output and output.status and output.status.success then
				local out = (output.stdout or ""):gsub("^%s+", ""):gsub("%s+$", "")
				if out ~= "" then
					raw_target = out
				end
			end
		end

		if not raw_target or raw_target == "" then
			-- Fallback to PowerShell
			local ps_cmd = "[Console]::OutputEncoding=[System.Text.Encoding]::UTF8; Get-Clipboard -Raw"
			local ps_child, ps_err = Command("powershell.exe")
				:arg("-NoProfile")
				:arg("-NonInteractive")
				:arg("-Command")
				:arg(ps_cmd)
				:stdout(Command.PIPED)
				:spawn()
			if not ps_err and ps_child then
				local ps_out = ps_child:wait_with_output()
				if ps_out and ps_out.status and ps_out.status.success then
					local out = (ps_out.stdout or ""):gsub("^%s+", ""):gsub("%s+$", "")
					if out ~= "" then
						raw_target = out
					end
				end
			end
		end
	elseif ya.target_os() == "macos" then
		local output, _ = Command("pbpaste"):stdout(Command.PIPED):output()
		if output and output.status and output.status.success then
			raw_target = (output.stdout or ""):gsub("^%s+", ""):gsub("%s+$", "")
		end
	elseif ya.target_os() == "linux" then
		if self:linux_display_server() == "wayland" then
			local output, _ = Command("wl-paste"):stdout(Command.PIPED):output()
			if output and output.status and output.status.success then
				raw_target = (output.stdout or ""):gsub("^%s+", ""):gsub("%s+$", "")
			end
		else
			local output, _ = Command("xclip"):args({ "-o", "-selection", "clipboard" }):stdout(Command.PIPED):output()
			if output and output.status and output.status.success then
				raw_target = (output.stdout or ""):gsub("^%s+", ""):gsub("%s+$", "")
			end
		end
	end

	log_debug("M:jump raw_target: " .. tostring(raw_target))

	if not raw_target or raw_target == "" then
		ya.notify({
			title = "Portapapeles",
			content = "No se encontró ninguna ruta o texto en el portapapeles",
			timeout = 3.0,
			level = "warn",
		})
		return
	end

	-- Extract first non-empty line
	local first_line = raw_target:match("([^\r\n]+)") or raw_target
	local clean = first_line:gsub("^%s+", ""):gsub("%s+$", "")

	-- Unwrap quotes: "", '', ``, \"\"
	while (clean:match('^["\'`]') and clean:match('["\'`]$')) or (clean:match('^\\"') and clean:match('\\"$')) do
		if clean:match('^\\"') and clean:match('\\"$') then
			clean = clean:sub(3, -3):gsub("^%s+", ""):gsub("%s+$", "")
		else
			clean = clean:sub(2, -2):gsub("^%s+", ""):gsub("%s+$", "")
		end
	end

	-- Check for markdown link [title](url)
	if clean:sub(1, 1) == "[" then
		local md_url = clean:match("^%b[]%((.-)%)$")
		if md_url and md_url ~= "" then
			clean = md_url:gsub("^%s+", ""):gsub("%s+$", "")
			clean = clean:gsub('^["\'`]+', ''):gsub('["\'`]+$', '')
		end
	end

	-- Check for angle brackets <url>
	if clean:sub(1, 1) == "<" and clean:sub(-1) == ">" and #clean > 2 then
		clean = clean:sub(2, -2):gsub("^%s+", ""):gsub("%s+$", "")
	end

	-- Handle file:/// URI scheme
	if clean:lower():sub(1, 8) == "file:///" then
		clean = clean:sub(9)
	elseif clean:lower():sub(1, 7) == "file://" then
		clean = clean:sub(8)
	elseif clean:lower():sub(1, 5) == "file:" then
		clean = clean:sub(6)
	end
	clean = clean:gsub("%%(%x%x)", function(hex)
		return string.char(tonumber(hex, 16))
	end)

	-- Handle ~ expansion
	local home = os.getenv("USERPROFILE") or os.getenv("HOME") or ""
	if clean == "~" or clean == "~/" or clean == "~\\" then
		clean = home
	elseif clean:sub(1, 2) == "~/" or clean:sub(1, 2) == "~\\" then
		clean = home .. "/" .. clean:sub(3)
	end

	-- Normalize slashes
	clean = clean:gsub("\\", "/")
	while clean:match("^/+[A-Za-z]:") do
		clean = clean:sub(2)
	end

	-- Remove trailing slashes (unless root drive like C:/)
	if not clean:match("^[A-Za-z]:/?$") then
		clean = clean:gsub("/+$", "")
	end

	log_debug("M:jump resolved clean path: " .. tostring(clean))

	local target_url = Url(clean)
	local cha, _ = fs.cha(target_url)

	-- If not found, try resolving relative to current working directory
	if not cha then
		local cwd = get_cwd()
		local rel_url = Url(cwd):join(clean)
		local rel_cha, _ = fs.cha(rel_url)
		if rel_cha then
			target_url = rel_url
			cha = rel_cha
			clean = tostring(rel_url):gsub("\\", "/")
		end
	end

	if not cha then
		-- Fallback inteligente: si el archivo no existe, pero su carpeta contenedora sí, navegar a la carpeta
		local parent = clean:match("^(.+)/[^/]+$")
		if parent then
			local parent_url = Url(parent)
			local parent_cha, _ = fs.cha(parent_url)
			if parent_cha and parent_cha.is_dir then
				log_debug("M:jump target missing, navigating to parent dir: " .. tostring(parent))
				ya.emit("cd", { parent_url })
				local p_name = parent:match("([^/]+)$") or parent
				local target_name = clean:match("([^/]+)$") or clean
				ya.notify({
					title = "Portapapeles",
					content = "'" .. target_name .. "' no existe.\nNavegando a carpeta: " .. p_name,
					timeout = 3.5,
					level = "warn",
				})
				return
			end
		end

		log_debug("M:jump path not found: " .. tostring(clean))
		ya.notify({
			title = "Portapapeles",
			content = "La ruta no existe:\n" .. clean,
			timeout = 4.0,
			level = "warn",
		})
		return
	end

	if cha.is_dir then
		log_debug("M:jump cd into dir: " .. tostring(clean))
		ya.emit("cd", { target_url })
		local dir_name = clean:match("([^/]+)$") or clean
		ya.notify({
			title = "Portapapeles",
			content = "Navegando a: " .. dir_name,
			timeout = 2.0,
			level = "info",
		})
	else
		log_debug("M:jump reveal file: " .. tostring(clean))
		ya.emit("reveal", { target_url })
		local file_name = clean:match("([^/]+)$") or clean
		ya.notify({
			title = "Portapapeles",
			content = "Ubicando: " .. file_name,
			timeout = 2.0,
			level = "info",
		})
	end
end

---@param msg string
---@return nil
function M:notify_error(msg)
	ya.notify({ title = "Clipboard", content = msg, timeout = 6.5, level = "error" })
end

return M
