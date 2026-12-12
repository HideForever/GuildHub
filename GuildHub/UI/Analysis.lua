-- GuildHub :: análisis de desempeño por core (ranking, evolución, asistencia)
local _, H = ...
local L = H.L
local UI, D = H.UI, H.Data
local RL = H.RaidLog

local state = { core = false, scope = false, boss = false, metric = "dps", nights = 10, kills = true, sel = {} }
local pageFrame
local SERIES_COLORS = {
	{ 0.95, 0.75, 0.2 }, { 0.3, 0.75, 1 }, { 0.5, 1, 0.4 }, { 1, 0.4, 0.4 }, { 0.8, 0.5, 1 },
}

local metrics = RL.METRIC_LIST
local function MetricInfo(key)
	for _, m in ipairs(metrics) do if m.key == key then return m end end
	return RL.METRIC_LIST[1]
end

local function FmtValue(v)
	if MetricInfo(state.metric).count then return ("%.1f"):format(v) end
	return H.Abbrev(v)
end

local function InScope(r)
	return RL.ScopeMatch(state.scope, RL.Kind(r), r.zone)
end

-- Encuentros que pasan los filtros, recortados a las últimas N noches.
local function Filtered()
	local day = type(state.nights) == "string" and state.nights:match("^d:(.+)$")
	local list = RL.Encounters(function(r)
		if state.core and r.core ~= state.core then return false end
		if not InScope(r) then return false end
		if state.boss and r.name ~= state.boss then return false end
		if state.kills and not r.ok then return false end
		return true
	end)
	if day then
		-- un día puntual: los días se calculan sobre todos los encuentros (no sólo los filtrados)
		local keep = {}
		for _, r in ipairs(RL.Encounters()) do keep[r] = r.day == day end
		local cut = {}
		for _, r in ipairs(list) do if keep[r] then cut[#cut + 1] = r end end
		list = cut
	end
	local nights, order = {}, {}
	for _, r in ipairs(list) do
		local k = RL.NightKey(r)
		if not nights[k] then nights[k] = { key = k, at = r.at or 0, encs = {} }; order[#order + 1] = nights[k] end
		local n = nights[k]
		n.encs[#n.encs + 1] = r
	end
	table.sort(order, function(a, b) return a.at < b.at end)
	if type(state.nights) == "number" and #order > state.nights then
		local cut = {}
		for i = #order - state.nights + 1, #order do cut[#cut + 1] = order[i] end
		order = cut
	end
	local encs = {}
	for _, n in ipairs(order) do for _, r in ipairs(n.encs) do encs[#encs + 1] = r end end
	return encs, order
end

-- Valor de un jugador en un encuentro (las muertes cuentan 0 si hubo medidor).
local function ValueOf(r, row)
	local v = RL.Value(row, state.metric)
	if v == nil and r.meter and MetricInfo(state.metric).count then v = 0 end
	return v
end

local function Aggregate(encs)
	local agg = {}
	for _, r in ipairs(encs) do
		if r.meter then
			for name, row in pairs(r.p) do
				local v = ValueOf(r, row)
				if v then
					local a = agg[name]
					if not a then a = { name = name, c = row.c, sum = 0, n = 0, best = 0 }; agg[name] = a end
					a.sum, a.n = a.sum + v, a.n + 1
					if v > a.best then a.best = v end
					a.c = a.c or row.c
				end
			end
		end
	end
	local out = {}
	for _, a in pairs(agg) do a.avg = a.sum / a.n; out[#out + 1] = a end
	table.sort(out, function(x, y) return x.avg > y.avg end)
	return out
end

-------------------------------------------------------------------------------
-- Detalle de un encuentro
-------------------------------------------------------------------------------
local detail
local function SpellLabel(id, fallback)
	local n = id and C_Spell and C_Spell.GetSpellName and H.Plain(C_Spell.GetSpellName(id))
	local icon = id and C_Spell and C_Spell.GetSpellTexture and H.Plain(C_Spell.GetSpellTexture(id))
	return (icon and ("|T%s:14|t "):format(icon) or "") .. (n or fallback or (id and (L("hechizo ") .. id)) or "?")
end

-------------------------------------------------------------------------------
-- Desglose por habilidad de un jugador en un encuentro
-------------------------------------------------------------------------------
local SP_TABS = {
	{ key = "dmg",  label = "Daño",           ps = true },
	{ key = "heal", label = "Sanación",       ps = true },
	{ key = "ab",   label = "Absorciones" },
	{ key = "tk",   label = "Daño recibido" },
	{ key = "ki",   label = "Interrupciones", count = true },
	{ key = "di",   label = "Disipaciones",   count = true },
	{ key = "foe",  label = "Objetivos",      ps = true },
}
H.LT(SP_TABS)

-- Daño del jugador a cada enemigo (sale de rec.foes).
local function FoeEntries(rec, name)
	local out = {}
	for _, foe in ipairs(rec.foes or {}) do
		local a = foe.by and foe.by[name]
		if a and a > 0 then out[#out + 1] = { label = foe.n, a = a } end
	end
	table.sort(out, function(x, y) return x.a > y.a end)
	return out
end

local function TabEntries(rec, name, key)
	if key == "foe" then return FoeEntries(rec, name) end
	local p = rec.p[name]
	return p and p.sp and p.sp[key] or {}
end

-- Pociones y piedras de salud: hechizos de sanación con esos nombres.
local POTION_WORDS = { "potion", "poción", "pocion", "healthstone", "piedra de salud", "piedra de vida" }
local potionCache = {}
local function IsPotion(id)
	if potionCache[id] ~= nil then return potionCache[id] end
	local n = C_Spell and C_Spell.GetSpellName and H.Plain(C_Spell.GetSpellName(id))
	local hit = false
	if type(n) == "string" then
		n = n:lower()
		for _, w in ipairs(POTION_WORDS) do if n:find(w, 1, true) then hit = true break end end
	end
	if n then potionCache[id] = hit end
	return hit
end
-- pestaña que corresponde a la métrica elegida en el análisis
local METRIC_TAB = { dps = "dmg", dmg = "dmg", hps = "heal", heal = "heal", ab = "ab", tk = "tk", av = "tk", ki = "ki", di = "di" }

local breakdown
local function FmtTime(s)
	s = math.floor((s or 0) + 0.5)
	return ("%d:%02d"):format(math.floor(s / 60), s % 60)
end

local function BreakdownTip(row)
	local e = row.item
	if not e then return end
	GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
	GameTooltip:SetText(e.label, 1, 1, 1)
	GameTooltip:AddDoubleLine(L("Total"), e.count and tostring(e.a) or H.Abbrev(e.a), 0.8, 0.8, 0.8, 1, 1, 1)
	GameTooltip:AddDoubleLine(L("Porcentaje"), ("%.1f%%"):format(e.pct), 0.8, 0.8, 0.8, 1, 1, 1)
	if e.ps then GameTooltip:AddDoubleLine(L("Por segundo"), H.Abbrev(e.ps), 0.8, 0.8, 0.8, 1, 1, 1) end
	if e.n then GameTooltip:AddDoubleLine(L("Fuente"), e.n, 0.8, 0.8, 0.8, 1, 1, 1) end
	if e.u and e.u ~= e.n then
		local cr, cg, cb = 1, 1, 1
		if e.uc then cr, cg, cb = H.ClassColor(e.uc) end
		GameTooltip:AddDoubleLine(e.pet and L("Mascota") or (e.mob and L("Enemigo") or L("Unidad")), e.u, 0.8, 0.8, 0.8, cr, cg, cb)
	end
	if e.av then GameTooltip:AddLine(L("Daño evitable"), 1, 0.5, 0.25) end
	if e.d then GameTooltip:AddLine(L("Letal"), 1, 0.25, 0.25) end
	if e.x then
		local keys = {}
		for k in pairs(e.x) do keys[#keys + 1] = k end
		table.sort(keys)
		for _, k in ipairs(keys) do
			local v = e.x[k]
			GameTooltip:AddDoubleLine(k, v == true and L("sí") or H.Abbrev(v), 0.6, 0.6, 0.6, 1, 1, 1)
		end
	end
	GameTooltip:Show()
end

local function ShowBreakdown(r, name, tab)
	local row = r and r.p and r.p[name]
	if not row then return end
	local w = breakdown
	if not w then
		w = UI.Window("GuildHubSpellBreakdown", "", 700, 500)
		w:SetFrameStrata("DIALOG")
		w.tabs = {}
		for i, t in ipairs(SP_TABS) do
			local b = UI.Button(w, t.label, 94, 22, function() w.tab = t.key; w:Draw() end)
			b:SetPoint("TOPLEFT", 10 + (i - 1) * 97, -34)
			b.key = t.key
			w.tabs[i] = b
		end
		w.sum = UI.Text(w, "GameFontHighlightSmall")
		w.sum:SetPoint("TOPLEFT", 12, -64); w.sum:SetWidth(676)
		local panel = UI.Panel(w)
		panel:SetPoint("TOPLEFT", 8, -84); panel:SetPoint("BOTTOMRIGHT", -8, 28)
		w.list = UI.List(panel, 20, function(rw)
			rw.name = UI.Text(rw, "GameFontHighlightSmall"); rw.name:SetPoint("LEFT", 4, 0); rw.name:SetWidth(230); rw.name:SetWordWrap(false)
			rw.bar = rw:CreateTexture(nil, "ARTWORK"); rw.bar:SetTexture(UI.WHITE)
			rw.bar:SetPoint("LEFT", 240, 0); rw.bar:SetHeight(14)
			rw.val = UI.Text(rw, "GameFontHighlightSmall", nil, "RIGHT"); rw.val:SetPoint("RIGHT", -6, 0)
			rw:SetScript("OnEnter", BreakdownTip)
			rw:SetScript("OnLeave", function() GameTooltip:Hide() end)
		end, function(rw, e)
			rw.name:SetText(e.label)
			local width = math.max(10, rw:GetWidth() - 240 - 130)
			rw.bar:SetWidth(math.max(1, width * (e.frac or 0)))
			rw.bar:SetVertexColor(w.cr or 0.6, w.cg or 0.6, w.cb or 0.6, 0.85)
			rw.val:SetText(("%s  |cffaaaaaa%.1f%%|r"):format(e.count and tostring(e.a) or H.Abbrev(e.a), e.pct))
		end)
		w.list:SetPoint("TOPLEFT", 4, -4); w.list:SetPoint("BOTTOMRIGHT", -4, 4)
		w.empty = UI.Text(panel, "GameFontDisable", "", "CENTER")
		w.empty:SetPoint("CENTER"); w.empty:SetWidth(520)
		w.note = UI.Text(w, "GameFontDisableSmall")
		w.note:SetPoint("BOTTOMLEFT", 12, 10); w.note:SetPoint("RIGHT", -12, 0)
		w.note:SetText(L("Pasá el mouse por una habilidad para ver todos sus datos. Se guardan las 20 principales de cada estadística."))
		function w:Draw()
			local rec, p = self.rec, self.rec.p[self.name]
			local def
			for i, t in ipairs(SP_TABS) do
				local has = #TabEntries(rec, self.name, t.key) > 0
				local b = self.tabs[i]
				local on = self.tab == t.key
				if on then def = t end
				b:SetEnabled(has)
				b.text:SetTextColor(on and 1 or (has and 0.7 or 0.35), on and 0.82 or (has and 0.7 or 0.35), on and 0.3 or (has and 0.7 or 0.35))
			end
			local list = TabEntries(rec, self.name, self.tab)
			local total = p[self.tab] or 0
			local listed = 0
			for _, e in ipairs(list) do listed = listed + e.a end
			if total < listed then total = listed end
			-- total de la banda en esta estadística, para el porcentaje del jugador
			local raid = 0
			if self.tab == "foe" then
				for _, foe in ipairs(rec.foes or {}) do raid = raid + (foe.a or 0) end
			else
				for _, q in pairs(rec.p) do raid = raid + (q[self.tab] or 0) end
			end
			local items = {}
			local top = list[1] and list[1].a or 0
			for _, e in ipairs(list) do
				local label = e.label or SpellLabel(e.id)
				local who = e.n or e.u
				if who then label = label .. " |cff888888(" .. who .. ")|r" end
				if e.av then label = label .. " |cffff8040E|r" end
				if e.d then label = label .. " |cffff4040L|r" end
				items[#items + 1] = {
					label = label, a = e.a, n = e.n, av = e.av, d = e.d, x = e.x, count = def and def.count,
					u = e.u, uc = e.uc, pet = e.pet, mob = e.mob,
					pct = total > 0 and e.a / total * 100 or 0, frac = top > 0 and e.a / top or 0,
					ps = def and def.ps and rec.dur and rec.dur > 0 and e.a / rec.dur or nil,
				}
			end
			self.list:SetItems(items)
			self.empty:SetShown(#items == 0)
			self.empty:SetText((p.sp or self.tab == "foe") and L("Sin datos de esta estadística para este jugador.")
				or L("Este intento se registró sin desglose por habilidad (es anterior a esta función o el medidor no lo dio)."))
			local s = (L("%s: |cffffffff%s|r")):format(def and def.label or "?", def and def.count and tostring(total) or H.Abbrev(total))
			if def and def.ps and rec.dur and rec.dur > 0 then s = s .. (L("   por segundo: |cffffffff%s|r")):format(H.Abbrev(total / rec.dur)) end
			if raid > 0 then s = s .. (L("   |cffaaaaaa%.1f%% del total de la banda|r")):format(total / raid * 100) end
			s = s .. ("   |cffaaaaaa%s · %s|r"):format(FmtTime(rec.dur), rec.ok and L("Victoria") or L("Derrota"))
			self.sum:SetText(s)
		end
		breakdown = w
	end
	w.rec, w.name = r, name
	w.cr, w.cg, w.cb = H.ClassColor(row.c)
	w.title:SetText(("%s · %s"):format(H.ColorName(name, row.c), r.name or "?"))
	-- pestaña: la de la métrica elegida si tiene datos; si no, la primera con datos
	w.tab = tab
	if #TabEntries(r, name, w.tab) == 0 then
		for _, t in ipairs(SP_TABS) do if #TabEntries(r, name, t.key) > 0 then w.tab = t.key break end end
	end
	w.list.offset = 0
	w:Show()
	w:Raise()
	w:Draw()
end

-------------------------------------------------------------------------------
-- Daño por objetivo y pociones/piedras de un encuentro
-------------------------------------------------------------------------------
local extra
local function ExtraWindow()
	if extra then return extra end
	local w = UI.Window("GuildHubEncounterExtra", "", 560, 500)
	w:SetFrameStrata("DIALOG")
	w.sum = UI.Text(w, "GameFontHighlightSmall")
	w.sum:SetPoint("TOPLEFT", 12, -36); w.sum:SetWidth(536)
	local panel = UI.Panel(w)
	panel:SetPoint("TOPLEFT", 8, -56); panel:SetPoint("BOTTOMRIGHT", -8, 28)
	w.list = UI.List(panel, 20, function(rw)
		rw.name = UI.Text(rw, "GameFontHighlightSmall"); rw.name:SetPoint("LEFT", 4, 0); rw.name:SetWidth(240); rw.name:SetWordWrap(false)
		rw.bar = rw:CreateTexture(nil, "ARTWORK"); rw.bar:SetTexture(UI.WHITE)
		rw.bar:SetPoint("LEFT", 250, 0); rw.bar:SetHeight(14)
		rw.val = UI.Text(rw, "GameFontHighlightSmall", nil, "RIGHT"); rw.val:SetPoint("RIGHT", -6, 0)
	end, function(rw, e)
		rw.name:SetText(e.label)
		local width = math.max(10, rw:GetWidth() - 250 - 120)
		rw.bar:SetShown(e.frac ~= nil)
		rw.bar:SetWidth(math.max(1, width * (e.frac or 0)))
		rw.bar:SetVertexColor(e.r or 0.6, e.g or 0.6, e.b or 0.6, e.head and 0.95 or 0.75)
		rw.val:SetText(e.text or "")
	end)
	w.list:SetPoint("TOPLEFT", 4, -4); w.list:SetPoint("BOTTOMRIGHT", -4, 4)
	w.empty = UI.Text(panel, "GameFontDisable", "", "CENTER")
	w.empty:SetPoint("CENTER"); w.empty:SetWidth(500)
	w.note = UI.Text(w, "GameFontDisableSmall")
	w.note:SetPoint("BOTTOMLEFT", 12, 10); w.note:SetPoint("RIGHT", -12, 0)
	extra = w
	return w
end

local function ShowExtra(title, sum, items, empty, note)
	local w = ExtraWindow()
	w.title:SetText(title)
	w.sum:SetText(sum or "")
	w.note:SetText(note or "")
	w.list.offset = 0
	w.list:SetItems(items)
	w.empty:SetShown(#items == 0)
	w.empty:SetText(empty or "")
	w:Show()
	w:Raise()
end

local function ShowFoes(r)
	local items, total = {}, 0
	for _, foe in ipairs(r.foes or {}) do total = total + (foe.a or 0) end
	local top = r.foes and r.foes[1] and r.foes[1].a or 0
	for _, foe in ipairs(r.foes or {}) do
		items[#items + 1] = { head = true, label = "|cffffd100" .. foe.n .. "|r", frac = top > 0 and foe.a / top or 0, r = 0.85, g = 0.3, b = 0.25,
			text = ("%s  |cffaaaaaa%.1f%%|r"):format(H.Abbrev(foe.a), total > 0 and foe.a / total * 100 or 0) }
		local by = {}
		for name, a in pairs(foe.by or {}) do by[#by + 1] = { name = name, a = a } end
		table.sort(by, function(x, y) return x.a > y.a end)
		for _, b in ipairs(by) do
			local row = r.p[b.name]
			local c = row and row.c
			local cr, cg, cb = H.ClassColor(c)
			items[#items + 1] = { label = "    " .. H.ColorName(b.name, c), frac = foe.a > 0 and b.a / foe.a or 0, r = cr, g = cg, b = cb,
				text = ("%s  |cffaaaaaa%.1f%%|r"):format(H.Abbrev(b.a), foe.a > 0 and b.a / foe.a * 100 or 0) }
		end
	end
	ShowExtra((L("%s · Daño por objetivo")):format(r.name or "?"),
		(L("Daño total a enemigos: |cffffffff%s|r   ·   %d objetivos")):format(H.Abbrev(total), #(r.foes or {})),
		items,
		r.foes and "" or L("Este intento se registró sin daño por objetivo (es anterior a esta función o el medidor no lo dio)."),
		L("Por cada enemigo, cuánto daño recibió y qué jugador se lo hizo (porcentaje sobre ese enemigo)."))
end

local function ShowPotions(r)
	local items, users, total = {}, 0, 0
	local names = {}
	for name in pairs(r.p) do names[#names + 1] = name end
	table.sort(names)
	local found = {}
	for _, name in ipairs(names) do
		local row = r.p[name]
		local list = {}
		for _, e in ipairs(row.sp and row.sp.heal or {}) do
			if IsPotion(e.id) then list[#list + 1] = e end
		end
		if #list > 0 then found[#found + 1] = { name = name, c = row.c, list = list } end
	end
	local top = 0
	for _, f in ipairs(found) do for _, e in ipairs(f.list) do if e.a > top then top = e.a end end end
	for _, f in ipairs(found) do
		users = users + 1
		local cr, cg, cb = H.ClassColor(f.c)
		for _, e in ipairs(f.list) do
			total = total + e.a
			items[#items + 1] = { label = H.ColorName(f.name, f.c) .. "  " .. SpellLabel(e.id), frac = top > 0 and e.a / top or 0,
				r = cr, g = cg, b = cb, text = (L("%s curado")):format(H.Abbrev(e.a)) }
		end
	end
	local withData = false
	for _, row in pairs(r.p) do if row.sp then withData = true break end end
	ShowExtra((L("%s · Pociones y piedras de salud")):format(r.name or "?"),
		(L("%d jugadores las usaron   ·   curación total: |cffffffff%s|r")):format(users, H.Abbrev(total)),
		items,
		withData and L("Nadie usó pociones ni piedras de salud en este intento.")
			or L("Este intento se registró sin desglose por habilidad (es anterior a esta función o el medidor no lo dio)."),
		L("Sale de la sanación de cada jugador. El juego no dice cuántas veces se usaron, sólo cuánto curaron."))
end

local function ShowDetail(r)
	if not detail then
		detail = UI.Window("GuildHubEncounterDetail", "", 760, 540)
		detail:SetFrameStrata("DIALOG")
		detail.info = UI.Text(detail, "GameFontHighlightSmall")
		detail.info:SetPoint("TOPLEFT", 10, -34); detail.info:SetWidth(300)
		detail.potBtn = UI.Button(detail, L("Consumibles"), 140, 22, function()
			local r = detail.rec
			if not r then return end
			if H.LogView.HasCons(r) then H.LogView.OpenCons(r) else ShowPotions(r) end
		end, L("Frascos, elixires, comida, aceites, pociones y explosivos de cada jugador: los que tenía al empezar el jefe y los que usó."))
		detail.potBtn:SetPoint("TOPRIGHT", -8, -30)
		detail.foeBtn = UI.Button(detail, L("Daño por objetivo"), 140, 22, function() if detail.rec then ShowFoes(detail.rec) end end,
			L("Cuánto daño recibió cada enemigo (jefe y adds) y quién se lo hizo."))
		detail.foeBtn:SetPoint("RIGHT", detail.potBtn, "LEFT", -6, 0)
		detail.logBtn = UI.Button(detail, L("Registro detallado"), 140, 22, function() if detail.rec then H.LogView.Open(detail.rec) end end,
			L("Golpes, críticos, fallos, casteos, muertes y más, sacados del registro de combate con la herramienta GuildHub Logs."))
		detail.logBtn:SetPoint("RIGHT", detail.foeBtn, "LEFT", -6, 0)
		-- línea de tiempo de muertes
		local tl = UI.Panel(detail)
		tl:SetPoint("TOPLEFT", 8, -66); tl:SetPoint("TOPRIGHT", -8, -66); tl:SetHeight(46)
		local tlt = UI.Text(tl, "GameFontNormalSmall", L("Muertes en el tiempo")); tlt:SetPoint("TOPLEFT", 6, -4)
		detail.axis = tl:CreateTexture(nil, "ARTWORK"); detail.axis:SetColorTexture(1, 1, 1, 0.25)
		detail.axis:SetPoint("BOTTOMLEFT", 10, 12); detail.axis:SetPoint("BOTTOMRIGHT", -10, 12); detail.axis:SetHeight(2)
		detail.tStart = UI.Text(tl, "GameFontDisableSmall", "0:00"); detail.tStart:SetPoint("BOTTOMLEFT", 8, 0)
		detail.tEnd = UI.Text(tl, "GameFontDisableSmall", nil, "RIGHT"); detail.tEnd:SetPoint("BOTTOMRIGHT", -8, 0)
		detail.tl, detail.ticks = tl, {}
		-- ranking de la métrica
		local hint = UI.Text(detail, "GameFontDisableSmall", L("Clic en un jugador: desglose por habilidad"))
		hint:SetPoint("TOPLEFT", 12, -118)
		detail.chart = UI.BarChart(detail, 18, function(it)
			if it.key and detail.rec then ShowBreakdown(detail.rec, it.key, METRIC_TAB[state.metric] or "dmg") end
		end)
		detail.chart:SetPoint("TOPLEFT", 8, -134); detail.chart:SetPoint("BOTTOMLEFT", 8, 10); detail.chart:SetWidth(360)
		-- muertes
		local dp = UI.Panel(detail)
		dp:SetPoint("TOPLEFT", detail.chart, "TOPRIGHT", 8, 0); dp:SetPoint("RIGHT", -8, 0); dp:SetHeight(190)
		local dpt = UI.Text(dp, "GameFontNormalSmall", L("Muertes (golpe final · daño en sus últimos 5 s)")); dpt:SetPoint("TOPLEFT", 6, -4)
		detail.deaths = UI.List(dp, 18, function(row)
			row.t = UI.Text(row, "GameFontDisableSmall"); row.t:SetPoint("LEFT", 4, 0); row.t:SetWidth(34)
			row.n = UI.Text(row, "GameFontHighlightSmall"); row.n:SetPoint("LEFT", 40, 0); row.n:SetWidth(90); row.n:SetWordWrap(false)
			row.s = UI.Text(row, "GameFontHighlightSmall"); row.s:SetPoint("LEFT", 134, 0); row.s:SetPoint("RIGHT", -4, 0); row.s:SetWordWrap(false)
		end, function(row, d)
			row.t:SetText(d.t and ("%d:%02d"):format(math.floor(d.t / 60), d.t % 60) or "?")
			row.n:SetText(H.ColorName(d.n, d.c))
			local by = d.by and d.by ~= "" and (" |cff888888(" .. d.by .. ")|r") or ""
			row.s:SetText((d.s or d.sn) and (SpellLabel(d.s, d.sn) .. by .. (d.b and ("  |cffff8040%s|r"):format(H.Abbrev(d.b)) or "")) or L("|cff888888sin recapitulación|r"))
		end)
		detail.deaths:SetPoint("TOPLEFT", 4, -20); detail.deaths:SetPoint("BOTTOMRIGHT", -4, 4)
		-- daño recibido por habilidad
		local hp = UI.Panel(detail)
		hp:SetPoint("TOPLEFT", dp, "BOTTOMLEFT", 0, -8); hp:SetPoint("BOTTOMRIGHT", -8, 10)
		local hpt = UI.Text(hp, "GameFontNormalSmall", L("Daño recibido por habilidad (|cffff8040E|r evitable · |cffff4040L|r letal)")); hpt:SetPoint("TOPLEFT", 6, -4)
		detail.hurt = UI.BarChart(hp, 18)
		detail.hurt:SetPoint("TOPLEFT", 4, -20); detail.hurt:SetPoint("BOTTOMRIGHT", -4, 4)
	end
	local m = MetricInfo(state.metric)
	detail.rec = r
	detail.logBtn:SetEnabled(H.LogView.Has(r))
	detail.logBtn:SetShown(H.Logs.ENABLED)
	detail.title:SetText(("%s · %s"):format(r.name or "?", m.label))
	local count = 0
	for _ in pairs(r.p) do count = count + 1 end
	detail.info:SetText((L("%s   %s   %s   %d jugadores   %s")):format(
		H.Date(r.at, "%d/%m/%Y %H:%M"), r.ok and L("|cff40ff40Victoria|r") or L("|cffff4040Derrota|r"),
		r.dur and ("%d:%02d"):format(math.floor(r.dur / 60), math.floor(r.dur % 60)) or "?", count,
		r.meter and (L("Zona: ") .. (r.zone or "?")) or L("|cffff8040Sin datos del medidor de daño en este intento.|r")))
	local data = {}
	for name, row in pairs(r.p) do
		local v = ValueOf(r, row) or 0
		local cr, cg, cb = H.ClassColor(row.c)
		data[#data + 1] = { label = H.Short(name), value = v, r = cr, g = cg, b = cb, text = FmtValue(v), key = name }
	end
	table.sort(data, function(a, b) return a.value > b.value end)
	detail:Show()
	detail.chart:SetData(data)

	-- muertes y línea de tiempo
	local deaths = {}
	for _, d in ipairs(r.deaths or {}) do
		local c = r.p[d.n] and r.p[d.n].c
		deaths[#deaths + 1] = { t = d.t, n = d.n, s = d.s, sn = d.sn, by = d.by, b = d.b, c = c }
	end
	detail.deaths:SetItems(deaths)
	for _, tk in ipairs(detail.ticks) do tk:Hide() end
	local dur = r.dur or 0
	detail.tEnd:SetText(("%d:%02d"):format(math.floor(dur / 60), math.floor(dur % 60)))
	local width = detail.tl:GetWidth() - 20
	for i, d in ipairs(deaths) do
		local tk = detail.ticks[i]
		if not tk then
			tk = CreateFrame("Frame", nil, detail.tl)
			tk:SetSize(6, 16)
			tk.tex = tk:CreateTexture(nil, "OVERLAY"); tk.tex:SetAllPoints()
			tk:SetScript("OnEnter", function(self)
				GameTooltip:SetOwner(self, "ANCHOR_TOP")
				GameTooltip:SetText(self.text or "", 1, 1, 1)
				GameTooltip:Show()
			end)
			tk:SetScript("OnLeave", function() GameTooltip:Hide() end)
			detail.ticks[i] = tk
		end
		local x = (dur > 0 and d.t) and (d.t / dur * width) or 0
		tk:ClearAllPoints(); tk:SetPoint("BOTTOMLEFT", detail.tl, "BOTTOMLEFT", 10 + x - 3, 6)
		local cr, cg, cb = H.ClassColor(d.c)
		tk.tex:SetColorTexture(cr, cg, cb, 1)
		tk.text = ("%s  %s\n%s"):format(H.ColorName(d.n, d.c), d.t and ("%d:%02d"):format(math.floor(d.t / 60), d.t % 60) or "?", (d.s or d.sn) and SpellLabel(d.s, d.sn) or "")
		tk:Show()
	end

	-- habilidades que más daño hicieron
	local hurt = {}
	for _, h in ipairs(r.hurt or {}) do
		local tags = (h.av and " |cffff8040E|r" or "") .. (h.d and " |cffff4040L|r" or "")
		hurt[#hurt + 1] = { label = SpellLabel(h.id), value = h.a, r = h.av and 1 or 0.7, g = h.av and 0.5 or 0.3, b = 0.2,
			text = (L("%s · %d jug.%s")):format(H.Abbrev(h.a), h.n or 0, tags) }
	end
	detail.hurt:SetData(hurt)
end
-------------------------------------------------------------------------------
-- Exportación CSV
-------------------------------------------------------------------------------
local function ExportCSV(encs)
	local lines = { L("fecha;zona;jefe;resultado;duracion;jugador;clase;dps;hps;danio;sanacion;absorciones;recibido;evitable;muertes;interrupciones;disipaciones") }
	for _, r in ipairs(encs) do
		for name, p in pairs(r.p) do
			lines[#lines + 1] = table.concat({
				H.Date(r.at, "%Y-%m-%d %H:%M"), r.zone or "", r.name or "", r.ok and "victoria" or "derrota",
				r.dur and math.floor(r.dur) or "", name, p.c or "",
				p.dps and math.floor(p.dps) or "", p.hps and math.floor(p.hps) or "",
				p.dmg or "", p.heal or "", p.ab or "", p.tk or "", p.av or "", p.dt or 0, p.ki or "", p.di or "",
			}, ";")
		end
	end
	UI.ShowCopy(L("Exportar encuentros (CSV)"), table.concat(lines, "\n"))
end

-------------------------------------------------------------------------------
-- Página
-------------------------------------------------------------------------------
local function CoreItems()
	local items = { { value = false, text = L("Todos los cores") } }
	for id, r in pairs(H.G().rosters) do
		if type(r) == "table" and not r.del then items[#items + 1] = { value = id, text = r.name or id } end
	end
	table.sort(items, function(a, b) if a.value == false then return true elseif b.value == false then return false end return a.text < b.text end)
	return items
end

local function BossItems()
	local seen, items = {}, { { value = false, text = L("Todos los jefes") } }
	for _, r in ipairs(RL.Encounters(InScope)) do
		if r.name and not seen[r.name] then
			seen[r.name] = true
			items[#items + 1] = { value = r.name, text = r.name }
		end
	end
	table.sort(items, function(a, b) if a.value == false then return true elseif b.value == false then return false end return a.text < b.text end)
	return items
end

local function ScopeItems()
	local recs = {}
	for _, r in ipairs(RL.Encounters()) do recs[#recs + 1] = { kind = RL.Kind(r), zone = r.zone } end
	return RL.ScopeItems(recs)
end

local NIGHT_ITEMS = {
	{ value = 5, text = "Últimas 5 noches" }, { value = 10, text = "Últimas 10 noches" },
	{ value = 20, text = "Últimas 20 noches" }, { value = false, text = "Todo el historial" },
}

-- Además de "últimas N noches", cada día de banda por separado (el día empieza cuando se
-- empezó a registrar el combate, o con el primer jefe).
local function NightItems()
	local items = {}
	for _, it in ipairs(NIGHT_ITEMS) do items[#items + 1] = it end
	for _, d in ipairs(RL.Days(30)) do
		items[#items + 1] = {
			value = "d:" .. d.day,
			text = (L("Día %s · %s (%d)")):format(H.Date(d.at, "%d/%m/%Y"), table.concat(d.zl, ", "), d.n),
		}
	end
	return items
end

-------------------------------------------------------------------------------
-- Recargar los datos del registro y guía de uso
-------------------------------------------------------------------------------
-- Los datos de GuildHub-Logs.html sólo se leen al cargar la interfaz: hace falta /reload.
local function ReloadLogData()
	if InCombatLockdown() then H.Print(L("Esperá a salir de combate para recargar.")) return end
	UI.Confirm(L("Se recarga la interfaz (unos segundos) para leer los datos que guardaste con GuildHub-Logs.html. ¿Seguir?"), ReloadUI)
end

-- Cada paso puede resaltar una zona de la página (de un marco hasta otro).
local GUIDE = {
	{ "Qué es Análisis", "Junta todos los combates contra jefes. GuildHub guarda solo un resumen de cada uno al terminar (con el medidor de daño del juego activado).\n\nSi además procesás tu registro de combate con GuildHub-Logs.html, cada intento suma el detalle completo: cada hechizo, crítico, fallo, proc y muerte, con su línea de tiempo." },
	{ "Filtros", "Elegí el core, el alcance (banda o mazmorra), un jefe y cuántas noches mirar. «Sólo victorias» deja afuera los wipes.\n\nTodo lo de abajo se recalcula con estos filtros.", function(f) return f.dCore, f.cKills end },
	{ "Qué medir", "Cada pestaña es una estadística: DPS, sanación, escudos, daño recibido, interrupciones, disipaciones, muertes... El ranking y la evolución usan la que elijas.", function(f) return f.mTabs[1], f.mTabs[#f.mTabs] end },
	{ "Ranking", "El promedio de cada jugador en los encuentros filtrados.\n\nHacé clic en hasta 5 jugadores para compararlos noche a noche en el gráfico de la derecha.", function(f) return f.p1 end },
	{ "Evolución por noche", "Cómo cambia la estadística elegida en cada noche de banda. Sin nadie seleccionado muestra el total del grupo; «Limpiar» quita la selección.", function(f) return f.p2 end },
	{ "Asistencia", "En cuántas de las noches filtradas estuvo cada jugador.", function(f) return f.p3 end },
	{ "Encuentros", "Cada intento, del más nuevo al más viejo. Clic para el detalle: muertes (golpe final y daño de los últimos 5 s), lo que más daño hizo, pociones y daño por objetivo.\n\nEn el detalle, clic en un jugador abre su desglose por habilidad. El ícono de nota indica que el intento tiene registro detallado.", function(f) return f.p4 end },
	{ log = true, "Registro detallado", "1. Abrí tools\\GuildHub-Logs.html (Chrome o Edge) y tocá «Procesar registro».\n2. Tocá «Guardar en GuildHub».\n3. Acá, «Recargar registro» (o /reload).\n\nEn el detalle de un intento aparece «Registro detallado»: jugadores, habilidades, casteos, muertes paso a paso, utilidad y beneficios.", function(f) return f.reloadBtn end },
	{ log = true, "Línea de tiempo", "En «Registro detallado», clic en un jugador abre todo lo que hizo segundo a segundo: casteos, daño (críticos en dorado), sanación, daño recibido, recurso, procs y perjuicios.\n\nRueda: mover · Ctrl+rueda: zoom · pasá el mouse para ver qué pasó en cada momento · abajo, la lista de eventos (clic para centrar)." },
}
-- Sin el registro externo: sacar sus pasos y las menciones
if not H.Logs.ENABLED then
	for i = #GUIDE, 1, -1 do if GUIDE[i].log then table.remove(GUIDE, i) end end
	GUIDE[1][2] = "Junta todos los combates contra jefes. GuildHub guarda un resumen de cada uno al terminar, con el medidor de daño del juego (tiene que estar activado)."
	for _, st in ipairs(GUIDE) do
		if st[1] == "Encuentros" then
			st[2] = "Cada intento, del más nuevo al más viejo. Clic para el detalle: muertes (golpe final y daño de los últimos 5 s), lo que más daño hizo, pociones y daño por objetivo.\n\nEn el detalle, clic en un jugador abre su desglose por habilidad."
		end
	end
end
local guide
local function GuideShow(i)
	local g, f = guide, guide.page
	g.i = i
	local s = GUIDE[i]
	g.stepTitle:SetText(L(s[1]))
	g.body:SetText(L(s[2]))
	g.count:SetText(("%d / %d"):format(i, #GUIDE))
	g.prev:SetEnabled(i > 1)
	g.next:SetText(i == #GUIDE and L("¡Listo!") or L("Siguiente"))
	local a, b
	if s[3] then a, b = s[3](f) end
	g.mark:ClearAllPoints()
	if a and a:IsVisible() then
		b = (b and b:IsVisible()) and b or a
		g.mark:SetPoint("TOPLEFT", a, "TOPLEFT", -4, 4)
		g.mark:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 4, -4)
		g.mark:Show()
	else
		g.mark:Hide()
	end
end
local function GuideOpen(f)
	if not guide then
		local g = UI.Window("GuildHubAnalysisGuide", L("Guía de Análisis"), 430, 300)
		g:SetFrameStrata("DIALOG")
		g.icon:SetTexture("Interface\\Icons\\INV_Misc_Book_09")
		g.stepTitle = UI.Text(g, "GameFontNormalLarge"); g.stepTitle:SetPoint("TOPLEFT", 14, -42)
		g.body = UI.Text(g, "GameFontHighlight"); g.body:SetPoint("TOPLEFT", 14, -68); g.body:SetPoint("RIGHT", -14, 0)
		g.body:SetJustifyV("TOP"); g.body:SetSpacing(2)
		g.count = UI.Text(g, "GameFontDisableSmall"); g.count:SetPoint("BOTTOMLEFT", 14, 14)
		g.next = UI.Button(g, L("Siguiente"), 90, 22, function() if g.i < #GUIDE then GuideShow(g.i + 1) else g:Hide() end end)
		g.next:SetPoint("BOTTOMRIGHT", -12, 10)
		g.prev = UI.Button(g, L("Anterior"), 90, 22, function() if g.i > 1 then GuideShow(g.i - 1) end end)
		g.prev:SetPoint("RIGHT", g.next, "LEFT", -6, 0)
		g.skip = UI.Button(g, L("Saltar"), 80, 22, function() g:Hide() end)
		g.skip:SetPoint("RIGHT", g.prev, "LEFT", -6, 0)
		-- recuadro que resalta la zona de la que habla cada paso
		local mark = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
		mark:SetFrameStrata("DIALOG")
		mark:SetBackdrop({ edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 2 })
		mark:SetBackdropBorderColor(UI.ACCENT[1], UI.ACCENT[2], UI.ACCENT[3], 1)
		mark:EnableMouse(false)
		local acc = 0
		mark:SetScript("OnUpdate", function(self, e) acc = acc + e; self:SetAlpha(0.55 + 0.45 * math.abs(math.sin(acc * 3))) end)
		mark:Hide()
		g.mark = mark
		g:SetScript("OnHide", function() mark:Hide() end)
		f:HookScript("OnHide", function() g:Hide() end)
		guide = g
	end
	guide.page = f
	guide:ClearAllPoints()
	local main = _G.GuildHubMainFrame
	if main and main:IsShown() then guide:SetPoint("TOPLEFT", main, "TOPRIGHT", 10, 0) else guide:SetPoint("CENTER") end
	guide:Show()
	guide:Raise()
	GuideShow(1)
end

local function Build(f)
	local hdr = UI.Header(f, L("Análisis de desempeño"))
	hdr:SetPoint("TOPLEFT", 4, -4)
	f.helpBtn = UI.Button(f, "?", 24, 22, function() GuideOpen(f) end, L("Guía de uso de Análisis."))
	f.helpBtn:SetPoint("TOPRIGHT", -4, -2)
	f.reloadBtn = UI.Button(f, L("Recargar registro"), 130, 22, ReloadLogData,
		L("Después de guardar con GuildHub-Logs.html: recarga la interfaz para leer los intentos nuevos (es lo mismo que /reload)."))
	f.reloadBtn:SetPoint("RIGHT", f.helpBtn, "LEFT", -6, 0)
	f.mineBtn = UI.Button(f, L("Mi progreso"), 110, 22, function() H.Summary.ShowMine() end, L("Tu DPS/HPS en cada jefe a lo largo del tiempo, contra tu promedio y tu mejor marca. También con /gh progreso."))
	f.mineBtn:SetPoint("RIGHT", f.reloadBtn, "LEFT", -6, 0)
	if not H.Logs.ENABLED then
		f.reloadBtn:Hide()
		f.mineBtn:ClearAllPoints(); f.mineBtn:SetPoint("RIGHT", f.helpBtn, "LEFT", -6, 0)
	end
	f.nightBtn = UI.Button(f, L("Resumen de la noche"), 150, 22, function() H.Summary.ShowNight() end, L("Jefes, tiempos, muertes, los mejores, botín y consumibles de cada jugador en una noche. Se puede copiar para Discord. También con /gh noche."))
	f.nightBtn:SetPoint("RIGHT", f.mineBtn, "LEFT", -6, 0)

	local function Changed() f.dirty = true; UI.RefreshCurrent() end
	pageFrame = f
	H.AnalysisGuide = function() GuideOpen(f) end
	f.dCore = UI.Dropdown(f, 150, CoreItems, function() return state.core end, function(v) state.core = v; Changed() end)
	f.dCore:SetPoint("TOPLEFT", 4, -30)
	f.dScope = UI.Dropdown(f, 190, ScopeItems, function() return state.scope end, function(v) state.scope = v; state.boss = false; Changed() end)
	f.dScope:SetPoint("LEFT", f.dCore, "RIGHT", 6, 0)
	f.dBoss = UI.Dropdown(f, 180, BossItems, function() return state.boss end, function(v) state.boss = v; Changed() end)
	f.dBoss:SetPoint("LEFT", f.dScope, "RIGHT", 6, 0)
	f.dNights = UI.Dropdown(f, 140, NightItems, function() return state.nights end, function(v) state.nights = v; Changed() end)
	f.dNights:SetPoint("LEFT", f.dBoss, "RIGHT", 6, 0)
	-- qué ver: una pestaña por estadística (DPS, sanación, interrupciones, disipaciones, muertes...)
	f.mTabs = {}
	f.cKills = UI.Check(f, L("Sólo victorias"), function() return state.kills end, function(v) state.kills = v; Changed() end)
	f.cKills:SetPoint("LEFT", f.dNights, "RIGHT", 10, 0)
	local export = UI.Button(f, "CSV", 46, 22, function() ExportCSV((Filtered())) end, L("Exporta los encuentros filtrados para planillas."))
	export:SetPoint("TOPRIGHT", -4, -30)

	-- ranking
	local p1 = UI.Panel(f)
	p1:SetPoint("TOPLEFT", 0, -88); p1:SetSize(370, 250)
	f.p1 = p1
	f.rankTitle = UI.Text(p1, "GameFontNormal"); f.rankTitle:SetPoint("TOPLEFT", 8, -6)
	local rhint = UI.Text(p1, "GameFontDisableSmall", L("Clic: comparar (hasta 5)"), "RIGHT"); rhint:SetPoint("TOPRIGHT", -8, -8)
	f.rank = UI.BarChart(p1, 18, function(item)
		if state.sel[item.name] then state.sel[item.name] = nil
		else
			local n = 0
			for _ in pairs(state.sel) do n = n + 1 end
			if n >= 5 then H.Print(L("Podés comparar hasta 5 jugadores a la vez.")) return end
			state.sel[item.name] = true
		end
		Changed()
	end)
	f.rank:SetPoint("TOPLEFT", 4, -26); f.rank:SetPoint("BOTTOMRIGHT", -4, 4)

	-- evolución
	local p2 = UI.Panel(f)
	p2:SetPoint("TOPLEFT", p1, "TOPRIGHT", 8, 0); p2:SetPoint("BOTTOMRIGHT", p1, "BOTTOMRIGHT", 0, 0); p2:SetPoint("RIGHT", f, "RIGHT", 0, 0)
	f.lineTitle = UI.Text(p2, "GameFontNormal", L("Evolución por noche")); f.lineTitle:SetPoint("TOPLEFT", 8, -6)
	local clear = UI.Button(p2, L("Limpiar"), 60, 18, function() wipe(state.sel); Changed() end)
	clear:SetPoint("TOPRIGHT", -6, -4)
	f.line = UI.LineChart(p2)
	f.line:SetPoint("TOPLEFT", 4, -26); f.line:SetPoint("BOTTOMRIGHT", -4, 4)

	-- asistencia
	local p3 = UI.Panel(f)
	p3:SetPoint("TOPLEFT", p1, "BOTTOMLEFT", 0, -8); p3:SetPoint("BOTTOMLEFT", 0, 0); p3:SetWidth(370)
	f.attTitle = UI.Text(p3, "GameFontNormal", L("Asistencia")); f.attTitle:SetPoint("TOPLEFT", 8, -6)
	f.att = UI.BarChart(p3, 16)
	f.att:SetPoint("TOPLEFT", 4, -24); f.att:SetPoint("BOTTOMRIGHT", -4, 4)

	-- encuentros
	local p4 = UI.Panel(f)
	p4:SetPoint("TOPLEFT", p3, "TOPRIGHT", 8, 0); p4:SetPoint("BOTTOMRIGHT", 0, 0)
	f.encTitle = UI.Text(p4, "GameFontNormal", L("Encuentros")); f.encTitle:SetPoint("TOPLEFT", 8, -6)
	f.encs = UI.List(p4, 18, function(row)
		row.date = UI.Text(row, "GameFontDisableSmall"); row.date:SetPoint("LEFT", 4, 0); row.date:SetWidth(78)
		row.name = UI.Text(row, "GameFontHighlightSmall"); row.name:SetPoint("LEFT", 84, 0); row.name:SetWidth(170); row.name:SetWordWrap(false)
		row.res = UI.Text(row, "GameFontHighlightSmall"); row.res:SetPoint("LEFT", 258, 0); row.res:SetWidth(60)
		row.dur = UI.Text(row, "GameFontDisableSmall", nil, "RIGHT"); row.dur:SetPoint("RIGHT", -4, 0)
		row:SetScript("OnClick", function(self) if self.item then ShowDetail(self.item) end end)
	end, function(row, r)
		row.date:SetText(H.Date(r.at, "%d/%m %H:%M"))
		row.name:SetText((H.LogView.Has(r) and "|TInterface\\Icons\\INV_Misc_Note_02:12|t " or "") .. (r.name or "?"))
		row.res:SetText(r.ok and L("|cff40ff40Victoria|r") or L("|cffff4040Derrota|r"))
		row.dur:SetText((r.dur and ("%d:%02d"):format(math.floor(r.dur / 60), math.floor(r.dur % 60)) or "?") .. (r.meter and "" or " |cffff8040*|r"))
	end)
	f.encs:SetPoint("TOPLEFT", 4, -24); f.encs:SetPoint("BOTTOMRIGHT", -4, 4)

	f.empty = UI.Text(f, "GameFontDisable",
		L("Todavía no hay encuentros registrados con estos filtros.\nSe guardan solos al terminar cada jefe (activá el medidor de daño del juego)."), "CENTER")
	f.empty:SetPoint("CENTER", 0, 40)
	f.dirty = true
end

local function Refresh(f)
	state.scope = RL.ValidScope(state.scope, ScopeItems())
	local encs, nights = Filtered()
	metrics = RL.Metrics(RL.Encounters(InScope))
	local m = MetricInfo(state.metric)
	state.metric = m.key
	f.dCore:Refresh(); f.dScope:Refresh(); f.dBoss:Refresh(); f.dNights:Refresh(); f.cKills:Refresh()

	-- pestañas de estadísticas (se acomodan en una o dos filas)
	local x, y, maxW = 4, -58, (f:GetWidth() or 900) - 4
	for i, mi in ipairs(metrics) do
		local b = f.mTabs[i]
		if not b then
			b = UI.Button(f, "", 80, 20, function(self) state.metric = self.key; f.dirty = true; UI.RefreshCurrent() end)
			f.mTabs[i] = b
		end
		b.key = mi.key
		b:SetText(mi.label)
		local w = math.max(54, math.floor((b.text:GetStringWidth() or 60) + 20))
		b:SetWidth(w)
		if x + w > maxW and x > 4 then x, y = 4, y - 24 end
		b:ClearAllPoints(); b:SetPoint("TOPLEFT", x, y)
		x = x + w + 4
		local on = mi.key == state.metric
		b.text:SetTextColor(on and 1 or 0.7, on and 0.82 or 0.7, on and 0.3 or 0.7)
		b:Show()
	end
	for i = #metrics + 1, #f.mTabs do f.mTabs[i]:Hide() end
	f.p1:ClearAllPoints(); f.p1:SetPoint("TOPLEFT", 0, y - 30)
	f.empty:SetShown(#encs == 0)

	-- ranking
	local agg = Aggregate(encs)
	f.rankTitle:SetText((L("%s (promedio por intento)")):format(m.label))
	local data = {}
	for _, a in ipairs(agg) do
		local r, g, b = H.ClassColor(a.c)
		data[#data + 1] = { name = a.name, label = H.Short(a.name), value = a.avg, r = r, g = g, b = b,
			text = FmtValue(a.avg) .. " |cff888888(" .. a.n .. ")|r", selected = state.sel[a.name] }
	end
	f.rank:SetData(data)

	-- evolución: jugadores elegidos o, si no hay, los 3 primeros
	local chosen = {}
	for name in pairs(state.sel) do chosen[#chosen + 1] = name end
	if #chosen == 0 then for i = 1, math.min(3, #agg) do chosen[i] = agg[i].name end end
	table.sort(chosen)
	local xLabels, series = {}, {}
	for i, n in ipairs(nights) do xLabels[i] = date("%d/%m", n.at - 6 * 3600) end
	for si, name in ipairs(chosen) do
		local col = SERIES_COLORS[si] or SERIES_COLORS[1]
		local s = { name = H.Short(name), r = col[1], g = col[2], b = col[3], points = {} }
		for i, n in ipairs(nights) do
			local sum, cnt = 0, 0
			for _, r in ipairs(n.encs) do
				local row = r.meter and r.p[name]
				local v = row and ValueOf(r, row)
				if v then sum, cnt = sum + v, cnt + 1 end
			end
			if cnt > 0 then s.points[i] = sum / cnt end
		end
		series[#series + 1] = s
	end
	f.lineTitle:SetText((L("Evolución por noche · %s")):format(m.label))
	f.line:SetSeries(series, xLabels, FmtValue)

	-- asistencia: noches presentes / noches totales (miembros del core si hay uno elegido)
	local present, total = {}, #nights
	for _, n in ipairs(nights) do
		local seen = {}
		for _, r in ipairs(n.encs) do
			for name, row in pairs(r.p) do
				if not seen[name] then
					seen[name] = true
					local p = present[name]
					if not p then p = { n = 0, c = row.c }; present[name] = p end
					p.n = p.n + 1
				end
			end
		end
	end
	local roster = state.core and H.G().rosters[state.core]
	if roster and type(roster.members) == "table" then
		for name, mem in pairs(roster.members) do
			if not present[name] then
				present[name] = { n = 0, c = type(mem) == "table" and mem.class or (H.roster[name] and H.roster[name].class) }
			end
		end
	end
	local att = {}
	for name, p in pairs(present) do
		local pct = total > 0 and p.n / total * 100 or 0
		local r, g, b = H.ClassColor(p.c)
		att[#att + 1] = { label = H.Short(name), value = pct, r = r, g = g, b = b, text = ("%d%% (%d/%d)"):format(math.floor(pct + 0.5), p.n, total) }
	end
	table.sort(att, function(a, b) if a.value ~= b.value then return a.value > b.value end return a.label < b.label end)
	f.attTitle:SetText((L("Asistencia · %d noches")):format(total))
	f.att:SetData(att)

	-- encuentros, más recientes primero
	local rev = {}
	for i = #encs, 1, -1 do rev[#rev + 1] = encs[i] end
	f.encTitle:SetText((L("Encuentros (%d) · clic para detalle")):format(#encs))
	f.encs:SetItems(rev)

end

UI.RegisterPage("analysis", "Análisis", "Interface\\Icons\\INV_Misc_Spyglass_03", Build, Refresh, 50)

-- Abre Análisis con un jugador marcado en la evolución (menú de clic derecho de Miembros).
function H.ShowInAnalysis(name)
	wipe(state.sel)
	state.sel[name] = true
	if pageFrame then pageFrame.dirty = true end
	UI.ShowPage("analysis")
end
H.LT(NIGHT_ITEMS)

H.ShowEncounterDetail = ShowDetail
