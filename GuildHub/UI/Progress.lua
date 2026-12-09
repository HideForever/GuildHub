-- GuildHub :: Progreso por jefe (intentos, victorias, mejores tiempos y evolución)
local _, H = ...
local L = H.L
local UI = H.UI
local RL = H.RaidLog

local state = { core = false, scope = false, boss = nil }

local function Dur(s)
	if not s then return "—" end
	return ("%d:%02d"):format(math.floor(s / 60), math.floor(s % 60))
end

local function CoreItems()
	local items = { { value = false, text = L("Todos los cores") } }
	for id, r in pairs(H.G().rosters) do
		if type(r) == "table" and not r.del then items[#items + 1] = { value = id, text = r.name or id } end
	end
	return items
end

local function ScopeItems()
	local recs = {}
	for _, r in ipairs(RL.Encounters()) do recs[#recs + 1] = { kind = RL.Kind(r), zone = r.zone } end
	return RL.ScopeItems(recs)
end

local function Bosses()
	local encs = RL.Encounters(function(r)
		return (not state.core or r.core == state.core) and RL.ScopeMatch(state.scope, RL.Kind(r), r.zone)
	end)
	local by, order = {}, {}
	for _, r in ipairs(encs) do
		local b = by[r.name]
		if not b then
			b = { name = r.name, zone = r.zone, pulls = 0, kills = 0, list = {} }
			by[r.name] = b; order[#order + 1] = b
		end
		b.pulls = b.pulls + 1
		b.list[#b.list + 1] = r
		b.last = r.at
		if r.ok then
			b.kills = b.kills + 1
			b.first = b.first or r.at
			if r.dur and (not b.best or r.dur < b.best) then b.best = r.dur end
		end
	end
	table.sort(order, function(a, b) return (a.last or 0) > (b.last or 0) end)
	return order, by
end

local function Build(f)
	local hdr = UI.Header(f, L("Progreso por jefe"))
	hdr:SetPoint("TOPLEFT", 4, -4)
	f.core = UI.Dropdown(f, 160, CoreItems, function() return state.core end, function(v) state.core = v; UI.RefreshCurrent() end)
	f.core:SetPoint("TOPRIGHT", -4, -2)
	f.scope = UI.Dropdown(f, 200, ScopeItems, function() return state.scope end, function(v) state.scope = v; state.boss = nil; UI.RefreshCurrent() end)
	f.scope:SetPoint("RIGHT", f.core, "LEFT", -6, 0)

	local cols = { { L("Jefe"), 8 }, { L("Intentos"), 200 }, { L("Victorias"), 262 }, { L("Primera"), 328 }, { L("Mejor"), 410 } }
	local lp = UI.Panel(f)
	lp:SetPoint("TOPLEFT", 0, -30); lp:SetSize(470, 220)
	for _, c in ipairs(cols) do local t = UI.Text(lp, "GameFontNormalSmall", c[1]); t:SetPoint("TOPLEFT", c[2], -6) end
	f.list = UI.List(lp, 20, function(row)
		row.name = UI.Text(row, "GameFontHighlightSmall"); row.name:SetPoint("LEFT", 6, 0); row.name:SetWidth(190); row.name:SetWordWrap(false)
		row.pulls = UI.Text(row, "GameFontHighlightSmall"); row.pulls:SetPoint("LEFT", 198, 0)
		row.kills = UI.Text(row, "GameFontHighlightSmall"); row.kills:SetPoint("LEFT", 260, 0)
		row.first = UI.Text(row, "GameFontHighlightSmall"); row.first:SetPoint("LEFT", 326, 0)
		row.best = UI.Text(row, "GameFontHighlightSmall"); row.best:SetPoint("LEFT", 408, 0)
		row.sel = row:CreateTexture(nil, "BACKGROUND"); row.sel:SetAllPoints(); row.sel:SetColorTexture(0.83, 0.63, 0.09, 0.15)
		row:SetScript("OnClick", function(self) if self.item then state.boss = self.item.name; UI.RefreshCurrent() end end)
	end, function(row, b)
		row.name:SetText(b.name)
		row.pulls:SetText(b.pulls)
		row.kills:SetText(b.kills > 0 and ("|cff40ff40%d|r"):format(b.kills) or "|cffff60600|r")
		row.first:SetText(b.first and H.Date(b.first, "%d/%m/%y") or "—")
		row.best:SetText(Dur(b.best))
		row.sel:SetShown(state.boss == b.name)
	end)
	f.list:SetPoint("TOPLEFT", 4, -22); f.list:SetPoint("BOTTOMRIGHT", -4, 4)

	local ip = UI.Panel(f)
	ip:SetPoint("TOPLEFT", lp, "TOPRIGHT", 8, 0); ip:SetPoint("TOPRIGHT", 0, -30); ip:SetHeight(220)
	f.info = UI.Text(ip, "GameFontHighlightSmall"); f.info:SetPoint("TOPLEFT", 10, -10); f.info:SetPoint("RIGHT", -10, 0); f.info:SetJustifyV("TOP")

	local c1 = UI.Panel(f)
	c1:SetPoint("TOPLEFT", 0, -258); c1:SetPoint("BOTTOMLEFT"); c1:SetPoint("RIGHT", f, "CENTER", -4, 0)
	f.durTitle = UI.Text(c1, "GameFontNormal", L("Duración por intento")); f.durTitle:SetPoint("TOPLEFT", 8, -6)
	f.dur = UI.LineChart(c1); f.dur:SetPoint("TOPLEFT", 4, -24); f.dur:SetPoint("BOTTOMRIGHT", -4, 4)
	local c2 = UI.Panel(f)
	c2:SetPoint("TOPLEFT", c1, "TOPRIGHT", 8, 0); c2:SetPoint("BOTTOMRIGHT")
	f.dpsTitle = UI.Text(c2, "GameFontNormal", L("DPS de la banda y muertes por intento")); f.dpsTitle:SetPoint("TOPLEFT", 8, -6)
	f.dps = UI.LineChart(c2); f.dps:SetPoint("TOPLEFT", 4, -24); f.dps:SetPoint("BOTTOMRIGHT", -4, 4)
	f.empty = UI.Text(f, "GameFontDisable", L("Sin encuentros registrados todavía."), "CENTER")
	f.empty:SetPoint("CENTER")
end

-- Causas de muerte y habilidades evitables más dañinas en todos los intentos
local function Causes(list)
	local deaths, avoid = {}, {}
	for _, r in ipairs(list) do
		for _, d in ipairs(r.deaths or {}) do
			local k = d.s or d.sn
			if k then deaths[k] = deaths[k] or { id = d.s, sn = d.sn, n = 0 }; deaths[k].n = deaths[k].n + 1 end
		end
		for _, h in ipairs(r.hurt or {}) do
			if h.av then avoid[h.id] = avoid[h.id] or { id = h.id, a = 0 }; avoid[h.id].a = avoid[h.id].a + h.a end
		end
	end
	local function Name(id, fb) return (id and C_Spell and C_Spell.GetSpellName and H.Plain(C_Spell.GetSpellName(id))) or fb or "?" end
	local dl, al = {}, {}
	for _, v in pairs(deaths) do dl[#dl + 1] = v end
	for _, v in pairs(avoid) do al[#al + 1] = v end
	table.sort(dl, function(a, b) return a.n > b.n end)
	table.sort(al, function(a, b) return a.a > b.a end)
	local out = {}
	if #dl > 0 then
		local t = {}
		for i = 1, math.min(3, #dl) do t[i] = ("%s (%d)"):format(Name(dl[i].id, dl[i].sn), dl[i].n) end
		out[#out + 1] = L("\n|cffff6060Más muertes por:|r ") .. table.concat(t, ", ")
	end
	if #al > 0 then
		local t = {}
		for i = 1, math.min(3, #al) do t[i] = ("%s (%s)"):format(Name(al[i].id), H.Abbrev(al[i].a)) end
		out[#out + 1] = L("\n|cffff8040Daño evitable:|r ") .. table.concat(t, ", ")
	end
	return table.concat(out)
end

local function Refresh(f)
	state.scope = RL.ValidScope(state.scope, ScopeItems())
	f.core:Refresh(); f.scope:Refresh()
	local order, by = Bosses()
	if not state.boss or not by[state.boss] then state.boss = order[1] and order[1].name end
	f.list:SetItems(order)
	f.empty:SetShown(#order == 0)
	local b = state.boss and by[state.boss]
	if not b then
		f.info:SetText(""); f.dur:SetSeries({}, {}); f.dps:SetSeries({}, {})
		return
	end
	-- últimos 30 intentos
	local list = {}
	for i = math.max(1, #b.list - 29), #b.list do list[#list + 1] = b.list[i] end
	local xl, killS, wipeS, dpsS, deathS = {}, {}, {}, {}, {}
	local totalDeaths, sumKill, nKill = 0, 0, 0
	for i, r in ipairs(list) do
		xl[i] = H.Date(r.at, "%d/%m")
		local d = r.dur or 0
		if r.ok then killS[i] = d; sumKill, nKill = sumKill + d, nKill + 1 else wipeS[i] = d end
		local dps, deaths = 0, 0
		for _, p in pairs(r.p) do dps = dps + (p.dps or 0); deaths = deaths + (p.dt or 0) end
		if r.meter then dpsS[i] = dps; deathS[i] = deaths end
		totalDeaths = totalDeaths + deaths
	end
	f.dur:SetSeries({
		{ name = L("Victorias"), r = 0.3, g = 0.9, b = 0.3, points = killS },
		{ name = L("Derrotas"), r = 1, g = 0.35, b = 0.35, points = wipeS },
	}, xl, Dur)
	local dpsMax = 0
	for _, v in pairs(dpsS) do if v > dpsMax then dpsMax = v end end
	-- las muertes se escalan al rango del DPS para compartir el gráfico
	local deathMax = 0
	for _, v in pairs(deathS) do if v > deathMax then deathMax = v end end
	local scaled = {}
	if deathMax > 0 and dpsMax > 0 then for i, v in pairs(deathS) do scaled[i] = v / deathMax * dpsMax end end
	f.dps:SetSeries({
		{ name = L("DPS total"), r = 0.95, g = 0.75, b = 0.2, points = dpsS },
		{ name = (L("Muertes (máx. %d)")):format(deathMax), r = 0.8, g = 0.5, b = 1, points = scaled },
	}, xl, H.Abbrev)

	local lastKill
	for i = #b.list, 1, -1 do if b.list[i].ok then lastKill = b.list[i] break end end
	f.info:SetText((L("|cffffd100%s|r  |cff888888%s|r\n\nIntentos: |cffffffff%d|r   Victorias: |cff40ff40%d|r   Tasa: |cffffffff%d%%|r\nPrimera victoria: |cffffffff%s|r\nMejor tiempo: |cffffffff%s|r   Promedio (victorias): |cffffffff%s|r\nÚltima victoria: |cffffffff%s|r\nMuertes en los últimos %d intentos: |cffffffff%d|r%s")):format(
		b.name, b.zone or "", b.pulls, b.kills, math.floor(b.kills / math.max(1, b.pulls) * 100 + 0.5),
		b.first and H.Date(b.first, "%d/%m/%Y") or "—", Dur(b.best), nKill > 0 and Dur(sumKill / nKill) or "—",
		lastKill and H.Date(lastKill.at, "%d/%m/%Y") or "—", #list, totalDeaths, Causes(b.list)))
end

UI.RegisterPage("progress", "Progreso", "Interface\\Icons\\Achievement_Boss_Ragnaros", Build, Refresh, 52)
