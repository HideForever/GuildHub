-- GuildHub :: Progreso por jefe, como un cuaderno: cuántos intentos y noches llevó, cuánto se
-- avanzó en cada intento (barras por noche), la tendencia, qué termina los intentos, quién cae
-- primero y cómo fue cada noche. Todo sale de los encuentros que ya se guardan y comparten.
local _, H = ...
local L = H.L
local UI = H.UI
local RL = H.RaidLog

local state = { core = false, scope = false, boss = nil }
local MAX_BARS = 100

local function Dur(s)
	if not s then return "—" end
	s = math.floor(s + 0.5)
	if s >= 3600 then return ("%d:%02d:%02d"):format(math.floor(s / 3600), math.floor(s % 3600 / 60), s % 60) end
	return ("%d:%02d"):format(math.floor(s / 60), s % 60)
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
			b = { name = r.name, zone = r.zone, enc = r.enc, pulls = 0, kills = 0, list = {} }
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

local function SpellName(id, sn)
	if sn and sn ~= "" then return sn end
	return id and C_Spell and C_Spell.GetSpellName and H.Plain(C_Spell.GetSpellName(id)) or "?"
end

local function Deaths(r)
	if r.deaths then return #r.deaths end
	local n = 0
	for _, p in pairs(r.p or {}) do n = n + (p.dt or 0) end
	return n
end

local function Avoidable(r)
	local n = 0
	for _, p in pairs(r.p or {}) do n = n + (p.av or 0) end
	return n
end

-------------------------------------------------------------------------------
-- Datos del cuaderno de un jefe (se guardan mientras no lleguen intentos nuevos)
-------------------------------------------------------------------------------
local cache = {}

