-- GuildHub :: ficha de un miembro (armory): datos del gremio, equipo, talentos y
-- estadísticas, rendimiento en bandas e historial de equipo.
-- El equipo sale de lo que comparte el jugador con GuildHub o, si no lo usa, de la última
-- vez que alguien del gremio lo inspeccionó a mano.
local _, H = ...
local L = H.L
local UI, D = H.UI, H.Data
local Char = H.Char

local card
local state = { tab = "general" }

local function Ago(ts)
	if not ts then return "?" end
	local d = (H.Now() - ts) / 86400
	if d < 1 / 24 then return L("ahora") end
	if d < 1 then return (L("hace %d h")):format(math.floor(d * 24)) end
	return (L("hace %d días")):format(math.floor(d))
end
H.Ago = Ago

local TABS = {
	{ key = "general", label = "General" },
	{ key = "gear",    label = "Equipo" },
	{ key = "talents", label = "Talentos y estadísticas" },
	{ key = "perf",    label = "Rendimiento" },
	{ key = "history", label = "Historial" },
}
H.LT(TABS)

-- Columnas del equipo, como la ventana de personaje.
local LEFT_SLOTS = { 1, 2, 3, 15, 5, 9, 16, 17, 18 }
local RIGHT_SLOTS = { 10, 6, 7, 8, 11, 12, 13, 14 }
local SLOT_BY_ID = {}
for _, s in ipairs(Char.SLOTS) do SLOT_BY_ID[s.id] = s end

local function ItemColor(id)
	local _, _, q = C_Item.GetItemInfo(id)
	return q and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q] and ITEM_QUALITY_COLORS[q].hex or "|cffffffff"
end

local function ItemText(id)
	if not id then return "|cff666666—|r" end
	return ItemColor(id) .. (Char.ItemName(id) or (L("objeto ") .. id)) .. "|r"
end

