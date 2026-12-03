--- @since 26.5.6
--- @sync entry
--- Alterna el tamaño de paneles (maximizar/minimizar vista previa, carpeta actual o padre).
--- Compatible con Yazi 26.5.6 (Tab.layout) y versiones futuras (rt.mgr.ratio).

local function read_ratio()
	local r = rt.mgr.ratio
	if r[1] then
		return { parent = r[1], current = r[2], preview = r[3] }
	end
	return { parent = r.parent, current = r.current, preview = r.preview }
end

local function entry(st, job)
	local R = read_ratio()
	job = type(job) == "string" and { args = { job } } or job

	st.parent = st.parent or R.parent
	st.current = st.current or R.current
	st.preview = st.preview or R.preview

	local act, to = string.match((job and job.args and job.args[1]) or "", "(.-)-(.+)")
	if act == "min" and to and st[to] ~= nil then
		st[to] = (st[to] == R[to]) and 0 or R[to]
	elseif act == "max" and to and st[to] ~= nil then
		local max_val = (st[to] == 65535) and R[to] or 65535
		st.parent = (st.parent == 65535) and R.parent or st.parent
		st.current = (st.current == 65535) and R.current or st.current
		st.preview = (st.preview == 65535) and R.preview or st.preview
		st[to] = max_val
	else
		act = nil
	end

	if not st.old then
		st.old = Tab.layout
		Tab.layout = function(self)
			local all = st.parent + st.current + st.preview
			if all <= 0 then
				return st.old(self)
			end
			self._chunks = ui.Layout()
				:direction(ui.Layout.HORIZONTAL)
				:constraints({
					ui.Constraint.Ratio(st.parent, all),
					ui.Constraint.Ratio(st.current, all),
					ui.Constraint.Ratio(st.preview, all),
				})
				:split(self._area)
		end
	end

	if not act or (st.parent == R.parent and st.current == R.current and st.preview == R.preview) then
		if st.old then
			Tab.layout = st.old
			st.old = nil
		end
		st.parent, st.current, st.preview = nil, nil, nil
	end

	ya.emit("app:resize", {})
end

return { entry = entry }
