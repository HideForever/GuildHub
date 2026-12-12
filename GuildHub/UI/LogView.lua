-- GuildHub :: ventana "Registro detallado" (datos de GuildHub Logs para un intento)
-- Jugadores (tabla completa), habilidades con golpes/críticos/fallos, casteos y su
-- línea de tiempo, muertes con la secuencia de golpes, utilidad y beneficios.
local _, H = ...
local L = H.L
local UI = H.UI
local Logs = H.Logs

local LV = {}
H.LogView = LV

local win
local state = { tab = "players", player = nil, metric = "dmg", sort = "dmg", death = nil }

local function Pct(a, b) return (b and b > 0) and (a or 0) / b * 100 or 0 end
local function FmtPct(v) return ("%.1f%%"):format(v or 0) end
local function FmtTime(s)
	local neg = s < 0
	s = math.abs(s)
	return (neg and "-" or "") .. ("%d:%02d"):format(math.floor(s / 60), math.floor(s % 60))
end

local function SpellText(pull, id)
	local icon = id and id > 0 and C_Spell and C_Spell.GetSpellTexture and H.Plain(C_Spell.GetSpellTexture(id))
	return (icon and ("|T%s:14|t "):format(icon) or "") .. Logs.SpellName(pull, id)
end

-------------------------------------------------------------------------------
-- Tabla genérica: columnas con encabezado (ordenables) sobre una lista virtual.
-------------------------------------------------------------------------------
local function MakeTable(parent, cols, opts)
	opts = opts or {}
	local t = CreateFrame("Frame", nil, parent)
	local x = 6
	for _, c in ipairs(cols) do
		c.x = x
		x = x + c.w + 6
		local h = CreateFrame("Button", nil, t)
		h:SetPoint("TOPLEFT", c.x, 0); h:SetSize(c.w, 18)
		h.text = UI.Text(h, "GameFontNormalSmall", c.label, c.left and "LEFT" or "RIGHT")
		h.text:SetAllPoints()
		if opts.onSort and c.sort then
			h:SetScript("OnClick", function() opts.onSort(c.key) end)
			h:SetScript("OnEnter", function(self) self.text:SetTextColor(1, 1, 1) end)
			h:SetScript("OnLeave", function(self) self.text:SetTextColor(1, 0.82, 0) end)
		end
	end
	t.list = UI.List(t, opts.rowH or 18, function(row)
		row.cells = {}
		for i, c in ipairs(cols) do
			local fs = UI.Text(row, "GameFontHighlightSmall", nil, c.left and "LEFT" or "RIGHT")
			fs:SetPoint("LEFT", c.x, 0); fs:SetWidth(c.w); fs:SetWordWrap(false)
			row.cells[i] = fs
		end
		row.mark = row:CreateTexture(nil, "BACKGROUND")
		row.mark:SetAllPoints(); row.mark:SetColorTexture(UI.ACCENT[1], UI.ACCENT[2], UI.ACCENT[3], 0.12)
		if opts.onClick then row:SetScript("OnClick", function(self) if self.item then opts.onClick(self.item) end end) end
		if opts.tip then
			row:SetScript("OnEnter", function(self) if self.item then opts.tip(self, self.item) end end)
			row:SetScript("OnLeave", function() GameTooltip:Hide() end)
		end
	end, function(row, it)
		for i, c in ipairs(cols) do row.cells[i]:SetText(c.get(it) or "") end
		row.mark:SetShown(opts.selected and opts.selected(it) or false)
	end)
	t.list:SetPoint("TOPLEFT", 0, -20); t.list:SetPoint("BOTTOMRIGHT")
	return t
end

-------------------------------------------------------------------------------
-- Datos derivados
-------------------------------------------------------------------------------
local function Players(pull)
	local out = {}
	local dur = math.max(1, pull.dur or 1)
	for name, q in pairs(pull.p) do
		out[#out + 1] = {
			name = name, c = q.c, q = q, dmg = q.dmg or 0, dps = (q.dmg or 0) / dur, heal = q.heal or 0, hps = (q.heal or 0) / dur,
			ohp = Pct(q.oh, (q.heal or 0) + (q.oh or 0)), ab = q.ab or 0, crit = Pct(q.crits, q.hits), miss = q.miss or 0,
			casts = q.casts or 0, cpm = (q.casts or 0) / dur * 60, act = Pct(q.act, dur), tk = q.tk or 0, dt = q.dt or 0,
		}
	end
	table.sort(out, function(a, b)
		local x, y = a[state.sort] or 0, b[state.sort] or 0
		if x ~= y then return x > y end
		return a.name < b.name
	end)
	return out
end

local function Num(v) return (v and v > 0) and H.Abbrev(v) or "|cff555555—|r" end

-------------------------------------------------------------------------------
-- Consumibles de un intento: lo que vio GuildHub al empezar el jefe (rec.cons) más lo
-- que dice el registro (q.cn: usado en el intento, entre intentos y activo desde antes).
-------------------------------------------------------------------------------
local D = H.Data
local CONS_COLS = { -- columna de cada categoría
	flask = "flask", elixir = "elixir", food = "food", weapon = "weapon",
	hp = "pots", mana = "pots", prot = "pots", offense = "pots", other = "pots", explosive = "explosive",
}
local CAT_ORDER = {}
for i, c in ipairs(D.CONS_CATS) do CAT_ORDER[c.key] = i end
local CAT_LABEL = {}
for _, c in ipairs(D.CONS_CATS) do CAT_LABEL[c.key] = c.label end

-- Encuentro guardado por GuildHub que corresponde a un intento del registro.
local function RecordFor(pull)
	if not pull then return nil end
	local best, bestD
	for _, r in pairs(H.G().raids or {}) do
		if type(r) == "table" and r.enc == pull.enc and not r.fromLog then
			local d = math.abs((r.at or 0) - (pull.at or 0))
			if d <= 150 and (not bestD or d < bestD) then best, bestD = r, d end
		end
	end
	return best
end