-------------------------------------------------------------------------------
-- Árbol de talentos dibujado como en el juego: una columna por rama, cada talento con su
-- ícono y rango (gris si no tiene puntos, verde con puntos, dorado al máximo).
-- tt = "rama,col,fila,hechizo,rango,máx;..." (Character.lua)
-------------------------------------------------------------------------------
local function ParseTree(tt)
	local nodes, branches = {}, {}
	for g, c, r, s, k, m in (tt or ""):gmatch("(%d+),(%d+),(%d+),(%d+),(%d+),(%d+)") do
		local n = { g = tonumber(g), c = tonumber(c), r = tonumber(r), spell = tonumber(s), rank = tonumber(k), max = tonumber(m) }
		nodes[#nodes + 1] = n
		local b = branches[n.g]
		if not b then b = { cols = 0, rows = 0, p = 0 }; branches[n.g] = b end
		b.cols, b.rows, b.p = math.max(b.cols, n.c), math.max(b.rows, n.r), b.p + n.rank
	end
	for i = 1, #branches do branches[i] = branches[i] or { cols = 1, rows = 1, p = 0 } end
	return nodes, branches
end

function H.TalentTree(parent)
	local f = CreateFrame("Frame", nil, parent)
	f.buttons, f.heads = {}, {}
	local function Button(i)
		local b = f.buttons[i]
		if b then return b end
		b = CreateFrame("Button", nil, f)
		b.border = b:CreateTexture(nil, "BACKGROUND"); b.border:SetAllPoints()
		b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetPoint("TOPLEFT", 2, -2); b.icon:SetPoint("BOTTOMRIGHT", -2, 2)
		b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
		b.rank = b:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
		b.rank:SetPoint("BOTTOMRIGHT", 3, -3)
		b:SetScript("OnEnter", function(self)
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			if not (self.spell and pcall(GameTooltip.SetSpellByID, GameTooltip, self.spell)) then GameTooltip:SetText("?") end
			GameTooltip:AddLine((L("Rango %d/%d")):format(self.n.rank, self.n.max), 1, 0.82, 0)
			GameTooltip:Show()
		end)
		b:SetScript("OnLeave", function() GameTooltip:Hide() end)
		f.buttons[i] = b
		return b
	end
	function f:Layout()
		local nodes, branches = self.nodes or {}, self.branches or {}
		for _, b in ipairs(self.buttons) do b:Hide() end
		for _, h in ipairs(self.heads) do h:Hide() end
		if #nodes == 0 then return end
		local w, h = self:GetWidth(), self:GetHeight()
		if not w or w <= 0 then return end
		local cols, rows = 0, 0
		for _, b in ipairs(branches) do cols = cols + b.cols; rows = math.max(rows, b.rows) end
		local cell = math.floor(math.min((w - (#branches - 1) * 14) / (cols + #branches * 0.2), (h - 18) / rows))
		cell = math.max(14, math.min(40, cell))
		local size = cell - 6
		local x0, starts = 0, {}
		for i, b in ipairs(branches) do
			starts[i] = x0
			local head = self.heads[i]
			if not head then head = UI.Text(self, "GameFontNormalSmall"); self.heads[i] = head end
			head:ClearAllPoints(); head:SetPoint("TOPLEFT", x0, 0)
			head:SetText(("%s |cffffffff%d|r"):format((self.names and self.names[i]) or (L("Rama %d")):format(i), b.p))
			head:Show()
			x0 = x0 + b.cols * cell + 14
		end
		for i, n in ipairs(nodes) do
			local b = Button(i)
			b.n, b.spell = n, n.spell
			b:SetSize(size, size)
			b:ClearAllPoints()
			b:SetPoint("TOPLEFT", starts[n.g] + (n.c - 1) * cell, -18 - (n.r - 1) * cell)
			local icon = C_Spell and C_Spell.GetSpellTexture and H.Plain(C_Spell.GetSpellTexture(n.spell))
			b.icon:SetTexture(icon or 134400)
			b.icon:SetDesaturated(n.rank == 0)
			b.icon:SetAlpha(n.rank == 0 and 0.45 or 1)
			if n.rank >= n.max and n.rank > 0 then b.border:SetColorTexture(1, 0.82, 0, 1)
			elseif n.rank > 0 then b.border:SetColorTexture(0.25, 0.9, 0.25, 1)
			else b.border:SetColorTexture(0.25, 0.25, 0.25, 1) end
			b.rank:SetText(n.rank > 0 and (n.max > 1 and (n.rank .. "/" .. n.max) or "") or "")
			b:Show()
		end
	end
	-- names: nombres de las ramas (de tal)
	function f:SetTree(tt, tal)
		self.nodes, self.branches = ParseTree(tt)
		self.names = {}
		for i, t in ipairs(tal or {}) do self.names[i] = t.n end
		self:Layout()
		return #self.nodes > 0
	end
	f:SetScript("OnSizeChanged", function(self) self:Layout() end)
	return f
end

local function SlotButton(parent)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(340, 34)
	b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetSize(30, 30); b.icon:SetPoint("LEFT")
	b.slotText = UI.Text(b, "GameFontDisableSmall"); b.slotText:SetPoint("TOPLEFT", 36, -2)
	b.text = UI.Text(b, "GameFontHighlightSmall"); b.text:SetPoint("BOTTOMLEFT", 36, 3); b.text:SetPoint("RIGHT", -2, 0); b.text:SetWordWrap(false)
	b:SetScript("OnEnter", function(self)
		if not self.link then return end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		pcall(GameTooltip.SetHyperlink, GameTooltip, self.link)
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", function() GameTooltip:Hide() end)
	b:SetScript("OnClick", function(self)
		if self.link and IsModifiedClick("CHATLINK") then
			local _, full = C_Item.GetItemInfo(self.link)
			if full then ChatEdit_InsertLink(full) end
		end
	end)
	return b
end

local function Build()
	card = UI.Window("GuildHubMemberCard", "", 760, 560)
	card:SetFrameStrata("DIALOG")

	card.head = UI.Text(card, "GameFontHighlightSmall")
	card.head:SetPoint("TOPLEFT", 12, -34); card.head:SetWidth(736); card.head:SetWordWrap(false)

	card.tabs = {}
	for i, tb in ipairs(TABS) do
		local w = tb.key == "talents" and 170 or 110
		local b = UI.Button(card, tb.label, w, 22, function() state.tab = tb.key; H.OpenMember(card.name) end)
		if i == 1 then b:SetPoint("TOPLEFT", 10, -54) else b:SetPoint("LEFT", card.tabs[i - 1], "RIGHT", 4, 0) end
		b.key = tb.key
		card.tabs[i] = b
	end

	local body = UI.Panel(card)
	body:SetPoint("TOPLEFT", 8, -82); body:SetPoint("BOTTOMRIGHT", -8, 44)
	card.panes = {}
	local function Pane(key)
		local p = CreateFrame("Frame", nil, body)
		p:SetPoint("TOPLEFT", 10, -8); p:SetPoint("BOTTOMRIGHT", -10, 8)
		card.panes[key] = p
		return p
	end

	-- General
	card.info = UI.ScrollText(Pane("general"))
	card.info:SetAllPoints()

	-- Equipo
	local gp = Pane("gear")
	card.gearSrc = UI.Text(gp, "GameFontDisableSmall")
	card.gearSrc:SetPoint("TOPLEFT", 0, 0); card.gearSrc:SetPoint("RIGHT", 0, 0); card.gearSrc:SetJustifyH("LEFT")
	card.slots = {}
	for i, id in ipairs(LEFT_SLOTS) do
		local b = SlotButton(gp); b:SetPoint("TOPLEFT", 0, -18 - (i - 1) * 36); b.slot = SLOT_BY_ID[id]
		card.slots[#card.slots + 1] = b
	end
	for i, id in ipairs(RIGHT_SLOTS) do
		local b = SlotButton(gp); b:SetPoint("TOPLEFT", 365, -18 - (i - 1) * 36); b.slot = SLOT_BY_ID[id]
		card.slots[#card.slots + 1] = b
	end
	card.noGear = UI.Text(gp, "GameFontDisable", "", "CENTER")
	card.noGear:SetPoint("CENTER"); card.noGear:SetWidth(600)

	-- Talentos y estadísticas
	local tp = Pane("talents")
	card.tree = H.TalentTree(tp)
	card.tree:SetPoint("TOPLEFT"); card.tree:SetPoint("BOTTOMLEFT", 0, 0); card.tree:SetWidth(470)
	card.talText = UI.ScrollText(tp)
	card.talText:SetPoint("TOPLEFT"); card.talText:SetPoint("BOTTOMLEFT"); card.talText:SetWidth(470)
	card.statText = UI.ScrollText(tp)
	card.statText:SetPoint("TOPLEFT", 490, 0); card.statText:SetPoint("BOTTOMRIGHT")

	-- Rendimiento e historial
	card.perf = UI.ScrollText(Pane("perf")); card.perf:SetAllPoints()
	card.hist = UI.ScrollText(Pane("history")); card.hist:SetAllPoints()

	local whisper = UI.Button(card, L("Susurrar"), 90, 24, function() H.OpenWhisper(card.name) end)
	whisper:SetPoint("BOTTOMLEFT", 10, 12)
	local invite = UI.Button(card, L("Invitar al grupo"), 120, 24, function() if card.name then C_PartyInfo.InviteUnit(card.name) end end)
	invite:SetPoint("LEFT", whisper, "RIGHT", 8, 0)
	card.hint = UI.Text(card, "GameFontDisableSmall", L("Mayús+clic en un objeto lo enlaza en el chat."))
	card.hint:SetPoint("LEFT", invite, "RIGHT", 12, 0)
end

local function ProfLine(p)
	local out = {}
	for _, pr in ipairs(p.profs or {}) do
		local def = D.PROF_BY_ID[pr.id]
		if def then out[#out + 1] = ("|T%s:14|t %s %d"):format(def.icon, def.name, pr.rank or 0) end
	end
	return #out > 0 and table.concat(out, "   ") or "|cff888888—|r"
end

-------------------------------------------------------------------------------
-- General
-------------------------------------------------------------------------------
local function GeneralText(name, r, p, class)
	local lines = {}
	local function Line(label, value) lines[#lines + 1] = ("|cffffd100%s:|r %s"):format(label, value) end
	local joined, lastOn = H.History.JoinDate(name)
	Line(L("En el gremio desde"), joined and H.Date(joined, "%d/%m/%Y") or L("antes de instalar el addon"))
	if r and not r.online then Line(L("Última conexión"), lastOn and Ago(lastOn) or "?") end
	local main = H.MainOf(name)
	if main then Line(L("Alter de"), H.ColorName(main, H.roster[main] and H.roster[main].class)) end
	local alts = {}
	for other in pairs(H.roster) do if other ~= name and H.MainOf(other) == name then alts[#alts + 1] = H.ColorName(other, H.roster[other].class) end end
	if #alts > 0 then Line(L("Alters"), table.concat(alts, ", ")) end
	local mk, ok2, calc = H.SpecOf(name, class)
	local ms, offs = D.Spec(class, mk), D.Spec(class, ok2)
	local byTal = calc and L(" |cff888888(según talentos)|r") or ""
	if p then
		Line(L("Principal"), ms and (ms.name .. byTal) or "—")
		Line(L("Secundaria"), offs and (offs.name .. ((calc and not p.off) and byTal or "")) or "—")
		Line(L("Profesiones"), ProfLine(p))
		if p.note and p.note ~= "" then Line(L("Disponibilidad"), p.note) end
		Line(L("Addon"), p.ver and (L("versión ") .. p.ver) or L("versión antigua"))
	else
		lines[#lines + 1] = L("|cff888888No usa el addon (o todavía no se sincronizó).|r")
		if ms then Line(L("Principal"), ms.name .. byTal) end
		if offs then Line(L("Secundaria"), offs.name .. byTal) end
	end
	if r and r.note and r.note ~= "" then Line(L("Nota pública"), r.note) end
	if r and r.onote and r.onote ~= "" then Line(L("Nota oficial"), r.onote) end
	local bd, bm = H.Birthday.Of(name)
	if bd then Line(L("Cumpleaños"), ("%02d/%02d"):format(bd, bm)) end
	local aw = H.Away.At(name, H.Now())
	if aw then Line(L("Ausente"), (L("hasta el %s%s")):format(date("%d/%m", aw.to), aw.why and (" (" .. aw.why .. ")") or "")) end
	for _, l in ipairs(H.Locks.Of(name)) do Line(L("Bloqueado"), H.Locks.Text(l)) end
	local cores = {}
	for _, ro in ipairs(H.Live("rosters")) do if ro.members and ro.members[name] then cores[#cores + 1] = ro.name or "?" end end
	if #cores > 0 then Line(L("Cores"), table.concat(cores, ", ")) end
	local ban = H.IsBanned(name)
	if ban then lines[#lines + 1] = (L("|cffff40ffEn lista negra:|r %s")):format(ban.reason or "?") end
	local loot = H.Loot.List(function(l) return l.w == name end)
	if #loot > 0 then
		lines[#lines + 1] = " "
		Line(L("Botín recibido"), (L("%d objetos")):format(#loot))
		for i = 1, math.min(6, #loot) do lines[#lines + 1] = ("   %s |cff888888%s|r"):format(loot[i].item or "?", H.Date(loot[i].at, "%d/%m")) end
	end
	if p and p.st then
		lines[#lines + 1] = " "
		for _, st in ipairs(Char.STATS) do
			if p.st[st.key] then Line(st.label, BreakUpLargeNumbers and BreakUpLargeNumbers(p.st[st.key]) or p.st[st.key]) end
		end
	end
	return table.concat(lines, "\n")
end

-------------------------------------------------------------------------------
-- Equipo
-------------------------------------------------------------------------------
local function FillGear(name)
	local gearStr, il, _, _, src, at = Char.GearOf(name)
	local gear = gearStr and Char.ParseGear(gearStr)
	local missing = 0
	for _, b in ipairs(card.slots) do
		local it = gear and gear[b.slot.id]
		b:SetShown(gear ~= nil)
		b.slotText:SetText(b.slot.name)
		if it then
			b.link = ("item:%d:%d"):format(it.id, it.ench or 0)
			b.icon:SetTexture(Char.ItemIcon(it.id))
			local warn = ""
			if b.slot.ench and (it.ench or 0) == 0 then warn = L("  |cffff4040sin encantar|r"); missing = missing + 1 end
			b.text:SetText(ItemText(it.id) .. warn)
		else
			b.link = nil
			b.icon:SetTexture("Interface\\PaperDoll\\UI-Backpack-EmptySlot")
			b.text:SetText(L("|cff888888vacío|r"))
		end
	end
	if not gear then
		card.gearSrc:SetText("")
		card.noGear:SetText(L("Sin datos de equipo.\n\nSi usa GuildHub, aparecen cuando se conecte. Si no lo usa, aparecen cuando alguien del gremio con GuildHub lo inspeccione."))
		card.noGear:Show()
		return
	end
	card.noGear:Hide()
	local srcText = src == "self" and L("Compartido por el jugador con GuildHub") or (L("Inspeccionado %s (no usa GuildHub)")):format(Ago(at))
	card.gearSrc:SetText(("%s   ·   %s%s"):format(srcText, il and (L("nivel de objeto |cffffffff%.1f|r")):format(il) or "",
		missing > 0 and ("   ·   " .. (L("|cffff4040%d sin encantar|r")):format(missing)) or ""))
end

-------------------------------------------------------------------------------
-- Talentos y estadísticas
-------------------------------------------------------------------------------
local function Bar(v, max, width)
	local n = max > 0 and math.floor(v / max * width + 0.5) or 0
	-- "||" se ve como una barra vertical
	return "|cffffd100" .. string.rep("||", n) .. "|r|cff333333" .. string.rep("||", width - n) .. "|r"
end

local function TalentText(name)
	local _, _, tal, tkey, src = Char.GearOf(name)
	if not tal then
		local p = H.G().profiles[name]
		tal, tkey = p and p.tal, p and p.tkey
	end
	if not tal or #tal == 0 then
		return L("|cff888888Sin datos de talentos todavía. Se leen de quien usa GuildHub o al inspeccionarlo (si el juego lo permite: /gh sondeo).|r")
	end
	local line, top = Char.TalentLine(tal)
	local out
	if #tal == 1 then
		-- árbol moderno: especialización y puntos, más la lista de talentos elegidos
		out = { ("|cffffd100%s|r  |cffffffff%s|r"):format(L("Talentos"), line) }
	else
		out = { ("|cffffd100%s|r  |cffffffff%s|r  (%s)"):format(L("Talentos"), line, top or "?"), " " }
		for _, t in ipairs(tal) do
			out[#out + 1] = ("%-s  |cffffffff%d|r"):format(t.n or "?", t.p or 0)
			out[#out + 1] = Bar(t.p or 0, 51, 40)
		end
	end
	if tkey and #tkey > 0 then
		out[#out + 1] = " "
		out[#out + 1] = "|cffffd100" .. (#tal == 1 and L("Talentos elegidos") or L("Talentos clave")) .. "|r"
		for _, k in ipairs(tkey) do out[#out + 1] = "  " .. k end
	end
	if src == "insp" then out[#out + 1] = " "; out[#out + 1] = L("|cff888888(de la última inspección)|r") end
	return table.concat(out, "\n")
end

local function StatsText(name)
	local p = H.G().profiles[name]
	local cs = p and p.cs
	if not cs then
		return L("|cff888888Las estadísticas sólo las comparte el propio jugador con GuildHub (al inspeccionar no se pueden leer).|r")
	end
	local out = { "|cffffd100" .. L("Estadísticas") .. "|r" }
	for _, c in ipairs(Char.COMBAT) do
		local v = cs[c.key]
		if v and v ~= 0 then
			out[#out + 1] = ("%s: |cffffffff%s|r"):format(c.label, c.pct and ("%.1f%%"):format(v) or (BreakUpLargeNumbers and BreakUpLargeNumbers(v) or v))
		end
	end
	out[#out + 1] = " "
	out[#out + 1] = "|cffffd100" .. L("Resistencias") .. "|r"
	for _, r in ipairs(Char.RESIST) do
		local v = cs.res and cs.res[r.key] or 0
		out[#out + 1] = ("%s: %s%d|r"):format(r.label, v >= 100 and "|cff40ff40" or (v > 0 and "|cffffffff" or "|cff666666"), v)
	end
	return table.concat(out, "\n")
end

-- Resumen para «Mi perfil»: talentos, nivel de objeto, encantamientos que faltan y estadísticas.
function H.MemberSummary(name)
	local gearStr, il, tal = Char.GearOf(name)
	local out = {}
	local line = Char.TalentLine(tal)
	if line then out[#out + 1] = ("|cffffd100%s:|r %s"):format(L("Talentos"), line) end
	if il then out[#out + 1] = ("|cffffd100%s:|r %.1f"):format(L("Nivel de objeto"), il) end
	if gearStr then
		local gear, missing = Char.ParseGear(gearStr), {}
		for _, s in ipairs(Char.SLOTS) do
			local it = gear[s.id]
			if s.ench and it and (it.ench or 0) == 0 then missing[#missing + 1] = s.name end
		end
		out[#out + 1] = #missing == 0 and L("|cff40ff40Todo encantado|r") or ("|cffff4040" .. L("Sin encantar: ") .. table.concat(missing, ", ") .. "|r")
	end
	out[#out + 1] = " "
	out[#out + 1] = StatsText(name)
	return table.concat(out, "\n")
end

-------------------------------------------------------------------------------
-- Rendimiento (últimos 60 días)
-------------------------------------------------------------------------------
local PERF_DAYS = 60
local function PerfText(name)
	local RL = H.RaidLog
	local since = H.Now() - PERF_DAYS * 86400
	local encs = RL.Encounters(function(e) return (e.at or 0) > since and RL.Kind(e) == "raid" end)
	local days, myDays = {}, {}
	local bosses, order = {}, {}
	local tries, kills, deaths, killers = 0, 0, 0, {}
	local consN, flask, food, elixir = 0, 0, 0, 0
	for _, e in ipairs(encs) do
		days[e.day or "?"] = true
		local row = e.p[name]
		if row then
			myDays[e.day or "?"] = true
			tries = tries + 1
			if e.ok then kills = kills + 1 end
			local b = bosses[e.name]
			if not b then b = { name = e.name, n = 0, k = 0, dps = 0, hps = 0, sum = 0, dt = 0 }; bosses[e.name] = b; order[#order + 1] = b end
			b.n = b.n + 1
			if e.ok then
				b.k = b.k + 1
				local dps, hps = RL.Value(row, "dps") or 0, RL.Value(row, "hps") or 0
				if dps > b.dps then b.dps = dps end
				if hps > b.hps then b.hps = hps end
				b.sum = b.sum + math.max(dps, hps)
			end
			for _, d in ipairs(e.deaths or {}) do
				if d.n == name then
					deaths = deaths + 1; b.dt = b.dt + 1
					local k = d.sn or (d.s and C_Spell and C_Spell.GetSpellName and H.Plain(C_Spell.GetSpellName(d.s))) or d.by
					if k then killers[k] = (killers[k] or 0) + 1 end
				end
			end
			if e.cons then
				consN = consN + 1
				local has = {}
				for _, id in ipairs(e.cons[name] or {}) do
					local n = C_Spell and C_Spell.GetSpellName and H.Plain(C_Spell.GetSpellName(id))
					local cat = D.ConsCat(id, n)
					if cat then has[cat] = true end
				end
				if has.flask then flask = flask + 1 end
				if has.food then food = food + 1 end
				if has.elixir then elixir = elixir + 1 end
			end
		end
	end
	local nDays, nMine = 0, 0
	for _ in pairs(days) do nDays = nDays + 1 end
	for _ in pairs(myDays) do nMine = nMine + 1 end
	local out = { ("|cffffd100%s|r"):format((L("Bandas de los últimos %d días")):format(PERF_DAYS)) }
	if tries == 0 then
		out[#out + 1] = L("|cff888888Sin encuentros de banda registrados con este jugador.|r")
	else
		out[#out + 1] = (L("Asistencia: |cffffffff%d de %d días de banda|r (%.0f%%)   ·   %d intentos, %d victorias   ·   %d muertes")):format(
			nMine, nDays, nDays > 0 and nMine / nDays * 100 or 0, tries, kills, deaths)
		if consN > 0 then
			out[#out + 1] = (L("Consumibles al empezar el jefe (%d jefes con datos): frasco %.0f%% · elixires %.0f%% · comida %.0f%%")):format(
				consN, flask / consN * 100, elixir / consN * 100, food / consN * 100)
		end
		local kl = {}
		for k, n in pairs(killers) do kl[#kl + 1] = { k = k, n = n } end
		table.sort(kl, function(a, b) return a.n > b.n end)
		if #kl > 0 then
			local parts = {}
			for i = 1, math.min(3, #kl) do parts[i] = ("%s ×%d"):format(kl[i].k, kl[i].n) end
			out[#out + 1] = L("Lo que más lo mató: ") .. table.concat(parts, ", ")
		end
		out[#out + 1] = " "
		out[#out + 1] = "|cffffd100" .. L("Por jefe (mejor y promedio en victorias)") .. "|r"
		table.sort(order, function(a, b) return a.name < b.name end)
		for _, b in ipairs(order) do
			local main = b.hps > b.dps and "HPS" or "DPS"
			local best = math.max(b.dps, b.hps)
			out[#out + 1] = ("  %s: %d/%d   %s %s |cff888888(prom. %s)|r%s"):format(b.name or "?", b.k, b.n, main,
				best > 0 and H.Abbrev(best) or "—", b.k > 0 and H.Abbrev(b.sum / b.k) or "—",
				b.dt > 0 and ("   |cffff6060" .. (L("%d muertes")):format(b.dt) .. "|r") or "")
		end
	end
	-- listo para la banda
	out[#out + 1] = " "
	out[#out + 1] = "|cffffd100" .. L("Listo para la banda") .. "|r"
	local gearStr, il = Char.GearOf(name)
	if gearStr then
		local gear, missing = Char.ParseGear(gearStr), {}
		for _, s in ipairs(Char.SLOTS) do
			local it = gear[s.id]
			if s.ench and it and (it.ench or 0) == 0 then missing[#missing + 1] = s.name end
		end
		out[#out + 1] = #missing == 0 and L("  |cff40ff40Todo encantado|r") or ("  |cffff4040" .. L("Sin encantar: ") .. table.concat(missing, ", ") .. "|r")
		if il then
			local need = H.db and H.db.minIlvl
			out[#out + 1] = (L("  Nivel de objeto: %s%.1f|r")):format((need and il < need) and "|cffff4040" or "|cffffffff", il)
		end
	else
		out[#out + 1] = L("  |cff888888Sin datos de equipo.|r")
	end
	local p = H.G().profiles[name]
	local res = p and p.cs and p.cs.res
	if res then
		local parts = {}
		for _, r in ipairs(Char.RESIST) do if (res[r.key] or 0) > 0 then parts[#parts + 1] = ("%s %d"):format(r.label, res[r.key]) end end
		out[#out + 1] = "  " .. L("Resistencias: ") .. (#parts > 0 and table.concat(parts, " · ") or "—")
	end
	return table.concat(out, "\n")
end

-------------------------------------------------------------------------------
-- Historial de equipo y botín
-------------------------------------------------------------------------------
local function HistoryText(name)
	local log = H.G().gearlog[name] or {}
	local out = {}
	-- nivel de objeto a lo largo del tiempo
	if #log > 0 then
		local parts = {}
		for i = math.max(1, #log - 11), #log do
			local e = log[i]
			parts[#parts + 1] = ("%s |cffffffff%s|r"):format(H.Date(e.at, "%d/%m"), e.il and ("%.1f"):format(e.il) or "?")
		end
		out[#out + 1] = "|cffffd100" .. L("Nivel de objeto") .. "|r   " .. table.concat(parts, "  »  ")
		out[#out + 1] = " "
		out[#out + 1] = "|cffffd100" .. L("Cambios de equipo") .. "|r"
		for i = #log, 2, -1 do
			local diff = Char.GearDiff(log[i - 1].g, log[i].g)
			if #diff > 0 then
				out[#out + 1] = ("|cffaaaaaa%s|r"):format(H.Date(log[i].at, "%d/%m/%Y"))
				for _, d in ipairs(diff) do
					out[#out + 1] = ("   %s: %s » %s"):format(d.slot.name, ItemText(d.from), ItemText(d.to))
				end
			end
		end
		if #log == 1 then out[#out + 1] = L("|cff888888Todavía no hubo cambios desde la primera foto.|r") end
	else
		out[#out + 1] = L("|cff888888Sin historial todavía: GuildHub guarda una foto del equipo cada día que cambia.|r")
	end
	-- botín recibido: ¿se lo puso?
	local loot = H.Loot.List(function(l) return l.w == name end)
	if #loot > 0 then
		out[#out + 1] = " "
		out[#out + 1] = "|cffffd100" .. L("Botín recibido y si se lo puso") .. "|r"
		for _, l in ipairs(loot) do
			local worn
			if l.iid and #log > 0 then
				worn = false
				for _, e in ipairs(log) do
					if (e.at or 0) >= (l.at or 0) - 60 and (e.g or ""):find(":" .. l.iid .. ":", 1, true) then worn = true break end
				end
			end
			local mark = worn == nil and "|cff888888?|r" or (worn and L("|cff40ff40puesto|r") or L("|cffff8040nunca se lo puso|r"))
			out[#out + 1] = ("   %s %s  |cff888888%s|r"):format(mark, l.item or "?", H.Date(l.at or 0, "%d/%m"))
		end
	end
	return table.concat(out, "\n")
end

-------------------------------------------------------------------------------
-- Abrir
-------------------------------------------------------------------------------
function H.OpenMember(name, tab)
	if not name then return end
	if not card then Build() end
	if tab then state.tab = tab end
	card.name = name
	local r = H.roster[name]
	local g = H.G()
	local p = g.profiles[name]
	if p and p.del then p = nil end
	local snap = g.members[name]
	local ins = g.insp[name]
	local class = (r and r.class) or (p and p.class) or (snap and snap.c) or (ins and ins.class)

	card.title:SetText(H.Short(name))
	local headParts = { H.ColorName(name, class) }
	if r then
		headParts[#headParts + 1] = (L("Nivel %d")):format(r.level or 0)
		headParts[#headParts + 1] = r.rankName or "?"
		headParts[#headParts + 1] = r.online and L("|cff40ff40Conectado|r") .. (r.zone and (" · " .. r.zone) or "") or L("|cff888888Desconectado|r")
	else
		headParts[#headParts + 1] = L("|cffff6060Ya no está en el gremio|r")
	end
	local _, il, tal = Char.GearOf(name)
	if il then headParts[#headParts + 1] = (L("Nivel de objeto |cffffffff%.1f|r")):format(il) end
	local tline = Char.TalentLine(tal or (p and p.tal))
	if tline then headParts[#headParts + 1] = tline end
	card.head:SetText(table.concat(headParts, "   ·   "))

	for _, b in ipairs(card.tabs) do
		local on = b.key == state.tab
		UI.TabState(b, on)
	end
	for key, pane in pairs(card.panes) do pane:SetShown(key == state.tab) end

	if state.tab == "general" then card.info:SetText(GeneralText(name, r, p, class))
	elseif state.tab == "gear" then FillGear(name)
	elseif state.tab == "talents" then
		local _, _, tl, _, _, _, tt = Char.GearOf(name)
		local hasTree = card.tree:SetTree(tt, tl)
		card.tree:SetShown(hasTree); card.talText:SetShown(not hasTree)
		if not hasTree then card.talText:SetText(TalentText(name)) end
		card.statText:SetText(StatsText(name))
	elseif state.tab == "perf" then card.perf:SetText(PerfText(name))
	elseif state.tab == "history" then card.hist:SetText(HistoryText(name))
	end
	card:Show()
end

-- refrescar si llegan nombres de objetos que no estaban en caché
local refreshPending = false
H:On("GET_ITEM_INFO_RECEIVED", function()
	if card and card:IsShown() and not refreshPending then
		refreshPending = true
		C_Timer.After(0.5, function() refreshPending = false; if card:IsShown() then H.OpenMember(card.name) end end)
	end
end)
