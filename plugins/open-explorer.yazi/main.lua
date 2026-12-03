--- @since 26.5.6

local get_cwd = ya.sync(function()
	return cx and cx.active and cx.active.current and tostring(cx.active.current.cwd) or ""
end)

local function file_exists(path)
	if not path or path == "" then return false end
	local f = io.open(path, "r")
	if f then
		f:close()
		return true
	end
	return false
end

local function entry()
	local cwd = get_cwd()
	if not cwd or cwd == "" then
		return
	end
	local win_cwd = cwd:gsub("/", "\\")

	local ahk_script = os.getenv("YAZI_EXPLORER_AHK")
	local ahk_exe = "C:\\Program Files\\AutoHotkey\\v2\\AutoHotkey64.exe"
	if ahk_script and ahk_script ~= "" and file_exists(ahk_script) and file_exists(ahk_exe) then
		local child = Command(ahk_exe)
			:arg(ahk_script)
			:arg(win_cwd)
			:stdin(Command.NULL)
			:stdout(Command.NULL)
			:stderr(Command.NULL)
			:spawn()
		if child then
			child:wait()
			return
		end
	end

	local child, err = Command("explorer.exe")
		:arg(win_cwd)
		:stdin(Command.NULL)
		:stdout(Command.NULL)
		:stderr(Command.NULL)
		:spawn()

	if child then
		child:wait()
	elseif err then
		ya.notify({
			title = "Explorador",
			content = "No se pudo abrir el Explorador de Windows: " .. tostring(err),
			timeout = 3,
			level = "error",
		})
	end
end

return { entry = entry }
