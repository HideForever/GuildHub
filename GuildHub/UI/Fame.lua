-- GuildHub :: Salón de la fama
--   * General: estadísticas que comparte cada miembro (nivel de objeto, botín, asistencia...).
--   * Por banda y por jefe: podio del gremio con los encuentros registrados (DPS, sanación,
--     muertes, disipaciones...). El nombre de la banda es sólo un divisor del desplegable.
-- Sólo cuentan los que hoy están en el gremio.
local _, H = ...
local L = H.L
local UI = H.UI
local Char = H.Char
local RL = H.RaidLog

local state = { stat = "il", metric = "dps", calc = "best", tries = "all", period = 0 }

local CALCS = {
	{ value = "best",  text = "Mejor intento" },
	{ value = "avg",   text = "Promedio por intento" },
	{ value = "total", text = "Total sumado" },
}
local TRIES = {
	{ value = "all",  text = "Todos los intentos" },
	{ value = "kill", text = "Sólo victorias" },
	{ value = "wipe", text = "Sólo derrotas" },
}
local PERIODS = {
	{ value = 0,  text = "Desde siempre" },
	{ value = 90, text = "Últimos 90 días" },
	{ value = 30, text = "Últimos 30 días" },
	{ value = 7,  text = "Últimos 7 días" },
}
H.LT(CALCS); H.LT(TRIES); H.LT(PERIODS)

-------------------------------------------------------------------------------
-- Datos
-------------------------------------------------------------------------------
-- Miembro del gremio con el nombre como lo guarda la lista (o nil).
local function Member(name)
	if H.roster[name] then return name end
	local full = H.FullName(name)
	if full and H.roster[full] then return full end
	return nil
end

local function BossKey(r) return tostring(r.enc or r.name or "?") end

