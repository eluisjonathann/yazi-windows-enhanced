--- @since 26.5.6
--- @sync entry

local function normalize_path_key(p)
	if not p then return "" end
	local s = tostring(p):gsub("\\", "/"):gsub("/+$", ""):lower()
	if s:match("^[a-z]:$") then
		s = s .. "/"
	end
	return s
end

local function entry()
	local tmp = os.getenv("TEMP") or os.getenv("TMP")
	if not tmp then return end
	local req_path = tmp .. "\\yazi_open_tab_req.txt"
	local f = io.open(req_path, "r")
	if not f then return end
	local raw = f:read("*a") or ""
	f:close()
	pcall(os.remove, req_path)

	raw = raw:gsub("^%s+", ""):gsub("%s+$", "")
	local target = normalize_path_key(raw)
	if target == "" or not cx or not cx.tabs then return end

	for i = 1, #cx.tabs do
		local t = cx.tabs[i]
		local cwd = t and t.current and t.current.cwd and normalize_path_key(tostring(t.current.cwd)) or ""
		if cwd == target then
			ya.emit("tab_switch", { i - 1 })
			return
		end
	end

	local url_arg = raw:gsub("\\", "/")
	local target_url = Url and Url(url_arg) or url_arg
	ya.emit("tab_create", { target_url })
end

return { entry = entry }