local function ConsRows(pull, rec)
	local by, list = {}, {}
	-- el registro y GuildHub pueden escribir distinto el mismo nombre
	-- ("Indra-Thunderhoof-PvP-US" / "Indra Thunderhoof"): se unen por la forma corta
	local function Key(name)
		local n = (Logs.FixName and Logs.FixName(name)) or name
		return (H.Short(n):lower():gsub("[%s%-]", ""))
	end
	local function Get(name, c)
		local k = Key(name)
		local p = by[k]
		if not p then
			p = { name = name, c = c, items = {}, map = {} }
			by[k] = p; list[#list + 1] = p
		else
			-- preferir el nombre como lo conoce el gremio
			if not name:find("-", 1, true) and p.name:find("-", 1, true) then p.name = name end
			if c and not p.c then p.c = c end
		end
		return p
	end
	local function Add(p, id, field, v)
		local e = p.map[id]
		if not e then
			local name = Logs.SpellName(pull, id)
			e = { id = id, name = name, cat = D.ConsCat(id, name) or "other" }
			p.map[id] = e; p.items[#p.items + 1] = e
		end
		if v then e[field] = (e[field] or 0) + v else e[field] = true end
	end
	if pull then
		for name, q in pairs(pull.p) do
			local p = Get(name, q.c)
			for _, e in ipairs(q.cn or {}) do
				if e.n then Add(p, e.i, "n", e.n) end
				if e.b then Add(p, e.i, "b", e.b) end
				if e.pre then Add(p, e.i, "pre") end
			end
		end
	end
	if rec then
		for name, row in pairs(rec.p or {}) do Get(name, row.c) end
		for name, ids in pairs(rec.cons or {}) do
			local p = Get(name)
			for _, id in ipairs(ids) do Add(p, id, "snap") end
		end
	end
	for _, p in ipairs(list) do
		table.sort(p.items, function(a, b)
			if a.cat ~= b.cat then return (CAT_ORDER[a.cat] or 99) < (CAT_ORDER[b.cat] or 99) end
			return a.name < b.name
		end)
		p.cols, p.total = {}, 0
		for _, e in ipairs(p.items) do
			local col = CONS_COLS[e.cat] or "pots"
			local uses = (e.n or 0) + (e.b or 0)
			local icon = C_Spell and C_Spell.GetSpellTexture and H.Plain(C_Spell.GetSpellTexture(e.id)) or 134400
			p.cols[col] = (p.cols[col] or "") .. ("|T%s:16|t"):format(icon) .. (uses > 1 and ("|cffffffff×%d|r "):format(uses) or " ")
			p.total = p.total + 1
		end
	end
	table.sort(list, function(a, b) return a.name < b.name end)
	return list
end

local function ConsTip(row, p)
	GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
	GameTooltip:SetText(H.ColorName(p.name, p.c))
	if #p.items == 0 then
		GameTooltip:AddLine(L("Sin consumibles registrados."), 0.6, 0.6, 0.6)
	end
	local lastCat
	for _, e in ipairs(p.items) do
		if e.cat ~= lastCat then GameTooltip:AddLine(CAT_LABEL[e.cat] or e.cat, 1, 0.82, 0); lastCat = e.cat end
		local parts = {}
		if e.snap or e.pre then parts[#parts + 1] = L("activo al empezar") end
		if e.n then parts[#parts + 1] = (L("%d en el jefe")):format(e.n) end
		if e.b then parts[#parts + 1] = (L("%d antes del jefe")):format(e.b) end
		GameTooltip:AddDoubleLine("  " .. e.name, table.concat(parts, " · "), 1, 1, 1, 0.7, 0.7, 0.7)
	end
	GameTooltip:Show()
end

local function ConsTable(parent)
	local t = MakeTable(parent, {
		{ key = "name", label = L("Jugador"), w = 120, left = true, get = function(p) return H.ColorName(p.name, p.c) end },
		{ key = "flask", label = L("Frasco"), w = 60, left = true, get = function(p) return p.cols.flask or "" end },
		{ key = "elixir", label = L("Elixires"), w = 150, left = true, get = function(p) return p.cols.elixir or "" end },
		{ key = "food", label = L("Comida"), w = 60, left = true, get = function(p) return p.cols.food or "" end },
		{ key = "weapon", label = L("Arma"), w = 60, left = true, get = function(p) return p.cols.weapon or "" end },
		{ key = "pots", label = L("Pociones y runas"), w = 230, left = true, get = function(p) return p.cols.pots or "" end },
		{ key = "explosive", label = L("Explosivos"), w = 110, left = true, get = function(p) return p.cols.explosive or "" end },
		{ key = "total", label = L("Total"), w = 40, get = function(p) return p.total > 0 and tostring(p.total) or "|cffff60600|r" end },
	}, { rowH = 20, tip = ConsTip })
	return t
end

-------------------------------------------------------------------------------
-- Construcción
-------------------------------------------------------------------------------
local TABS = {
	{ key = "players",  label = "Jugadores" },
	{ key = "timeline", label = "Línea de tiempo" },
	{ key = "spells",   label = "Habilidades" },
	{ key = "casts",    label = "Casteos" },
	{ key = "rot",      label = "Rotación" },
	{ key = "deaths",   label = "Muertes" },
	{ key = "utility",  label = "Utilidad" },
	{ key = "auras",    label = "Beneficios" },
	{ key = "cons",     label = "Consumibles" },
	{ key = "cmp",      label = "Comparar" },
}
H.LT(TABS)

local CMP_MODES = {
	{ value = "pull", text = "Contra otro intento" },
	{ value = "best", text = "Contra el mejor del gremio" },
}
H.LT(CMP_MODES)

local METRICS = {
	{ value = "dmg",  text = "Daño hecho" },
	{ value = "heal", text = "Sanación" },
	{ value = "ab",   text = "Absorciones (escudos)" },
	{ value = "hs",   text = "Sanación y escudos" },
	{ value = "tk",   text = "Daño recibido" },
}
H.LT(METRICS)

local function Build()
	local w = UI.Window("GuildHubLogView", "", 980, 680)
	w:SetFrameStrata("DIALOG")
	w.icon:SetTexture("Interface\\Icons\\INV_Misc_Note_02")
	w.info = UI.Text(w, "GameFontHighlightSmall")
	w.info:SetPoint("TOPLEFT", 12, -36); w.info:SetWidth(560); w.info:SetWordWrap(false)

	w.tabs = {}
	for i, tb in ipairs(TABS) do
		local b = UI.Button(w, tb.label, 92, 22, function() state.tab = tb.key; LV.Refresh() end)
		b:SetPoint("TOPLEFT", 10 + (i - 1) * 95, -56)
		b.key = tb.key
		w.tabs[i] = b
	end
	w.playerD = UI.Dropdown(w, 190, function()
		local items = {}
		for _, it in ipairs(Players(w.pull)) do items[#items + 1] = { value = it.name, text = H.ColorName(it.name, it.c) } end
		table.sort(items, function(a, b) return a.value < b.value end)
		return items
	end, function() return state.player end, function(v) state.player = v; LV.Refresh() end)
	w.playerD:SetPoint("TOPRIGHT", -10, -32)
	w.metricD = UI.Dropdown(w, 170, function() return METRICS end, function() return state.metric end, function(v) state.metric = v; LV.Refresh() end)
	w.metricD:SetPoint("RIGHT", w.playerD, "LEFT", -8, 0)

	local body = UI.Panel(w)
	body:SetPoint("TOPLEFT", 8, -86); body:SetPoint("BOTTOMRIGHT", -8, 28)
	w.body = body
	w.foot = UI.Text(w, "GameFontDisableSmall")
	w.foot:SetPoint("BOTTOMLEFT", 12, 10); w.foot:SetPoint("RIGHT", -12, 0)
	w.panes = {}
	local function Pane(key)
		local p = CreateFrame("Frame", nil, body)
		p:SetPoint("TOPLEFT", 4, -6); p:SetPoint("BOTTOMRIGHT", -4, 4)
		w.panes[key] = p
		return p
	end

	-- Línea de tiempo del jugador
	w.timeline = H.Timeline.Create(Pane("timeline"))

	-- Jugadores
	local pp = Pane("players")
	w.players = MakeTable(pp, {
		{ key = "name", label = L("Jugador"), w = 128, left = true, get = function(it) return H.ColorName(it.name, it.c) end },
		{ key = "dmg", label = L("Daño"), w = 60, sort = true, get = function(it) return Num(it.dmg) end },
		{ key = "dps", label = "DPS", w = 52, sort = true, get = function(it) return Num(it.dps) end },
		{ key = "heal", label = L("Sanación"), w = 62, sort = true, get = function(it) return Num(it.heal) end },
		{ key = "hps", label = "HPS", w = 48, sort = true, get = function(it) return Num(it.hps) end },
		{ key = "ohp", label = L("Sobresan."), w = 60, sort = true, get = function(it) return it.heal > 0 and FmtPct(it.ohp) or "" end },
		{ key = "ab", label = L("Escudos"), w = 54, sort = true, get = function(it) return Num(it.ab) end },
		{ key = "crit", label = L("Crít."), w = 46, sort = true, get = function(it) return it.q.hits and it.q.hits > 0 and FmtPct(it.crit) or "" end },
		{ key = "miss", label = L("Fallos"), w = 42, sort = true, get = function(it) return it.miss > 0 and tostring(it.miss) or "" end },
		{ key = "casts", label = L("Casteos"), w = 50, sort = true, get = function(it) return tostring(it.casts) end },
		{ key = "cpm", label = "CPM", w = 38, sort = true, get = function(it) return ("%.1f"):format(it.cpm) end },
		{ key = "act", label = L("Activo"), w = 46, sort = true, get = function(it) return FmtPct(it.act) end },
		{ key = "tk", label = L("Recibido"), w = 58, sort = true, get = function(it) return Num(it.tk) end },
		{ key = "dt", label = L("Muertes"), w = 46, sort = true, get = function(it) return it.dt > 0 and ("|cffff6060%d|r"):format(it.dt) or "" end },
	}, {
		onSort = function(k) state.sort = k; LV.Refresh() end,
		onClick = function(it) state.player = it.name; state.tab = "timeline"; LV.Refresh() end,
		tip = function(row, it)
			GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
			GameTooltip:SetText(H.ColorName(it.name, it.c))
			local q = it.q
			if q.mt then
				GameTooltip:AddLine(L("Fallos por tipo:"), 1, 0.82, 0)
				for k, v in pairs(q.mt) do GameTooltip:AddDoubleLine(k, v, 0.8, 0.8, 0.8, 1, 1, 1) end
			end
			GameTooltip:AddDoubleLine(L("Interrupciones"), q.ki or 0, 0.8, 0.8, 0.8, 1, 1, 1)
			GameTooltip:AddDoubleLine(L("Disipaciones"), q.di or 0, 0.8, 0.8, 0.8, 1, 1, 1)
			GameTooltip:AddDoubleLine(L("Control de masas roto"), q.cc or 0, 0.8, 0.8, 0.8, 1, 1, 1)
			GameTooltip:AddDoubleLine(L("Resurrecciones"), q.rz or 0, 0.8, 0.8, 0.8, 1, 1, 1)
			GameTooltip:AddLine(L("Clic: ver su línea de tiempo"), 0.5, 0.5, 0.5)
			GameTooltip:Show()
		end,
		selected = function(it) return it.name == state.player end,
	})
	w.players:SetAllPoints()

	-- Habilidades
	local sp = Pane("spells")
	w.spells = MakeTable(sp, {
		{ key = "n", label = L("Habilidad"), w = 250, left = true, get = function(e) return e.label end },
		{ key = "a", label = L("Total"), w = 70, get = function(e) return H.Abbrev(e.a) end },
		{ key = "p", label = "%", w = 50, get = function(e) return FmtPct(e.pct) end },
		{ key = "h", label = L("Golpes"), w = 50, get = function(e) return tostring(e.h or 0) end },
		{ key = "c", label = L("Crít."), w = 50, get = function(e) return (e.h or 0) > 0 and FmtPct(Pct(e.c, e.h)) or "" end },
		{ key = "avg", label = L("Promedio"), w = 60, get = function(e) return (e.h or 0) > 0 and H.Abbrev(e.a / e.h) or "" end },
		{ key = "mx", label = L("Máximo"), w = 60, get = function(e) return e.mx and H.Abbrev(e.mx) or "" end },
		{ key = "m", label = L("Fallos"), w = 44, get = function(e) return (e.m or 0) > 0 and tostring(e.m) or "" end },
		{ key = "x", label = "", w = 170, left = true, get = function(e) return e.extra or "" end },
	})
	w.spells:SetAllPoints()

	-- Casteos: conteo y línea de tiempo
	local cp = Pane("casts")
	w.castCount = MakeTable(cp, {
		{ key = "n", label = L("Habilidad"), w = 250, left = true, get = function(e) return e.label end },
		{ key = "c", label = L("Casteos"), w = 60, get = function(e) return tostring(e.n) end },
		{ key = "cpm", label = "CPM", w = 50, get = function(e) return ("%.1f"):format(e.cpm) end },
	})
	w.castCount:SetPoint("TOPLEFT"); w.castCount:SetPoint("BOTTOMLEFT"); w.castCount:SetWidth(400)
	w.castLine = MakeTable(cp, {
		{ key = "t", label = L("Tiempo"), w = 50, get = function(e) return FmtTime(e.t) end },
		{ key = "n", label = L("Habilidad"), w = 300, left = true, get = function(e) return e.label end },
		{ key = "g", label = L("Espera"), w = 60, get = function(e) return e.gap and ("%s%.1f s|r"):format(e.gap >= 3 and "|cffff8040" or "|cff888888", e.gap) or "" end },
	})
	w.castLine:SetPoint("TOPLEFT", w.castCount, "TOPRIGHT", 10, 0); w.castLine:SetPoint("BOTTOMRIGHT")

	-- Muertes
	local dp = Pane("deaths")
	w.deathList = MakeTable(dp, {
		{ key = "t", label = L("Tiempo"), w = 46, get = function(d) return FmtTime(d.t or 0) end },
		{ key = "n", label = L("Jugador"), w = 120, left = true, get = function(d) return H.ColorName(d.n, w.pull.p[d.n] and w.pull.p[d.n].c) end },
		{ key = "k", label = L("Golpe final"), w = 150, left = true, get = function(d) return d.k and SpellText(w.pull, d.k) or "" end },
	}, {
		onClick = function(d) state.death = d; LV.Refresh() end,
		selected = function(d) return d == state.death end,
	})
	w.deathList:SetPoint("TOPLEFT"); w.deathList:SetPoint("BOTTOMLEFT"); w.deathList:SetWidth(350)
	w.deathEv = MakeTable(dp, {
		{ key = "t", label = L("Antes"), w = 46, get = function(e) return ("%.1f s"):format(e.t or 0) end },
		{ key = "s", label = L("Habilidad"), w = 190, left = true, get = function(e) return SpellText(w.pull, e.i) end },
		{ key = "src", label = L("De"), w = 110, left = true, get = function(e) return e.s or "" end },
		{ key = "a", label = L("Cantidad"), w = 70, get = function(e)
			return (e.h and "|cff40ff40+" or "|cffff6060-") .. H.Abbrev(e.a or 0) .. "|r" .. (e.c and " |cffffd100*|r" or "")
		end },
		{ key = "hp", label = L("Vida"), w = 44, get = function(e) return e.hp and (e.hp .. "%") or "" end },
	})
	w.deathEv:SetPoint("TOPLEFT", w.deathList, "TOPRIGHT", 10, 0); w.deathEv:SetPoint("BOTTOMRIGHT")

	-- Utilidad
	local up = Pane("utility")
	w.util = MakeTable(up, {
		{ key = "n", label = L("Jugador"), w = 150, left = true, get = function(e) return e.head or H.ColorName(e.name, e.c) end },
		{ key = "s", label = L("Habilidad"), w = 300, left = true, get = function(e) return e.spell or "" end },
		{ key = "c", label = L("Veces"), w = 60, get = function(e) return e.n and tostring(e.n) or "" end },
	})
	w.util:SetAllPoints()

	-- Beneficios y perjuicios
	local ap = Pane("auras")
	w.buffs = MakeTable(ap, {
		{ key = "n", label = L("Beneficios sobre el jugador"), w = 280, left = true, get = function(e) return SpellText(w.pull, e.i) end },
		{ key = "u", label = L("Activo"), w = 60, get = function(e) return e.u .. "%" end },
	})
	w.buffs:SetPoint("TOPLEFT"); w.buffs:SetPoint("BOTTOMLEFT"); w.buffs:SetWidth(420)
	w.debuffs = MakeTable(ap, {
		{ key = "n", label = L("Perjuicios suyos sobre el objetivo principal"), w = 300, left = true, get = function(e) return SpellText(w.pull, e.i) end },
		{ key = "u", label = L("Activo"), w = 60, get = function(e) return e.u .. "%" end },
	})
	w.debuffs:SetPoint("TOPLEFT", w.buffs, "TOPRIGHT", 10, 0); w.debuffs:SetPoint("BOTTOMRIGHT")

	-- Consumibles
	w.cons = ConsTable(Pane("cons"))
	w.cons:SetAllPoints()

	-- Rotación: resumen, uso de cada habilidad y pausas
	local rp = Pane("rot")
	w.rotInfo = UI.Text(rp, "GameFontHighlightSmall")
	w.rotInfo:SetPoint("TOPLEFT", 6, -2); w.rotInfo:SetPoint("RIGHT", -6, 0); w.rotInfo:SetJustifyH("LEFT")
	w.rotTable = MakeTable(rp, {
		{ key = "n", label = L("Habilidad"), w = 220, left = true, get = function(e) return e.label end },
		{ key = "c", label = L("Casteos"), w = 48, get = function(e) return tostring(e.n) end },
		{ key = "cpm", label = "CPM", w = 40, get = function(e) return ("%.1f"):format(e.cpm) end },
		{ key = "f", label = L("Primer uso"), w = 62, get = function(e) return FmtTime(e.first or 0) end },
		{ key = "g", label = L("Espera media"), w = 76, get = function(e) return e.gap and ("%.1f s"):format(e.gap) or "" end },
		{ key = "cd", label = L("Reutiliz."), w = 56, get = function(e) return e.cd and FmtTime(e.cd) or "" end },
		{ key = "mx", label = L("Máx."), w = 38, get = function(e) return e.max and tostring(e.max) or "" end },
		{ key = "u", label = L("Uso"), w = 44, get = function(e)
			if not e.use then return "" end
			local col = e.use >= 90 and "|cff40ff40" or (e.use >= 60 and "|cffffd100" or "|cffff6060")
			return col .. ("%.0f%%"):format(e.use) .. "|r"
		end },
	})
	w.rotTable:SetPoint("TOPLEFT", 0, -40); w.rotTable:SetPoint("BOTTOMLEFT"); w.rotTable:SetWidth(700)
	w.rotGaps = MakeTable(rp, {
		{ key = "t", label = L("Pausa desde"), w = 80, get = function(e) return FmtTime(e.t) end },
		{ key = "d", label = L("Duró"), w = 60, get = function(e) return ("|cffff8040%.1f s|r"):format(e.d) end },
	})
	w.rotGaps:SetPoint("TOPLEFT", w.rotTable, "TOPRIGHT", 10, 0); w.rotGaps:SetPoint("BOTTOMRIGHT")

	-- Comparar
	local mp = Pane("cmp")
	w.cmpModeD = UI.Dropdown(mp, 210, function() return CMP_MODES end, function() return state.cmpMode end,
		function(v) state.cmpMode = v; LV.Refresh() end)
	w.cmpModeD:SetPoint("TOPLEFT", 0, 0)
	w.cmpPullD = UI.Dropdown(mp, 260, function()
		local items = {}
		for _, p in ipairs(LV.OtherPulls(w.pull)) do items[#items + 1] = { value = p, text = LV.PullLabel(p) } end
		return items
	end, function() return state.cmpOther end, function(v) state.cmpOther = v; LV.Refresh() end)
	w.cmpPullD:SetPoint("LEFT", w.cmpModeD, "RIGHT", 8, 0)
	w.cmpInfo = UI.Text(mp, "GameFontHighlightSmall")
	w.cmpInfo:SetPoint("TOPLEFT", 6, -30); w.cmpInfo:SetPoint("RIGHT", -6, 0); w.cmpInfo:SetJustifyH("LEFT")
	local function Dash(v, fmt) if v == nil then return "|cff555555—|r" end return fmt and fmt(v) or H.Abbrev(v) end
	w.cmpPulls = MakeTable(mp, {
		{ key = "n", label = L("Jugador"), w = 130, left = true, get = function(e) return H.ColorName(e.name, e.c) end },
		{ key = "d1", label = "DPS", w = 56, get = function(e) return Dash(e.a and e.a.dps) end },
		{ key = "d2", label = L("Otro"), w = 56, get = function(e) return Dash(e.b and e.b.dps) end },
		{ key = "d3", label = L("Dif."), w = 50, get = function(e) return e.a and e.b and LV.DiffText(e.a.dps, e.b.dps, "pct") or "" end },
		{ key = "h1", label = "HPS", w = 56, get = function(e) return Dash(e.a and e.a.hps) end },
		{ key = "h2", label = L("Otro"), w = 56, get = function(e) return Dash(e.b and e.b.hps) end },
		{ key = "h3", label = L("Dif."), w = 50, get = function(e) return e.a and e.b and (e.a.hps + e.b.hps > 0) and LV.DiffText(e.a.hps, e.b.hps, "pct") or "" end },
		{ key = "c1", label = "CPM", w = 40, get = function(e) return Dash(e.a and e.a.cpm, function(v) return ("%.1f"):format(v) end) end },
		{ key = "c2", label = L("Otro"), w = 40, get = function(e) return Dash(e.b and e.b.cpm, function(v) return ("%.1f"):format(v) end) end },
		{ key = "t1", label = L("Recibido"), w = 58, get = function(e) return Dash(e.a and e.a.tk) end },
		{ key = "t2", label = L("Otro"), w = 58, get = function(e) return Dash(e.b and e.b.tk) end },
		{ key = "m", label = L("Muertes"), w = 56, get = function(e)
			return ("%s / %s"):format(e.a and tostring(e.a.dt) or "—", e.b and tostring(e.b.dt) or "—")
		end },
	})
	w.cmpPulls:SetPoint("TOPLEFT", 0, -78); w.cmpPulls:SetPoint("BOTTOMRIGHT")
	w.cmpBest = MakeTable(mp, {
		{ key = "n", label = L("Concepto"), w = 300, left = true, get = function(e) return e.label end },
		{ key = "a", label = L("Este"), w = 110, get = function(e) return e.a or "" end },
		{ key = "b", label = L("Mejor"), w = 110, get = function(e) return e.b or "" end },
		{ key = "d", label = L("Dif."), w = 70, get = function(e) return e.d or "" end },
	})
	w.cmpBest:SetPoint("TOPLEFT", 0, -78); w.cmpBest:SetPoint("BOTTOMRIGHT")

	w.empty = UI.Text(body, "GameFontDisable", "", "CENTER")
	w.empty:SetPoint("CENTER"); w.empty:SetWidth(700)
	return w
end

-------------------------------------------------------------------------------
-- Refresco
-------------------------------------------------------------------------------
local function SpellRows(pull, q, metric)
	local list = q.sp and q.sp[metric] or {}
	if metric == "hs" then
		-- sanación y escudos juntos, ordenados por lo que aportó cada uno
		list = {}
		for _, e in ipairs(q.sp and q.sp.heal or {}) do list[#list + 1] = e end
		for _, e in ipairs(q.sp and q.sp.ab or {}) do list[#list + 1] = setmetatable({ shield = true }, { __index = e }) end
		table.sort(list, function(a, b) return (a.a or 0) > (b.a or 0) end)
	end
	local total = 0
	for _, e in ipairs(list) do total = total + (e.a or 0) end
	local out = {}
	for _, e in ipairs(list) do
		local extra
		if e.shield then extra = L("Escudo")
		elseif (metric == "heal" or metric == "hs") and ((e.a or 0) + (e.o or 0)) > 0 then extra = (L("sobresanación %s")):format(FmtPct(Pct(e.o, (e.a or 0) + (e.o or 0))))
		elseif metric == "tk" then extra = e.s
		else extra = e.pet and ((L("mascota: %s")):format(e.pet)) or (e.per and L("periódico") or nil) end
		local label = SpellText(pull, e.i)
		out[#out + 1] = { label = label, a = e.a or 0, pct = Pct(e.a, total), h = e.h, c = e.c, mx = e.mx, m = e.m, extra = extra and ("|cff999999" .. extra .. "|r") or nil }
	end
	return out
end

local function CastRows(pull, q, name)
	local dur = math.max(1, pull.dur or 1)
	local counts = {}
	for _, e in ipairs(q.cs or {}) do counts[#counts + 1] = { label = SpellText(pull, e.i), n = e.n, cpm = e.n / dur * 60 } end
	local line, last = {}, nil
	for _, e in ipairs(Logs.Events(pull, name) or {}) do
		if e.k == "C" then
			line[#line + 1] = { t = e.t, label = SpellText(pull, e.id), gap = last and (e.t - last) or nil }
			last = e.t
		end
	end
	return counts, line
end

local function UtilityRows(pull)
	local out = {}
	local sections = {
		{ key = "kl", label = L("Interrupciones") },
		{ key = "dl", label = L("Disipaciones") },
		{ key = "ccl", label = L("Control roto") },
	}
	local names = {}
	for name in pairs(pull.p) do names[#names + 1] = name end
	table.sort(names)
	for _, s in ipairs(sections) do
		out[#out + 1] = { head = "|cffffd100" .. s.label .. "|r" }
		local any = false
		for _, name in ipairs(names) do
			local q = pull.p[name]
			for _, e in ipairs(q[s.key] or {}) do
				any = true
				out[#out + 1] = { name = name, c = q.c, spell = SpellText(pull, e.i), n = e.n }
			end
		end
		if not any then out[#out + 1] = { head = "  |cff666666—|r" } end
	end
	out[#out + 1] = { head = "|cffffd100" .. L("Resurrecciones") .. "|r" }
	local any = false
	for _, name in ipairs(names) do
		local q = pull.p[name]
		if (q.rz or 0) > 0 then any = true; out[#out + 1] = { name = name, c = q.c, n = q.rz } end
	end
	if not any then out[#out + 1] = { head = "  |cff666666—|r" } end
	return out
end

-------------------------------------------------------------------------------
-- Rotación: tiempo ocupado (lanzando o en tiempo global), pausas y uso de reutilizaciones
-------------------------------------------------------------------------------
local GCD, MIN_GAP = 1.5, 2.5
local cdCache = {}
local function SpellCD(id)
	if cdCache[id] ~= nil then return cdCache[id] or nil end
	local cd
	if GetSpellBaseCooldown then
		local ok, ms = pcall(GetSpellBaseCooldown, id)
		ms = ok and H.Plain(ms)
		if type(ms) == "number" and ms >= 8000 then cd = ms / 1000 end
	end
	if not cd and D.CooldownFromSpell then
		local c = D.CooldownFromSpell(id)
		if c and c.cd then cd = c.cd end
	end
	cdCache[id] = cd or false
	return cd
end

local function Rotation(pull, name)
	local dur = math.max(1, pull.dur or 1)
	local busy, byId, order = {}, {}, {}
	local castStart, deadAt
	for _, e in ipairs(Logs.Events(pull, name) or {}) do
		if e.k == "S" then castStart = e.t
		elseif e.k == "F" then castStart = nil
		elseif e.k == "C" then
			local s = (castStart and e.t - castStart <= 10) and castStart or e.t
			busy[#busy + 1] = { s, math.max(e.t, s + GCD) }
			castStart = nil
			local c = byId[e.id]
			if not c then c = { id = e.id, t = {} }; byId[e.id] = c; order[#order + 1] = c end
			c.t[#c.t + 1] = e.t
		elseif e.k == "K" and not deadAt then deadAt = e.t end
	end
	local alive = math.max(1, math.min(dur, deadAt or dur))
	-- unión de los tramos ocupados y pausas entre ellos
	table.sort(busy, function(a, b) return a[1] < b[1] end)
	local tot, gaps, curS, curE = 0, {}, nil, nil
	for _, b in ipairs(busy) do
		local s, e = b[1], math.min(b[2], alive)
		if s >= alive then break end
		if not curE or s > curE then
			if curE then tot = tot + (curE - curS) end
			local gap = s - (curE or 0)
			if gap >= MIN_GAP then gaps[#gaps + 1] = { t = curE or 0, d = gap } end
			curS, curE = s, e
		elseif e > curE then curE = e end
	end
	if curE then
		tot = tot + (curE - curS)
		if alive - curE >= MIN_GAP then gaps[#gaps + 1] = { t = curE, d = alive - curE } end
	end
	local rows, casts = {}, 0
	for _, c in ipairs(order) do
		local n = #c.t
		casts = casts + n
		local cd = SpellCD(c.id)
		local max = cd and (1 + math.floor(alive / cd)) or nil
		rows[#rows + 1] = {
			label = SpellText(pull, c.id), n = n, cpm = n / alive * 60, first = c.t[1],
			gap = n > 1 and (c.t[n] - c.t[1]) / (n - 1) or nil, cd = cd, max = max, use = max and math.min(100, n / max * 100) or nil,
		}
	end
	table.sort(rows, function(a, b) if a.n ~= b.n then return a.n > b.n end return a.label < b.label end)
	table.sort(gaps, function(a, b) return a.d > b.d end)
	local idle = 0
	for _, g in ipairs(gaps) do idle = idle + g.d end
	return { rows = rows, busy = tot, alive = alive, dead = deadAt, gaps = gaps, idle = idle, casts = casts }
end

-------------------------------------------------------------------------------
-- Comparar: contra otro intento del mismo jefe o contra el mejor del gremio
-------------------------------------------------------------------------------
function LV.DiffText(x, y, mode, lowerBetter)
	x, y = x or 0, y or 0
	if math.abs(x - y) < 0.05 then return "|cff888888=|r" end
	local good = (x > y) ~= (lowerBetter and true or false)
	local col = good and "|cff40ff40" or "|cffff6060"
	if mode == "pct" then
		if y == 0 then return col .. "+|r" end
		return col .. ("%+.0f%%"):format((x - y) / y * 100) .. "|r"
	elseif mode == "sec" then return col .. ("%+.0f s"):format(x - y) .. "|r"
	elseif mode == "pp" then return col .. ("%+.1f"):format(x - y) .. "|r"
	end
	return col .. ("%+d"):format(x - y) .. "|r"
end

function LV.PullLabel(p)
	return ("%s  %s  %s"):format(H.Date(p.at or 0, "%d/%m %H:%M"), p.ok and L("|cff40ff40Victoria|r") or L("|cffff4040Derrota|r"), FmtTime(p.dur or 0))
end

function LV.OtherPulls(pull)
	local out = {}
	if not pull then return out end
	for _, p in ipairs(Logs.ForEnc(pull.enc)) do if p ~= pull then out[#out + 1] = p end end
	table.sort(out, function(a, b) return (a.at or 0) > (b.at or 0) end)
	return out
end

-- Por defecto: la victoria más rápida; si no hay victorias, el intento más reciente.
local function DefaultOther(pull)
	local list, best = LV.OtherPulls(pull), nil
	for _, p in ipairs(list) do if p.ok and (not best or (p.dur or 0) < (best.dur or 0)) then best = p end end
	return best or list[1]
end

local function Totals(p)
	local dur = math.max(1, p.dur or 1)
	local out = {}
	for name, q in pairs(p.p) do
		out[name] = { c = q.c, dps = (q.dmg or 0) / dur, hps = ((q.heal or 0) + (q.ab or 0)) / dur, cpm = (q.casts or 0) / dur * 60, tk = q.tk or 0, dt = q.dt or 0, dmg = q.dmg or 0 }
	end
	return out
end

local function ComparePulls(a, b)
	local ta, tb = Totals(a), Totals(b)
	local rows, seen = {}, {}
	for name, x in pairs(ta) do rows[#rows + 1] = { name = name, c = x.c, a = x, b = tb[name] }; seen[name] = true end
	for name, y in pairs(tb) do if not seen[name] then rows[#rows + 1] = { name = name, c = y.c, b = y } end end
	table.sort(rows, function(x, y)
		local vx, vy = x.a and math.max(x.a.dps, x.a.hps) or -1, y.a and math.max(y.a.dps, y.a.hps) or -1
		if vx ~= vy then return vx > vy end
		return x.name < y.name
	end)
	local function Sum(t, k) local s = 0 for _, x in pairs(t) do s = s + x[k] end return s end
	local da, db = math.max(1, a.dur or 1), math.max(1, b.dur or 1)
	local lines = {
		(L("Este intento: %s   ·   comparado con: %s")):format(LV.PullLabel(a), LV.PullLabel(b)),
		(L("Duración %s   ·   DPS de la banda %s / %s (%s)   ·   muertes %d / %d")):format(
			LV.DiffText(da, db, "sec", true), H.Abbrev(Sum(ta, "dmg") / da), H.Abbrev(Sum(tb, "dmg") / db),
			LV.DiffText(Sum(ta, "dmg") / da, Sum(tb, "dmg") / db, "pct"), Sum(ta, "dt"), Sum(tb, "dt")),
	}
	-- ritmo: cuándo bajó el jefe de cada tramo de vida
	local pace = {}
	for i = 2, 8, 2 do
		local x, y = a.bh and a.bh[i], b.bh and b.bh[i]
		if x and y then pace[#pace + 1] = ("%d%%: %s / %s (%s)"):format(100 - i * 10, FmtTime(x), FmtTime(y), LV.DiffText(x, y, "sec", true)) end
	end
	lines[3] = #pace > 0 and (L("Vida del jefe") .. "   " .. table.concat(pace, "   ·   "))
		or ("|cff888888" .. L("Ritmo del jefe: hace falta volver a procesar los registros con la versión nueva de la página.") .. "|r")
	return rows, table.concat(lines, "\n")
end

local function RoleGroup(name, q)
	if H.RoleOf(name, q.c) == "TANK" then return "TANK" end
	if ((q.heal or 0) + (q.ab or 0)) > (q.dmg or 0) then return "HEALER" end
	return "DPS"
end
local GROUP_LABEL = { TANK = "tanque", HEALER = "sanador", DPS = "daño" }
H.LT(GROUP_LABEL)

-- El mejor del gremio contra este jefe con la misma clase y el mismo rol (sólo victorias).
local function BestOf(pull, name)
	local q = pull.p[name]
	if not q or not q.c then return nil end
	local grp = RoleGroup(name, q)
	local heal = grp == "HEALER"
	local best, bestN, bestV
	for _, p in ipairs(Logs.ForEnc(pull.enc)) do
		if p.ok then
			local dur = math.max(1, p.dur or 1)
			for n, r in pairs(p.p) do
				if not (p == pull and n == name) and r.c == q.c and RoleGroup(n, r) == grp then
					local v = (heal and ((r.heal or 0) + (r.ab or 0)) or (r.dmg or 0)) / dur
					if not bestV or v > bestV then best, bestN, bestV = p, n, v end
				end
			end
		end
	end
	return best, bestN, heal, grp
end

local function CompareBest(pull, name)
	local best, bn, heal, grp = BestOf(pull, name)
	if not best then
		return {}, L("No hay otra victoria contra este jefe con alguien de la misma clase y el mismo rol.")
	end
	Logs.Detail(best); Logs.Detail(pull)
	local qa, qb = pull.p[name], best.p[bn]
	local da, db = math.max(1, pull.dur or 1), math.max(1, best.dur or 1)
	local function Main(q) return heal and ((q.heal or 0) + (q.ab or 0)) or (q.dmg or 0) end
	local rows = {}
	local function Row(label, a, b, mode, lowerBetter, fmt)
		rows[#rows + 1] = { label = label, a = a and (fmt and fmt(a) or H.Abbrev(a)) or "—", b = b and (fmt and fmt(b) or H.Abbrev(b)) or "—",
			d = (a and b) and LV.DiffText(a, b, mode, lowerBetter) or "" }
	end
	local pct = function(v) return ("%.1f%%"):format(v) end
	local one = function(v) return ("%.1f"):format(v) end
	Row(heal and "HPS" or "DPS", Main(qa) / da, Main(qb) / db, "pct")
	Row(heal and L("Sanación y escudos") or L("Daño total"), Main(qa), Main(qb), "pct")
	Row(L("Duración del intento"), da, db, "sec", true, FmtTime)
	Row(L("Activo"), Pct(qa.act, da), Pct(qb.act, db), "pp", false, pct)
	Row("CPM", (qa.casts or 0) / da * 60, (qb.casts or 0) / db * 60, "pp", false, one)
	if not heal then Row(L("Crítico"), Pct(qa.crits, qa.hits), Pct(qb.crits, qb.hits), "pp", false, pct) end
	Row(L("Fallos"), qa.miss or 0, qb.miss or 0, nil, true, tostring)
	Row(L("Muertes"), qa.dt or 0, qb.dt or 0, nil, true, tostring)
	-- habilidades: por segundo y parte del total
	rows[#rows + 1] = { label = "|cffffd100" .. L("Habilidades (por segundo · % del total)") .. "|r" }
	local function Spells(q, dur)
		local out, total = {}, 0
		local lists = heal and { q.sp and q.sp.heal, q.sp and q.sp.ab } or { q.sp and q.sp.dmg }
		for _, list in ipairs(lists) do
			for _, e in ipairs(list or {}) do
				local k = e.i
				out[k] = (out[k] or 0) + (e.a or 0); total = total + (e.a or 0)
			end
		end
		return out, total, dur
	end
	local sa, ta = Spells(qa, da)
	local sb, tb = Spells(qb, db)
	local ids = {}
	for id in pairs(sa) do ids[#ids + 1] = id end
	for id in pairs(sb) do if not sa[id] then ids[#ids + 1] = id end end
	table.sort(ids, function(x, y) return (sb[x] or 0) + (sa[x] or 0) * 0.001 > (sb[y] or 0) + (sa[y] or 0) * 0.001 end)
	local function Cell(v, total, dur) return v and ("%s · %.0f%%"):format(H.Abbrev(v / dur), Pct(v, total)) or "—" end
	for _, id in ipairs(ids) do
		rows[#rows + 1] = { label = "  " .. SpellText(sb[id] and best or pull, id), a = Cell(sa[id], ta, da), b = Cell(sb[id], tb, db),
			d = (sa[id] and sb[id]) and LV.DiffText(sa[id] / da, sb[id] / db, "pct") or "" }
	end
	local info = (L("Comparado con %s el %s (%s). Misma clase y mismo rol (%s) contra este jefe, sólo victorias.")):format(
		H.ColorName(bn, qb.c), H.Date(best.at or 0, "%d/%m/%Y"), best == pull and L("este mismo intento") or FmtTime(best.dur or 0), GROUP_LABEL[grp] or grp)
	return rows, info
end

function LV.Refresh()
	local w = win
	if not w or not w:IsShown() or not w.pull then return end
	local pull = w.pull
	-- el detalle puede haberse liberado si mientras tanto se abrieron otros intentos
	if not Logs.Detail(pull) then
		for _, p in pairs(w.panes) do p:SetShown(false) end
		w.empty:SetShown(true)
		w.empty:SetText(L("No se pudo abrir el detalle de este intento.") .. "\n|cff999999" .. tostring(Logs.why or "?") .. "|r")
		return
	end
	for _, b in ipairs(w.tabs) do
		local on = b.key == state.tab
		b.text:SetTextColor(on and 1 or 0.7, on and 0.82 or 0.7, on and 0.3 or 0.7)
	end
	for key, p in pairs(w.panes) do p:SetShown(key == state.tab) end
	local perPlayer = state.tab == "timeline" or state.tab == "spells" or state.tab == "casts" or state.tab == "auras"
		or state.tab == "rot" or (state.tab == "cmp" and state.cmpMode == "best")
	if perPlayer and not (state.player and pull.p[state.player]) then
		local first = Players(pull)[1]
		state.player = first and first.name or nil
	end
	w.playerD:SetShown(perPlayer); w.playerD:Refresh()
	w.metricD:SetShown(state.tab == "spells"); w.metricD:Refresh()
	w.empty:Hide()
	local q = state.player and pull.p[state.player]

	if state.tab == "players" then
		w.players.list:SetItems(Players(pull))
		w.foot:SetText(L("Clic en un encabezado para ordenar · clic en un jugador para ver su línea de tiempo · «Activo» es aproximado (ventanas de 1,5 s por acción)."))
	elseif state.tab == "timeline" then
		w.timeline:SetSource(pull, state.player)
		w.foot:SetText(L("Rueda: mover · Ctrl+rueda: zoom · pasá el mouse para ver qué pasó en cada momento · clic en un evento de la lista para centrarlo."))
	elseif state.tab == "spells" then
		local rows = q and SpellRows(pull, q, state.metric) or {}
		w.spells.list:SetItems(rows)
		w.empty:SetShown(#rows == 0); w.empty:SetText(L("Sin datos de esta estadística para este jugador."))
		w.foot:SetText(L("Golpes incluye los periódicos. «Fallos» suma todos los tipos (fallo, esquiva, parada, resistido, inmune...)."))
	elseif state.tab == "casts" then
		local counts, line = {}, {}
		if q then counts, line = CastRows(pull, q, state.player) end
		w.castCount.list:SetItems(counts)
		w.castLine.list:SetItems(line)
		w.empty:SetShown(#counts == 0); w.empty:SetText(L("Sin casteos registrados para este jugador."))
		w.foot:SetText(L("«Espera»: segundos desde el casteo anterior (en naranja, 3 s o más)."))
	elseif state.tab == "deaths" then
		local list = pull.deaths or {}
		if state.death and not tContains(list, state.death) then state.death = nil end
		state.death = state.death or list[1]
		w.deathList.list:SetItems(list)
		local ev = {}
		if state.death then for i = #(state.death.ev or {}), 1, -1 do ev[#ev + 1] = state.death.ev[i] end end
		w.deathEv.list:SetItems(ev)
		w.empty:SetShown(#list == 0); w.empty:SetText(L("Nadie murió en este intento."))
		w.foot:SetText(L("Últimos golpes y curaciones antes de cada muerte (hasta 15 s). * = crítico. La vida aparece si el registro avanzado estaba activado."))
	elseif state.tab == "utility" then
		w.util.list:SetItems(UtilityRows(pull))
		w.foot:SetText(L("Interrupciones: el hechizo que cortó. Disipaciones: el efecto que quitó. Control roto: el control de masas que rompió al pegarle al objetivo."))
	elseif state.tab == "auras" then
		w.buffs.list:SetItems(q and q.bu or {})
		w.debuffs.list:SetItems(q and q.de or {})
		w.foot:SetText(L("Porcentaje del combate con cada efecto activo. El objetivo principal es el enemigo que más daño recibió."))
	elseif state.tab == "cons" then
		w.cons.list:SetItems(ConsRows(pull, w.rec))
		w.foot:SetText(L("Activos al empezar el jefe, usados durante el jefe y usados antes (desde el jefe anterior). ×N = veces usado. Pasá el mouse para ver el detalle."))
	elseif state.tab == "rot" then
		local r = state.player and Rotation(pull, state.player)
		w.rotTable.list:SetItems(r and r.rows or {})
		w.rotGaps.list:SetItems(r and r.gaps or {})
		if r then
			local big = r.gaps[1]
			w.rotInfo:SetText((L("Ocupado (lanzando o en tiempo global): |cffffffff%.0f%%|r   ·   sin actuar: |cffffffff%s|r en %d pausas de %.1f s o más%s   ·   %d casteos (%.1f por minuto)%s")):format(
				Pct(r.busy, r.alive), FmtTime(r.idle), #r.gaps, MIN_GAP,
				big and (L(" (la mayor: %.1f s a los %s)")):format(big.d, FmtTime(big.t)) or "",
				r.casts, r.casts / r.alive * 60,
				r.dead and ("   ·   |cffff6060" .. (L("murió a los %s")):format(FmtTime(r.dead)) .. "|r") or ""))
		else
			w.rotInfo:SetText("")
		end
		w.empty:SetShown(not r or #r.rows == 0); w.empty:SetText(L("Sin casteos registrados para este jugador."))
		w.foot:SetText(L("«Uso» = casteos contra el máximo posible con su reutilización (contando desde el inicio). Las canalizaciones y los golpes automáticos no cuentan como ocupado."))
	elseif state.tab == "cmp" then
		state.cmpMode = state.cmpMode or "pull"
		w.cmpModeD:Refresh()
		local byPull = state.cmpMode == "pull"
		w.cmpPullD:SetShown(byPull)
		w.cmpPulls:SetShown(byPull); w.cmpBest:SetShown(not byPull)
		if byPull then
			if state.cmpOther and (state.cmpOther == pull or state.cmpOther.enc ~= pull.enc) then state.cmpOther = nil end
			state.cmpOther = state.cmpOther or DefaultOther(pull)
			w.cmpPullD:Refresh()
			if state.cmpOther then
				local rows, info = ComparePulls(pull, state.cmpOther)
				w.cmpPulls.list:SetItems(rows); w.cmpInfo:SetText(info)
			else
				w.cmpPulls.list:SetItems({}); w.cmpInfo:SetText("")
				w.empty:Show(); w.empty:SetText(L("No hay otros intentos contra este jefe en el registro."))
			end
			w.foot:SetText(L("Dif.: este intento contra el otro (verde = mejor). Muertes: este / otro. Por defecto se compara con la victoria más rápida."))
		else
			local rows, info = {}, ""
			if state.player then rows, info = CompareBest(pull, state.player) end
			w.cmpBest.list:SetItems(rows); w.cmpInfo:SetText(info)
			w.foot:SetText(L("Elegí el jugador arriba a la derecha. Rol: sanador si curó más de lo que dañó; tanque si lo declaró en GuildHub."))
		end
	end
end

-- Abre el detalle del registro para un encuentro (r) y, opcionalmente, un jugador.
function LV.Open(r, player)
	local pull = Logs.ForRecord(r)
	if not pull then return end
	win = win or Build()
	win.pull = pull
	win.rec = (r and not r.fromLog) and r or RecordFor(pull)
	if player and pull.p[player] then state.player = player end
	state.death = nil
	if state.cmpOther and state.cmpOther.enc ~= pull.enc then state.cmpOther = nil end
	win.title:SetText(("%s · %s"):format(pull.name or "?", L("Registro detallado")))
	local dur = pull.dur or 0
	win.info:SetText(("%s   %s   %s   %s   |cff999999%s · %s %s|r"):format(
		H.Date(pull.at or 0, "%d/%m/%Y %H:%M"), pull.ok and L("|cff40ff40Victoria|r") or L("|cffff4040Derrota|r"),
		FmtTime(dur), pull.zone or "",
		pull.shared and (L("compartido por ") .. H.Short(pull.by or "?")) or (pull.file or ""),
		H.Abbrev(pull.ev or 0), L("eventos")))
	win:Show()
	win:Raise()
	LV.Refresh()
end

function LV.Has(r) return Logs.ForRecord(r) ~= nil end

-- Ventana sólo de consumibles para un encuentro (con o sin registro detallado).
local consWin
function LV.HasCons(r)
	if not r then return false end
	if r.cons and next(r.cons) then return true end
	return Logs.ForRecord(r) ~= nil
end
function LV.OpenCons(r)
	local pull = Logs.ForRecord(r)
	if pull and not Logs.Detail(pull) then pull = nil end
	local rec = (r and not r.fromLog) and r or RecordFor(pull)
	if not consWin then
		consWin = UI.Window("GuildHubConsumables", "", 900, 460)
		consWin:SetFrameStrata("DIALOG")
		consWin.icon:SetTexture("Interface\\Icons\\INV_Potion_93")
		local body = UI.Panel(consWin)
		body:SetPoint("TOPLEFT", 8, -34); body:SetPoint("BOTTOMRIGHT", -8, 40)
		consWin.table = ConsTable(body)
		consWin.table:SetPoint("TOPLEFT", 4, -6); consWin.table:SetPoint("BOTTOMRIGHT", -4, 4)
		consWin.foot = UI.Text(consWin, "GameFontDisableSmall")
		consWin.foot:SetPoint("BOTTOMLEFT", 12, 10); consWin.foot:SetPoint("RIGHT", -12, 0)
		consWin.foot:SetJustifyH("LEFT")
	end
	consWin.title:SetText(("%s · %s"):format((r and r.name) or "?", L("Consumibles")))
	consWin.table.list:SetItems(ConsRows(pull, rec))
	local src = {}
	if rec and rec.cons then src[#src + 1] = L("lo que vio GuildHub al empezar el jefe") end
	if pull then src[#src + 1] = L("el registro de combate") end
	consWin.foot:SetText((L("Fuente: %s. ×N = veces usado. Pasá el mouse sobre un jugador para ver el detalle.")):format(#src > 0 and table.concat(src, L(" y ")) or "—"))
	consWin:Show()
	consWin:Raise()
end