-- Bandas con sus jefes, en orden de progreso (la banda que se hizo primero arriba;
-- los jefes por número de encuentro).
local function RaidTree()
	local zones, list = {}, {}
	for _, r in ipairs(RL.Encounters()) do
		local zn = r.zone or L("Otras")
		local z = zones[zn]
		if not z then
			z = { name = zn, first = r.at or 0, bosses = {}, list = {} }
			zones[zn] = z; list[#list + 1] = z
		end
		z.first = math.min(z.first, r.at or z.first)
		local k = BossKey(r)
		local b = z.bosses[k]
		if not b then
			b = { key = k, name = r.name or "?", first = r.at or 0, enc = tonumber(r.enc) }
			z.bosses[k] = b; z.list[#z.list + 1] = b
		end
		b.first = math.min(b.first, r.at or b.first)
	end
	table.sort(list, function(a, b) return a.first < b.first end)
	for _, z in ipairs(list) do
		table.sort(z.list, function(a, b)
			if a.enc and b.enc and a.enc ~= b.enc then return a.enc < b.enc end
			return a.first < b.first
		end)
	end
	return list
end
H.RaidTree = RaidTree

local function StatItems()
	local items = { { header = true, text = L("General"), value = "#general" } }
	local function Add(value, text) items[#items + 1] = { value = value, text = text, indent = true } end
	Add("il", L("Nivel de objeto")); Add("loot", L("Botín recibido")); Add("raids", L("Asistencia a bandas (30 días)"))
	for _, s in ipairs(Char.STATS) do Add(s.key, s.label) end
	for _, z in ipairs(RaidTree()) do
		items[#items + 1] = { header = true, text = z.name, value = "#z:" .. z.name }
		Add("z:" .. z.name, L("Toda la banda"))
		for _, b in ipairs(z.list) do Add("b:" .. z.name .. "\1" .. b.key, b.name) end
	end
	return items
end

-- Encuentros que entran en la categoría y los filtros elegidos.
local function RaidEncounters()
	local zone, boss = state.stat:match("^b:(.-)\1(.+)$")
	if not zone then zone = state.stat:match("^z:(.+)$") end
	if not zone then return nil end
	local since = state.period > 0 and (H.Now() - state.period * 86400) or 0
	return RL.Encounters(function(r)
		if (r.zone or L("Otras")) ~= zone then return false end
		if boss and BossKey(r) ~= boss then return false end
		if (r.at or 0) < since then return false end
		if state.tries == "kill" and not r.ok then return false end
		if state.tries == "wipe" and r.ok then return false end
		return true
	end)
end

local KILLTIME = { key = "killtime", label = "Tiempo de kill" }
H.LT(KILLTIME)

local function IsBossStat() return state.stat:find("^b:") ~= nil end

local function MetricItems()
	local out = {}
	if IsBossStat() then out[1] = { value = KILLTIME.key, text = KILLTIME.label, m = KILLTIME } end
	local encs = RaidEncounters() or {}
	for _, m in ipairs(RL.Metrics(encs)) do out[#out + 1] = { value = m.key, text = m.label, m = m } end
	return out
end

local function MetricDef(key)
	for _, it in ipairs(MetricItems()) do if it.value == key then return it.m end end
	return nil
end

-- Cálculo que tiene sentido por defecto para cada estadística.
local function DefaultCalc(m)
	if not m then return "best" end
	if m.count then return "total" end
	return "best"
end

local function IsRaidStat() return state.stat:find("^[zb]:") ~= nil end

-------------------------------------------------------------------------------
-- Interfaz
-------------------------------------------------------------------------------
local function Build(f)
	local hdr = UI.Header(f, L("Salón de la fama"))
	hdr:SetPoint("TOPLEFT", 4, -4)
	f.stat = UI.Dropdown(f, 260, StatItems, function() return state.stat end, function(v)
		state.stat = v
		UI.RefreshCurrent()
	end)
	f.stat:SetPoint("TOPRIGHT", -4, -2)
	f.achBtn = UI.Button(f, L("Logros y medallas"), 140, 22, function() H.ShowAchievements() end,
		L("Medallas de bronce, plata y oro por jefe según la velocidad, banda limpia y logros de cada jugador. También con /gh logros."))
	f.achBtn:SetPoint("RIGHT", f.stat, "LEFT", -8, 0)
	f.hint = UI.Text(f, "GameFontDisableSmall", L("Los datos los comparte cada miembro con el addon (se actualizan al conectarse). Clic en un jugador para ver su ficha."))
	f.hint:SetPoint("TOPLEFT", 4, -28)

	-- filtros de bandas
	f.metric = UI.Dropdown(f, 170, MetricItems, function() return state.metric end, function(v)
		state.metric = v
		state.calc = DefaultCalc(MetricDef(v))
		UI.RefreshCurrent()
	end)
	f.metric:SetPoint("TOPLEFT", 0, -26)
	f.calc = UI.Dropdown(f, 160, function() return CALCS end, function() return state.calc end, function(v) state.calc = v; UI.RefreshCurrent() end)
	f.calc:SetPoint("LEFT", f.metric, "RIGHT", 6, 0)
	f.tries = UI.Dropdown(f, 150, function() return TRIES end, function() return state.tries end, function(v) state.tries = v; UI.RefreshCurrent() end)
	f.tries:SetPoint("LEFT", f.calc, "RIGHT", 6, 0)
	f.period = UI.Dropdown(f, 140, function() return PERIODS end, function() return state.period end, function(v) state.period = v; UI.RefreshCurrent() end)
	f.period:SetPoint("LEFT", f.tries, "RIGHT", 6, 0)
	f.filters = { f.metric, f.calc, f.tries, f.period }

	-- podio
	f.podium = {}
	local medals = { { 1, 0.84, 0 }, { 0.75, 0.75, 0.8 }, { 0.8, 0.5, 0.2 } }
	for i = 1, 3 do
		local p = UI.Panel(f)
		p:SetSize(240, 70)
		p:SetPoint("TOPLEFT", (i - 1) * 252, -54)
		p.place = UI.Text(p, "GameFontNormalLarge", ("%dº"):format(i)); p.place:SetPoint("LEFT", 12, 0)
		p.place:SetTextColor(medals[i][1], medals[i][2], medals[i][3])
		p.name = UI.Text(p, "GameFontHighlightLarge"); p.name:SetPoint("TOPLEFT", 54, -14)
		p.value = UI.Text(p, "GameFontHighlight"); p.value:SetPoint("TOPLEFT", 54, -40)
		f.podium[i] = p
	end

	local lp = UI.Panel(f)
	lp:SetPoint("TOPLEFT", 0, -132); lp:SetPoint("BOTTOMRIGHT")
	f.chart = UI.BarChart(lp, 20, function(item) if item.name then H.OpenMember(item.name) end end)
	f.chart:SetPoint("TOPLEFT", 4, -4); f.chart:SetPoint("BOTTOMRIGHT", -4, 4)
	f.empty = UI.Text(lp, "GameFontDisable", "", "CENTER")
	f.empty:SetPoint("CENTER"); f.empty:SetWidth(600)
end

local function Num(v, decimals)
	if decimals and v < 1000 then return ("%." .. decimals .. "f"):format(v) end
	return H.Abbrev(math.floor(v + 0.5))
end

-- Valores por jugador para una banda o jefe. Devuelve { [nombre] = {v, n} } y la métrica.
local function RaidValues(m)
	local acc = {}
	for _, r in ipairs(RaidEncounters() or {}) do
		for name, row in pairs(r.p or {}) do
			local who = Member(name)
			local v = who and tonumber(RL.Value(row, m.key))
			if v then
				local a = acc[who]
				if not a then a = { v = 0, n = 0, best = nil }; acc[who] = a end
				a.v = a.v + v; a.n = a.n + 1
				if not a.best or v > a.best then a.best = v end
			end
		end
	end
	local out = {}
	for name, a in pairs(acc) do
		local v
		if state.calc == "best" then v = a.best
		elseif state.calc == "avg" then v = a.v / a.n
		else v = a.v end
		out[name] = { v = v, n = a.n }
	end
	return out, m
end

local function Refresh(f)
	-- la categoría elegida puede haber desaparecido (p. ej. se borraron registros)
	local valid = false
	for _, it in ipairs(StatItems()) do if not it.header and it.value == state.stat then valid = true break end end
	if not valid then state.stat = "il" end
	f.stat:Refresh()
	local raid = IsRaidStat()
	local m = raid and MetricDef(state.metric)
	if raid and not m then
		state.metric = RL.METRIC_LIST[1].key; state.calc = DefaultCalc(RL.METRIC_LIST[1]); m = RL.METRIC_LIST[1]
	end
	local kill = raid and m.key == "killtime"
	f.hint:SetShown(not raid)
	for _, d in ipairs(f.filters) do d:SetShown(raid); d:Refresh() end
	if kill then f.calc:Hide(); f.tries:Hide() end

	local data = {}
	local function Push(name, v, text)
		local class = (H.roster[name] and H.roster[name].class) or (H.G().profiles[name] and H.G().profiles[name].class)
		local r, g, b = H.ClassColor(class)
		data[#data + 1] = { name = name, label = H.Short(name), value = v, r = r, g = g, b = b, text = text, class = class }
	end

	if kill then
		-- cada victoria es una entrada; gana la más rápida
		local saved = state.tries
		state.tries = "kill"
		local encs = RaidEncounters() or {}
		state.tries = saved
		for _, r in ipairs(encs) do
			if r.ok and (r.dur or 0) > 0 then
				local core = r.core and H.G().rosters[r.core]
				local who = (core and not core.del and core.name) or L("Grupo del gremio")
				local date = H.Date(r.at or 0, "%d/%m/%y")
				local s = math.floor(r.dur + 0.5)
				data[#data + 1] = { label = date, value = r.dur, r = 0.85, g = 0.7, b = 0.25, slow = true,
					text = ("%d:%02d  |cff888888%s|r"):format(math.floor(s / 60), s % 60, who),
					podium = who .. "  |cff888888" .. date .. "|r", time = ("%d:%02d"):format(math.floor(s / 60), s % 60) }
			end
		end
		f.empty:SetText(L("Todavía no hay victorias registradas contra este jefe."))
	elseif raid then
		local values = RaidValues(m)
		local decimals = (m.avg or (state.calc == "avg" and m.count)) and 1 or nil
		for name, a in pairs(values) do
			local text = Num(a.v, decimals)
			if state.calc ~= "best" then text = text .. ("  |cff888888(%d)|r"):format(a.n) end
			Push(name, a.v, text)
		end
		f.empty:SetText(L("No hay intentos registrados con estos filtros."))
	else
		local values = {}
		if state.stat == "loot" then
			for _, l in ipairs(H.Loot.List()) do
				local who = l.w and Member(l.w)
				if who then values[who] = (values[who] or 0) + 1 end
			end
		elseif state.stat == "raids" then
			local since = H.Now() - 30 * 86400
			for _, e in ipairs(RL.Encounters(function(e) return (e.at or 0) > since end)) do
				for name in pairs(e.p) do
					local who = Member(name)
					if who then values[who] = (values[who] or 0) + 1 end
				end
			end
		else
			for name, p in pairs(H.G().profiles) do
				if type(p) == "table" and not p.del and H.roster[name] then
					local v
					if state.stat == "il" then v = p.il else v = p.st and p.st[state.stat] end
					if v then values[name] = v end
				end
			end
		end
		for name, v in pairs(values) do
			local text = state.stat == "il" and ("%.1f"):format(v) or (state.stat == "gold" and (BreakUpLargeNumbers and BreakUpLargeNumbers(v) or v) .. " o")
				or (BreakUpLargeNumbers and BreakUpLargeNumbers(v) or tostring(v))
			Push(name, v, text)
		end
		f.empty:SetText(L("Nadie compartió esta estadística todavía."))
	end

	table.sort(data, function(a, b)
		if a.value ~= b.value then if kill then return a.value < b.value end return a.value > b.value end
		return a.label < b.label
	end)
	f.chart:SetData(data)
	f.empty:SetShown(#data == 0)
	for i, p in ipairs(f.podium) do
		local d = data[i]
		if d and d.podium then
			p.name:SetText(d.podium); p.value:SetText(d.time)
		else
			p.name:SetText(d and H.ColorName(d.name, d.class) or "|cff666666—|r")
			p.value:SetText(d and d.text or "")
		end
	end
end

UI.RegisterPage("fame", "Salón de la fama", "Interface\\Icons\\INV_Crown_01", Build, Refresh, 70)
