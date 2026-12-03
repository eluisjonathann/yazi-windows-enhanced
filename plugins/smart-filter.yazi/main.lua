--- @since 26.5.6
--- Filtro interactivo en tiempo real estilizado (no tapa la lista de resultados)
--- - Filtra instantáneamente mientras escribes (smart-case)
--- - Si solo queda 1 carpeta y presionas Enter -> entra directamente y limpia filtro
--- - Si quedan varios elementos y presionas Enter -> mantiene el filtro fijado para navegar
--- - Esc cancela y limpia el filtro inmediatamente

local get_match_state = ya.sync(function()
	local cur = cx and cx.active and cx.active.current
	if not cur then
		return { count = 0 }
	end
	local h = cur.hovered
	local count = cur.files and #cur.files or 0
	return {
		count = count,
		url = h and h.url or nil,
		is_dir = h and h.cha and h.cha.is_dir or false,
	}
end)

local function prompt()
	return ya.input({
		title = "  Filtrar vista (en vivo · Enter fija · Esc limpia) ",
		pos = { "bottom-center", y = -2, w = 64 },
		realtime = true,
		debounce = 0.08,
	})
end

local function entry()
	local input = prompt()

	while true do
		local value, event = input:recv()
		if event ~= 1 and event ~= 3 then
			ya.emit("escape", { filter = true })
			break
		end

		ya.emit("filter_do", { value or "", smart = true })

		if event == 1 then
			local st = get_match_state()
			if not value or value == "" then
				ya.emit("escape", { filter = true })
			elseif st.count == 1 and st.is_dir then
				ya.emit("escape", { filter = true })
				ya.emit("enter", {})
			end
			break
		end
	end
end

return { entry = entry }
