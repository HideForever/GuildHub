-- GuildHub :: Salón de la fama (estadísticas compartidas por cada miembro)
local _, H = ...
local L = H.L
local UI = H.UI
local Char = H.Char

local state = { stat = "il", onlyGuild = true }

local function StatItems()
	local items = { { value = "il", text = L("Nivel de objeto") }, { value = "loot", text = L("Botín recibido") }, { value = "raids", text = L("Asistencia a bandas (30 días)") } }
	for _, s in ipairs(Char.STATS) do items[#items + 1] = { value = s.key, text = s.label } end
	return items
end

local function Value(name, p)
	local s = state.stat
	if s == "il" then return p and p.il end
	if s == "loot" or s == "raids" then return nil end
	return p and p.st and p.st[s]
end

local function Build(f)
	local hdr = UI.Header(f, L("Salón de la fama"))
	hdr:SetPoint("TOPLEFT", 4, -4)
	f.stat = UI.Dropdown(f, 240, StatItems, function() return state.stat end, function(v) state.stat = v; UI.RefreshCurrent() end)
	f.stat:SetPoint("TOPRIGHT", -4, -2)
	local hint = UI.Text(f, "GameFontDisableSmall", L("Los datos los comparte cada miembro con el addon (se actualizan al conectarse). Clic en un jugador para ver su ficha."))
	hint:SetPoint("TOPLEFT", 4, -28)

	-- podio
	f.podium = {}
	local medals = { { 1, 0.84, 0 }, { 0.75, 0.75, 0.8 }, { 0.8, 0.5, 0.2 } }
	for i = 1, 3 do
		local p = UI.Panel(f)
		p:SetSize(240, 70)
		p:SetPoint("TOPLEFT", (i - 1) * 252, -50)
		p.place = UI.Text(p, "GameFontNormalLarge", ("%dº"):format(i)); p.place:SetPoint("LEFT", 12, 0)
		p.place:SetTextColor(medals[i][1], medals[i][2], medals[i][3])
		p.name = UI.Text(p, "GameFontHighlightLarge"); p.name:SetPoint("TOPLEFT", 54, -14)
		p.value = UI.Text(p, "GameFontHighlight"); p.value:SetPoint("TOPLEFT", 54, -40)
		f.podium[i] = p
	end

	local lp = UI.Panel(f)
	lp:SetPoint("TOPLEFT", 0, -128); lp:SetPoint("BOTTOMRIGHT")
	f.chart = UI.BarChart(lp, 20, function(item) H.OpenMember(item.name) end)
	f.chart:SetPoint("TOPLEFT", 4, -4); f.chart:SetPoint("BOTTOMRIGHT", -4, 4)
	f.empty = UI.Text(lp, "GameFontDisable", L("Nadie compartió esta estadística todavía."), "CENTER")
	f.empty:SetPoint("CENTER")
end

local function Refresh(f)
	f.stat:Refresh()
	local values = {}
	if state.stat == "loot" then
		for _, l in ipairs(H.Loot.List()) do if l.w then values[l.w] = (values[l.w] or 0) + 1 end end
	elseif state.stat == "raids" then
		local since = H.Now() - 30 * 86400
		for _, e in ipairs(H.RaidLog.Encounters(function(e) return (e.at or 0) > since end)) do
			for name in pairs(e.p) do values[name] = (values[name] or 0) + 1 end
		end
	else
		for name, p in pairs(H.G().profiles) do
			if type(p) == "table" and not p.del and H.roster[name] then
				local v = Value(name, p)
				if v then values[name] = v end
			end
		end
	end
	local data = {}
	for name, v in pairs(values) do
		local class = (H.roster[name] and H.roster[name].class) or (H.G().profiles[name] and H.G().profiles[name].class)
		local r, g, b = H.ClassColor(class)
		local text = state.stat == "il" and ("%.1f"):format(v) or (state.stat == "gold" and (BreakUpLargeNumbers and BreakUpLargeNumbers(v) or v) .. " o")
			or (BreakUpLargeNumbers and BreakUpLargeNumbers(v) or tostring(v))
		data[#data + 1] = { name = name, label = H.Short(name), value = v, r = r, g = g, b = b, text = text, class = class }
	end
	table.sort(data, function(a, b) if a.value ~= b.value then return a.value > b.value end return a.label < b.label end)
	f.chart:SetData(data)
	f.empty:SetShown(#data == 0)
	for i, p in ipairs(f.podium) do
		local d = data[i]
		p.name:SetText(d and H.ColorName(d.name, d.class) or "|cff666666—|r")
		p.value:SetText(d and d.text or "")
	end
end

UI.RegisterPage("fame", "Salón de la fama", "Interface\\Icons\\INV_Crown_01", Build, Refresh, 70)