local function Notebook(b)
	local list = b.list
	local sig = #list .. ":" .. (b.last or 0)
	local c = cache[b.name]
	if c and c.sig == sig then return c end
	local nb = { sig = sig, b = b, tries = {}, nights = {}, causes = {}, first = {}, played = {} }
	nb.byHP = RL.BossHP(b.enc) ~= nil
	local nightBy = {}
	local maxDur = 1
	for _, r in ipairs(list) do maxDur = math.max(maxDur, r.dur or 0) end
	local avSet = H.Summary and H.Summary.AvoidableSpells and H.Summary.AvoidableSpells() or {}
	local bestV, bestIdx = -1, nil
	for i, r in ipairs(list) do
		local day = r.day or H.Date(r.at or 0, "%Y-%m-%d")
		local night = nightBy[day]
		if not night then
			night = { day = day, at = r.at or 0, n = 0, best = -1, start = r.at or 0, finish = 0 }
			nightBy[day] = night; nb.nights[#nb.nights + 1] = night
		end
		night.n = night.n + 1
		night.finish = math.max(night.finish, (r.at or 0) + (r.dur or 0))
		local prog = RL.Progress(r)
		local v = nb.byHP and (prog or 0) or (r.ok and math.huge or (r.dur or 0))
		local t = { r = r, i = i, inNight = night.n, night = night, prog = prog, frac = nb.byHP and (prog or 0) or ((r.dur or 0) / maxDur), v = v }
		nb.tries[i] = t
		if v > night.best then night.best = v; night.bestT = t end
		if r.ok then night.kill = true end
		if v > bestV then bestV, bestIdx = v, i end
		-- primera muerte de cada derrota
		for name in pairs(r.p or {}) do nb.played[name] = (nb.played[name] or 0) + 1 end
		local d = r.deaths and r.deaths[1]
		if d and not r.ok then
			local k = d.s or d.sn or "?"
			local e = nb.causes[k]
			if not e then e = { id = d.s, sn = d.sn, n = 0, av = d.s and avSet[d.s] }; nb.causes[k] = e end
			e.n = e.n + 1
			nb.first[d.n] = (nb.first[d.n] or 0) + 1
			nb.class = nb.class or {}
			nb.class[d.n] = r.p[d.n] and r.p[d.n].c
		end
	end
	nb.bestIdx = bestIdx
	nb.since = bestIdx and (#list - bestIdx) or 0
	nb.time = 0
	for _, n in ipairs(nb.nights) do nb.time = nb.time + math.max(0, n.finish - n.start) end
	nb.wipes = b.pulls - b.kills
	-- tendencia: últimos 5 contra los 5 anteriores
	if #list >= 6 then
		local function Avg(from, to, fn)
			local s, n = 0, 0
			for i = math.max(1, from), to do s, n = s + fn(nb.tries[i]), n + 1 end
			return n > 0 and s / n or 0
		end
		local last, prev = #list, #list - 5
		nb.trend = {
			prog = nb.byHP and { Avg(prev + 1, last, function(t) return t.prog or 0 end), Avg(prev - 4, prev, function(t) return t.prog or 0 end) } or nil,
			dur = { Avg(prev + 1, last, function(t) return t.r.dur or 0 end), Avg(prev - 4, prev, function(t) return t.r.dur or 0 end) },
			deaths = { Avg(prev + 1, last, function(t) return Deaths(t.r) end), Avg(prev - 4, prev, function(t) return Deaths(t.r) end) },
			av = { Avg(prev + 1, last, function(t) return Avoidable(t.r) end), Avg(prev - 4, prev, function(t) return Avoidable(t.r) end) },
		}
	end
	-- listas ordenadas
	nb.causeList = {}
	for _, e in pairs(nb.causes) do nb.causeList[#nb.causeList + 1] = e end
	table.sort(nb.causeList, function(x, y) return x.n > y.n end)
	nb.firstList = {}
	for name, n in pairs(nb.first) do
		local played = nb.played[name] or n
		nb.firstList[#nb.firstList + 1] = { name = name, n = n, played = played, rate = n / math.max(1, played) }
	end
	table.sort(nb.firstList, function(x, y) if x.rate ~= y.rate then return x.rate > y.rate end return x.n > y.n end)
	cache[b.name] = nb
	return nb
end

local function BestText(nb, t)
	if not t then return "—" end
	if t.r.ok then return (L("victoria en %s")):format(Dur(t.r.dur)) end
	if nb.byHP then return ("%d%%"):format((t.prog or 0) * 100) end
	return Dur(t.r.dur)
end

-------------------------------------------------------------------------------
-- Gráfico: una barra por intento, agrupadas por noche
-------------------------------------------------------------------------------
local function BarEnter(self)
	local t, nb = self.t, self.nb
	if not t then return end
	local r = t.r
	GameTooltip:SetOwner(self, "ANCHOR_TOP")
	GameTooltip:SetText((L("Intento %d · %s")):format(t.i, H.Date(r.at or 0, "%d/%m")), 1, 1, 1)
	GameTooltip:AddLine((L("%dº de esa noche · %s")):format(t.inNight, r.ok and L("|cff40ff40victoria|r") or L("|cffff6060derrota|r")))
	GameTooltip:AddLine((L("Duración: %s")):format(Dur(r.dur)), 0.85, 0.85, 0.85)
	if nb.byHP and not r.ok then GameTooltip:AddLine((L("Se le bajó al jefe: %d%%")):format((t.prog or 0) * 100), 0.85, 0.85, 0.85) end
	local d = r.deaths and r.deaths[1]
	if d then GameTooltip:AddLine((L("Primera muerte: %s (%s) a los %s")):format(H.Short(d.n), SpellName(d.s, d.sn), Dur(d.t or 0)), 0.85, 0.85, 0.85, true) end
	GameTooltip:AddLine((L("Muertes: %d")):format(Deaths(r)), 0.85, 0.85, 0.85)
	if H.ShowEncounterDetail then GameTooltip:AddLine(L("Clic: ver el registro detallado"), 0.6, 0.6, 0.6) end
	GameTooltip:Show()
end

local function DrawChart(f, nb)
	local ch = f.chart
	ch.bars = ch.bars or {}
	ch.dates = ch.dates or {}
	local tries = nb and nb.tries or {}
	local from = math.max(1, #tries - MAX_BARS + 1)
	local W = math.max(10, ch:GetWidth() - 8)
	local Hh = math.max(10, ch:GetHeight() - 34)
	local count = #tries - from + 1
	local nights = 0
	local prevNight
	for i = from, #tries do if tries[i].night ~= prevNight then nights = nights + 1; prevNight = tries[i].night end end
	local GAP = 8
	local bw = count > 0 and math.max(2, math.min(26, math.floor((W - GAP * math.max(0, nights - 1)) / count) - 1)) or 0
	local x, used, usedD = 4, 0, 0
	local runBest = 0
	prevNight = nil
	for i = 1, from - 1 do runBest = math.max(runBest, tries[i].frac) end
	for i = from, #tries do
		local t = tries[i]
		if t.night ~= prevNight then
			if prevNight then x = x + GAP end
			usedD = usedD + 1
			local fs = ch.dates[usedD]
			if not fs then fs = ch:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall"); ch.dates[usedD] = fs end
			fs:ClearAllPoints(); fs:SetPoint("TOPLEFT", ch, "BOTTOMLEFT", x, 16)
			fs:SetText(H.Date(t.night.at, "%d/%m")); fs:Show()
			prevNight = t.night
		end
		used = used + 1
		local b = ch.bars[used]
		if not b then
			b = CreateFrame("Button", nil, ch)
			b.tex = b:CreateTexture(nil, "ARTWORK"); b.tex:SetTexture(UI.WHITE)
			b.tex:SetPoint("BOTTOMLEFT"); b.tex:SetPoint("BOTTOMRIGHT")
			b.best = b:CreateTexture(nil, "OVERLAY"); b.best:SetColorTexture(1, 0.82, 0.2, 0.9); b.best:SetHeight(2)
			b.best:SetPoint("LEFT"); b.best:SetPoint("RIGHT")
			b:SetScript("OnEnter", BarEnter)
			b:SetScript("OnLeave", function() GameTooltip:Hide() end)
			b:SetScript("OnClick", function(self) if self.t and H.ShowEncounterDetail then H.ShowEncounterDetail(self.t.r) end end)
			ch.bars[used] = b
		end
		b.t, b.nb = t, nb
		b:ClearAllPoints()
		b:SetPoint("BOTTOMLEFT", ch, "BOTTOMLEFT", x, 20)
		b:SetSize(bw, Hh)
		b.tex:SetHeight(math.max(2, t.frac * Hh))
		if t.r.ok then b.tex:SetVertexColor(0.25, 0.8, 0.3, 1) else b.tex:SetVertexColor(0.8, 0.25, 0.22, 0.95) end
		runBest = math.max(runBest, t.frac)
		b.best:ClearAllPoints()
		b.best:SetPoint("LEFT", b, "BOTTOMLEFT", 0, runBest * Hh)
		b.best:SetPoint("RIGHT", b, "BOTTOMRIGHT", 0, runBest * Hh)
		b:Show()
		x = x + bw + 1
	end
	for i = used + 1, #ch.bars do ch.bars[i]:Hide() end
	for i = usedD + 1, #ch.dates do ch.dates[i]:Hide() end
	if not nb then f.chartTitle:SetText("") return end
	local what = nb.byHP and L("alto: cuánto se le bajó al jefe") or L("alto: duración del intento (la vida del jefe se aprende con la primera victoria)")
	f.chartTitle:SetText((L("Cada intento, por noche · %s · línea dorada: el mejor hasta ese momento%s")):format(what,
		#tries > MAX_BARS and (L(" · últimos %d")):format(MAX_BARS) or ""))
end

-------------------------------------------------------------------------------
-- Textos
-------------------------------------------------------------------------------
local function TrendPart(label, pair, higherBetter, fmt)
	if not pair then return nil end
	local now, before = pair[1], pair[2]
	local better = higherBetter and now > before or (not higherBetter and now < before)
	local same = math.abs(now - before) < 1e-6
	local color = same and "|cffaaaaaa" or (better and "|cff40ff40" or "|cffff6060")
	return ("%s %s%s|r |cff888888(%s)|r"):format(label, color, fmt(now), fmt(before))
end

local function HeaderText(nb)
	local b = nb.b
	local status = b.kills > 0 and (L("|cff40ff40Derrotado el %s|r")):format(H.Date(b.first, "%d/%m/%Y")) or L("|cffffd100En progreso|r")
	local best = nb.bestIdx and nb.tries[nb.bestIdx]
	local lines = {
		("|cffffd100%s|r  |cff888888%s|r   %s"):format(b.name, b.zone or "", status),
		"",
		(L("Intentos |cffffffff%d|r   ·   Tiempo en el jefe |cffffffff%s|r   ·   Noches |cffffffff%d|r")):format(b.pulls, Dur(nb.time), #nb.nights),
		(L("Mejor intento |cffffffff%s|r (el %dº)   ·   Intentos desde el mejor |cffffffff%d|r")):format(BestText(nb, best), nb.bestIdx or 0, nb.since),
	}
	if b.kills > 0 then lines[#lines + 1] = (L("Victorias |cff40ff40%d|r   ·   Mejor tiempo |cffffffff%s|r")):format(b.kills, Dur(b.best)) end
	if nb.trend then
		local tr = nb.trend
		local parts = {}
		parts[#parts + 1] = TrendPart(L("avance"), tr.prog, true, function(v) return ("%d%%"):format(v * 100) end)
		-- sin victoria, durar más es mejor; con victorias, terminar antes
		parts[#parts + 1] = TrendPart(L("duración"), tr.dur, b.kills == 0, Dur)
		parts[#parts + 1] = TrendPart(L("muertes"), tr.deaths, false, function(v) return ("%.1f"):format(v) end)
		if tr.av[1] > 0 or tr.av[2] > 0 then parts[#parts + 1] = TrendPart(L("daño evitable"), tr.av, false, H.Abbrev) end
		lines[#lines + 1] = ""
		lines[#lines + 1] = L("|cffffd100Últimos 5 contra los 5 anteriores:|r")
		lines[#lines + 1] = table.concat(parts, "   ·   ")
	end
	return table.concat(lines, "\n")
end

local function CausesText(nb)
	if #nb.causeList == 0 then return L("|cff888888Sin derrotas con muertes registradas.|r") end
	local total = 0
	for _, e in ipairs(nb.causeList) do total = total + e.n end
	local lines = {}
	for i, e in ipairs(nb.causeList) do
		if i > 12 then break end
		local name = SpellName(e.id, e.sn)
		lines[#lines + 1] = ("%s%s|r  |cffffffff%d|r  |cff888888%d%%|r"):format(e.av and "|cffffb030" or "|cffdddddd", name, e.n, e.n / total * 100 + 0.5)
	end
	lines[#lines + 1] = ""
	lines[#lines + 1] = L("|cff888888En ámbar, las que el juego marca como evitables.|r")
	return table.concat(lines, "\n")
end

local function FirstText(nb)
	if #nb.firstList == 0 then return L("|cff888888Sin datos todavía.|r") end
	local lines = {}
	for i, e in ipairs(nb.firstList) do
		if i > 12 then break end
		lines[#lines + 1] = (L("%s  |cffffffff%d|r de %d  |cff888888%d%%|r")):format(H.ColorName(e.name, nb.class and nb.class[e.name]), e.n, e.played, e.rate * 100 + 0.5)
	end
	lines[#lines + 1] = ""
	lines[#lines + 1] = L("|cff888888Relativo a los intentos que jugó cada uno.|r")
	return table.concat(lines, "\n")
end

local function NightsText(nb)
	local lines = {}
	for i = #nb.nights, 1, -1 do
		local n = nb.nights[i]
		lines[#lines + 1] = (L("%s %s  ·  %d intentos  ·  mejor: %s")):format(H.DayName(n.at), H.Date(n.at, "%d/%m"), n.n,
			n.kill and L("|cff40ff40victoria|r") or BestText(nb, n.bestT))
	end
	return table.concat(lines, "\n")
end

local function DiscordText(nb)
	local b = nb.b
	local best = nb.bestIdx and nb.tries[nb.bestIdx]
	local out = {}
	out[#out + 1] = ("**%s**%s"):format(b.name, b.kills > 0 and (L(" · derrotado el %s")):format(H.Date(b.first, "%d/%m")) or L(" · en progreso"))
	out[#out + 1] = (L("%d intentos en %d noches (%s en el jefe) · mejor intento: %s")):format(b.pulls, #nb.nights, Dur(nb.time), BestText(nb, best))
	if nb.since > 0 and b.kills == 0 then out[#out + 1] = (L("%d intentos desde el mejor")):format(nb.since) end
	if nb.trend then
		local tr = nb.trend
		out[#out + 1] = (L("Últimos 5: %s de duración y %.1f muertes por intento (antes %s y %.1f)")):format(Dur(tr.dur[1]), tr.deaths[1], Dur(tr.dur[2]), tr.deaths[2])
	end
	if nb.causeList[1] then
		local e = nb.causeList[1]
		out[#out + 1] = (L("Lo que más termina los intentos: %s (%d veces)")):format(SpellName(e.id, e.sn), e.n)
	end
	if nb.firstList[1] then
		local parts = {}
		for i = 1, math.min(3, #nb.firstList) do parts[i] = ("%s %d/%d"):format(H.Short(nb.firstList[i].name), nb.firstList[i].n, nb.firstList[i].played) end
		out[#out + 1] = L("Primeros en caer: ") .. table.concat(parts, ", ")
	end
	return table.concat(out, "\n")
end

-------------------------------------------------------------------------------
-- Página
-------------------------------------------------------------------------------
local function Build(f)
	local hdr = UI.Header(f, L("Progreso por jefe"))
	hdr:SetPoint("TOPLEFT", 4, -4)
	f.core = UI.Dropdown(f, 160, CoreItems, function() return state.core end, function(v) state.core = v; UI.RefreshCurrent() end)
	f.core:SetPoint("TOPRIGHT", -4, -2)
	f.scope = UI.Dropdown(f, 200, ScopeItems, function() return state.scope end, function(v) state.scope = v; state.boss = nil; UI.RefreshCurrent() end)
	f.scope:SetPoint("RIGHT", f.core, "LEFT", -6, 0)

	local cols = { { L("Jefe"), 8 }, { L("Intentos"), 170 }, { L("Victorias"), 226 }, { L("Primera"), 288 }, { L("Mejor"), 352 } }
	local lp = UI.Panel(f)
	lp:SetPoint("TOPLEFT", 0, -30); lp:SetSize(410, 210)
	for _, c in ipairs(cols) do local t = UI.Text(lp, "GameFontNormalSmall", c[1]); t:SetPoint("TOPLEFT", c[2], -6) end
	f.list = UI.List(lp, 20, function(row)
		row.name = UI.Text(row, "GameFontHighlightSmall"); row.name:SetPoint("LEFT", 6, 0); row.name:SetWidth(160); row.name:SetWordWrap(false)
		row.pulls = UI.Text(row, "GameFontHighlightSmall"); row.pulls:SetPoint("LEFT", 168, 0)
		row.kills = UI.Text(row, "GameFontHighlightSmall"); row.kills:SetPoint("LEFT", 224, 0)
		row.first = UI.Text(row, "GameFontHighlightSmall"); row.first:SetPoint("LEFT", 286, 0)
		row.best = UI.Text(row, "GameFontHighlightSmall"); row.best:SetPoint("LEFT", 350, 0)
		row.sel = row:CreateTexture(nil, "BACKGROUND"); row.sel:SetAllPoints(); row.sel:SetColorTexture(UI.ACCENT[1], UI.ACCENT[2], UI.ACCENT[3], 0.15)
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

	-- cabecera del jefe con las cifras y la tendencia
	local ip = UI.Panel(f)
	ip:SetPoint("TOPLEFT", lp, "TOPRIGHT", 8, 0); ip:SetPoint("TOPRIGHT", 0, -30); ip:SetHeight(210)
	f.info = UI.ScrollText(ip, "GameFontHighlight")
	f.info:SetPoint("TOPLEFT", 10, -8); f.info:SetPoint("BOTTOMRIGHT", -10, 32)
	f.copy = UI.Button(ip, L("Copiar para Discord"), 150, 22, function()
		if f.nb then UI.ShowCopy(L("Progreso del jefe (Discord)"), DiscordText(f.nb)) end
	end)
	f.copy:SetPoint("BOTTOMRIGHT", -8, 8)

	-- gráfico de intentos
	local cp = UI.Panel(f)
	cp:SetPoint("TOPLEFT", 0, -248); cp:SetPoint("RIGHT"); cp:SetHeight(200)
	f.chartTitle = UI.Text(cp, "GameFontNormalSmall", ""); f.chartTitle:SetPoint("TOPLEFT", 8, -6); f.chartTitle:SetPoint("RIGHT", -8, 0); f.chartTitle:SetJustifyH("LEFT")
	f.chart = CreateFrame("Frame", nil, cp)
	f.chart:SetPoint("TOPLEFT", 4, -22); f.chart:SetPoint("BOTTOMRIGHT", -4, 2)
	f.chart:SetScript("OnSizeChanged", function() DrawChart(f, f.nb) end)

	-- abajo: qué termina los intentos · quién cae primero · por noche
	local function Box(title, anchor, last)
		local p = UI.Panel(f)
		if anchor then p:SetPoint("TOPLEFT", anchor, "TOPRIGHT", 8, 0) else p:SetPoint("TOPLEFT", cp, "BOTTOMLEFT", 0, -8) end
		p:SetPoint("BOTTOM")
		if last then p:SetPoint("RIGHT") else p:SetWidth(300) end
		local t = UI.Text(p, "GameFontNormal", title); t:SetPoint("TOPLEFT", 8, -6)
		p.text = UI.ScrollText(p, "GameFontHighlightSmall")
		p.text:SetPoint("TOPLEFT", 8, -26); p.text:SetPoint("BOTTOMRIGHT", -8, 6)
		return p
	end
	f.causes = Box(L("Qué termina los intentos (primera muerte)"))
	f.firsts = Box(L("Quién cae primero"), f.causes)
	f.nights = Box(L("Por noche"), f.firsts, true)

	f.empty = UI.Text(f, "GameFontDisable", L("Sin encuentros registrados todavía."), "CENTER")
	f.empty:SetPoint("CENTER")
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
		f.nb = nil
		f.info:SetText(""); f.causes.text:SetText(""); f.firsts.text:SetText(""); f.nights.text:SetText("")
		DrawChart(f, nil)
		return
	end
	local nb = Notebook(b)
	f.nb = nb
	f.info:SetText(HeaderText(nb))
	f.causes.text:SetText(CausesText(nb))
	f.firsts.text:SetText(FirstText(nb))
	f.nights.text:SetText(NightsText(nb))
	DrawChart(f, nb)
end

UI.RegisterPage("progress", "Progreso", "Interface\\Icons\\Achievement_Boss_Ragnaros", Build, Refresh, 52)
