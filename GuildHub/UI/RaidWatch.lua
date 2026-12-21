-- GuildHub :: rastreador de auras y rastreador de tótems (Herramientas → Auras / Tótems)
--
-- Auras: una lista propia de beneficios o perjuicios a vigilar en vos, tu objetivo, tu
--   foco o todo el grupo. En combate el juego oculta los datos de las auras: lo que ya se
--   veía sigue contando, y el tiempo lo dibuja el juego cuando no deja leerlo.
-- Tótems: los tótems activos de cada chamán del grupo, por elemento. Los propios se leen
--   del juego; los de otros usuarios de GuildHub llegan por mensaje, y los del resto se
--   deducen de los lanzamientos que se ven.
local _, H = ...
local L = H.L
local UI = H.UI
local Plain = H.Plain
local Comm = H.Comm

local RW = {}
H.RaidWatch = RW

local function GroupUnits()
	local out = {}
	if IsInRaid() then
		for i = 1, GetNumGroupMembers() do out[#out + 1] = "raid" .. i end
	else
		out[1] = "player"
		for i = 1, 4 do if UnitExists("party" .. i) then out[#out + 1] = "party" .. i end end
	end
	return out
end

-- Nombre de hechizo por número, guardado (en banda llegan cientos de lanzamientos por minuto)
local spellNames = {}
local function CastName(id)
	local n = spellNames[id]
	if n == nil then
		n = C_Spell and C_Spell.GetSpellName and Plain(C_Spell.GetSpellName(id)) or false
		spellNames[id] = n
	end
	return n or nil
end

local function GroupChannel()
	if IsInRaid() then return "RAID" end
	if IsInGroup() then return "PARTY" end
end

local function NewIcon(parent)
	local b = CreateFrame("Button", nil, parent)
	b.tex = b:CreateTexture(nil, "ARTWORK"); b.tex:SetAllPoints(); b.tex:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	b.cd = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
	b.cd:SetAllPoints(); b.cd:SetDrawEdge(false)
	-- la sombra crece con el tiempo que pasó (al recién ponerse, el ícono se ve entero)
	b.cd:SetReverse(true)
	if b.cd.SetSwipeColor then b.cd:SetSwipeColor(0, 0, 0, 0.55) end
	if b.cd.SetHideCountdownNumbers then b.cd:SetHideCountdownNumbers(false) end
	b.count = b:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
	b.count:SetPoint("BOTTOMRIGHT", -1, 1)
	b.label = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	b.label:SetPoint("TOP", b, "BOTTOM", 0, -1)
	b:SetScript("OnLeave", function() GameTooltip:Hide() end)
	return b
end

-- Tiempo restante en el ícono: con el objeto de duración del juego si existe (sirve aunque
-- esté oculto), o con inicio y duración cuando se pueden leer.
local function SetTimer(b, unit, aura)
	local done = false
	if aura and aura.auraInstanceID and C_UnitAuras and C_UnitAuras.GetAuraDuration and b.cd.SetCooldownFromDurationObject then
		local ok, obj = pcall(C_UnitAuras.GetAuraDuration, unit, aura.auraInstanceID)
		if ok and obj then done = pcall(b.cd.SetCooldownFromDurationObject, b.cd, obj) end
	end
	if not done then
		local exp, dur = aura and Plain(aura.expirationTime), aura and Plain(aura.duration)
		if type(exp) == "number" and type(dur) == "number" and dur > 0 then
			b.cd:SetCooldown(exp - dur, dur)
		elseif b.estExp and b.estDur then
			b.cd:SetCooldown(b.estExp - b.estDur, b.estDur)
		else
			b.cd:Clear()
		end
	end
end

local function SetStacks(b, unit, aura)
	b.count:SetText("")
	if not aura then return end
	if aura.auraInstanceID and C_UnitAuras and C_UnitAuras.GetAuraApplicationDisplayCount then
		local ok, txt = pcall(C_UnitAuras.GetAuraApplicationDisplayCount, unit, aura.auraInstanceID, 2, 99)
		if ok and txt ~= nil and pcall(b.count.SetText, b.count, txt) then return end
	end
	local n = Plain(aura.applications)
	if type(n) == "number" and n > 1 then b.count:SetText(n) end
end

-------------------------------------------------------------------------------
-- Rastreador de auras
-------------------------------------------------------------------------------
local UNITS = { player = "Yo", target = "Objetivo", focus = "Foco", group = "Grupo" }
local UNIT_ORDER = { "player", "target", "focus", "group" }

local function AuraCfg()
	local c = H.db.trackers.auras
	c.list = c.list or {}
	if c.missing == nil then c.missing = true end
	if c.labels == nil then c.labels = true end
	return c
end
RW.AuraCfg = AuraCfg

-- Busca el aura de una entrada en una unidad. Devuelve la tabla del aura o nil.
local function FindAura(unit, e)
	if not C_UnitAuras or not Plain(UnitExists(unit)) then return nil end
	local filter = e.debuff and "HARMFUL" or "HELPFUL"
	if e.mine then filter = filter .. "|PLAYER" end
	if unit == "player" and e.id and C_UnitAuras.GetPlayerAuraBySpellID and not e.mine then
		local ok, a = pcall(C_UnitAuras.GetPlayerAuraBySpellID, e.id)
		if ok and a then return a end
	end
	if e.name and C_UnitAuras.GetAuraDataBySpellName then
		local ok, a = pcall(C_UnitAuras.GetAuraDataBySpellName, unit, e.name, filter)
		if ok and a then return a end
	end
	if C_UnitAuras.GetAuraDataByIndex then
		for i = 1, 40 do
			local ok, a = pcall(C_UnitAuras.GetAuraDataByIndex, unit, i, filter)
			if not ok or not a then break end
			local n, id = Plain(a.name), Plain(a.spellId)
			if (e.id and id == e.id) or (e.name and n == e.name) then return a end
		end
	end
end

local auraFrame
local state = {}   -- [índice de entrada] = { exp, dur } última lectura legible

local function AuraItems(out)
	wipe(out)
	local cfg = AuraCfg()
	if H.Trackers and H.Trackers.test then
		local list = #cfg.list > 0 and cfg.list or {
			{ id = 1243, unit = "player" }, { id = 139, unit = "player" }, { id = 1459, unit = "group" }, { id = 1126, unit = "target", debuff = false },
		}
		local t0 = H.Trackers.testStart or GetTime()
		for i, e in ipairs(list) do
			if not e.icon and e.id and C_Spell and C_Spell.GetSpellTexture then e.icon = Plain(C_Spell.GetSpellTexture(e.id)); e.name = e.name or Plain(C_Spell.GetSpellName(e.id)) end
			local it = { e = e, index = i, active = i % 4 ~= 0 or e.unit == "group" }
			if e.unit == "group" then it.have, it.total, it.missing = 7, 10, { "Borak", "Fenn", "Joss" }
			elseif it.active then it.est = { exp = t0 + 60 + i * 45, dur = 120 + i * 60 } end
			if it.active or cfg.missing then out[#out + 1] = it end
		end
		return out
	end
	local secret = H.AurasSecret()
	local now = GetTime()
	for i, e in ipairs(cfg.list) do
		local it = { e = e, index = i }
		if e.unit == "group" then
			local units = GroupUnits()
			local have, total, missing = 0, 0, {}
			if secret and state[i] and state[i].group then
				it.have, it.total, it.missing, it.frozen = state[i].have, state[i].total, state[i].missing, true
			else
				for _, u in ipairs(units) do
					if Plain(UnitIsConnected(u)) ~= false and not Plain(UnitIsDeadOrGhost(u)) then
						total = total + 1
						if FindAura(u, e) then have = have + 1 else missing[#missing + 1] = H.UnitFullName(u) end
					end
				end
				it.have, it.total, it.missing = have, total, missing
				state[i] = { group = true, have = have, total = total, missing = missing }
			end
			it.active = it.have > 0
		else
			local a = FindAura(e.unit, e)
			if a then
				it.active, it.aura, it.unit = true, a, e.unit
				local exp, dur = Plain(a.expirationTime), Plain(a.duration)
				if type(exp) == "number" then state[i] = { exp = exp, dur = dur } end
			elseif secret and state[i] and state[i].exp and state[i].exp > now and e.unit == "player" then
				-- el juego dejó de mostrarla al entrar en combate: sigue la última lectura
				it.active, it.est, it.unit = true, state[i], e.unit
			else
				state[i] = nil
			end
		end
		if it.active or cfg.missing then out[#out + 1] = it end
	end
	return out
end

local function AuraTooltip(self)
	local it = self.item
	if not it then return end
	GameTooltip:SetOwner(self, "ANCHOR_LEFT")
	if it.e.id then GameTooltip:SetSpellByID(it.e.id) else GameTooltip:SetText(it.e.name or "?", 1, 1, 1) end
	GameTooltip:AddLine((L("Vigilada en: %s")):format(L(UNITS[it.e.unit] or it.e.unit)), 0.6, 0.8, 1)
	if it.e.unit == "group" then
		GameTooltip:AddLine((L("La tienen %d de %d")):format(it.have or 0, it.total or 0), 1, 1, 1)
		if it.missing and #it.missing > 0 then
			local names = {}
			for k = 1, math.min(15, #it.missing) do names[k] = H.Short(it.missing[k]) end
			GameTooltip:AddLine(L("Les falta: ") .. table.concat(names, ", "), 1, 0.5, 0.5, true)
		end
		if it.frozen then GameTooltip:AddLine(L("En combate el juego oculta las auras: es la última foto."), 0.6, 0.6, 0.6, true) end
	end
	GameTooltip:Show()
end

local function AuraLayout(f)
	local items = f.items
	local W, Hh = math.max(1, f.body:GetWidth()), math.max(1, f.body:GetHeight())
	local cfg = AuraCfg()
	local n = #items
	local iconSz, fontSz = H.Trackers.Size("auras")
	local labelH = cfg.labels and ((fontSz or 10) + 2) or 0
	local lblFont = UI.SizedFont("GameFontHighlightSmall", fontSz)
	local cntFont = UI.SizedFont("NumberFontNormalSmall", fontSz)
	-- el ícono más grande que entra con todos los ítems (o el tamaño elegido)
	local size = iconSz or 16
	if not iconSz then
		for s = 64, 16, -2 do
			local cols = math.max(1, math.floor(W / (s + 4)))
			local rows = math.ceil(math.max(1, n) / cols)
			if rows * (s + 4 + labelH) <= Hh then size = s break end
		end
	end
	local cols = math.max(1, math.floor(W / (size + 4)))
	f.icons = f.icons or {}
	for i, it in ipairs(items) do
		local b = f.icons[i]
		if not b then
			b = NewIcon(f.body)
			b:SetScript("OnEnter", AuraTooltip)
			b:RegisterForClicks("RightButtonUp")
			b:SetScript("OnClick", function() RW.OpenConfig("auratrack") end)
			f.icons[i] = b
		end
		b.item = it
		b:SetSize(size, size)
		b.label:SetFontObject(lblFont); b.count:SetFontObject(cntFont)
		b:ClearAllPoints()
		b:SetPoint("TOPLEFT", ((i - 1) % cols) * (size + 4), -math.floor((i - 1) / cols) * (size + 4 + labelH))
		b.tex:SetTexture(it.e.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
		b.tex:SetDesaturated(not it.active)
		b.tex:SetAlpha(it.active and 1 or 0.35)
		b.label:SetShown(cfg.labels)
		if it.e.unit == "group" then
			b.cd:Clear(); b.count:SetText("")
			local col = (it.have or 0) >= (it.total or 0) and "|cff40ff40" or "|cffff6060"
			b.label:SetText(col .. (it.have or 0) .. "/" .. (it.total or 0) .. "|r")
		else
			b.estExp, b.estDur = it.est and it.est.exp, it.est and it.est.dur
			if it.active then SetTimer(b, it.unit, it.aura) else b.cd:Clear() end
			SetStacks(b, it.unit, it.aura)
			b.label:SetText(it.e.unit == "player" and "" or ("|cff9999ff" .. L(UNITS[it.e.unit]) .. "|r"))
		end
		b:Show()
	end
	for i = n + 1, #(f.icons) do f.icons[i]:Hide(); f.icons[i].item = nil end
	f.empty:SetShown(n == 0)
	f.empty:SetText(#cfg.list == 0 and L("Sin auras en la lista. Clic derecho para agregar.") or L("Ninguna activa."))
end

function RW.ShowAuras(show)
	if not auraFrame then
		local f = H.Trackers.MakeWindow("auras", L("Auras"), 220, 90)
		f.items = {}
		f.body = CreateFrame("Frame", nil, f)
		f.body:SetPoint("TOPLEFT", 4, -20); f.body:SetPoint("BOTTOMRIGHT", -4, 14)
		f.empty = UI.Text(f, "GameFontDisableSmall", "", "CENTER")
		f.empty:SetPoint("LEFT", 8, 0); f.empty:SetPoint("RIGHT", -8, 0)
		local gear = UI.IconButton(f, "Interface\\Buttons\\UI-OptionsButton", 12, function() RW.OpenConfig("auratrack") end, L("Elegir qué auras vigilar"))
		gear:SetPoint("RIGHT", f.closeBtn, "LEFT", -4, 0)
		f:SetScript("OnMouseUp", function(_, button) if button == "RightButton" then RW.OpenConfig("auratrack") end end)
		local acc = 1
		f:SetScript("OnUpdate", function(self, e)
			acc = acc + e
			if acc < 0.3 and not self.dirty then return end
			acc, self.dirty = 0, false
			AuraItems(self.items)
			AuraLayout(self)
		end)
		f:SetScript("OnSizeChanged", function(self) self.dirty = true end)
		auraFrame = f
	end
	if show == nil then show = not auraFrame:IsShown() end
	H.db.trackers.auras.shown = show
	auraFrame:SetShown(show)
end

function RW.AuraChanged()
	wipe(state)
	if auraFrame then auraFrame.dirty = true end
end

-- Agrega una entrada a partir de lo escrito (nombre o número de hechizo)
function RW.AddAura(text, unit, debuff, mine)
	text = H.Trim(text or "")
	if text == "" then return false, L("Escribí el nombre o el número del hechizo.") end
	local id = tonumber(text:match("^%d+$") or (text:match("spell:(%d+)")))
	local name, icon
	if id and C_Spell and C_Spell.GetSpellName then
		name = Plain(C_Spell.GetSpellName(id))
		if not name then return false, L("No existe un hechizo con ese número.") end
	else
		name = text
		if C_Spell and C_Spell.GetSpellInfo then
			local ok, info = pcall(C_Spell.GetSpellInfo, text)
			if ok and type(info) == "table" then
				id = Plain(info.spellID); name = Plain(info.name) or text
			end
		end
	end
	if id and C_Spell and C_Spell.GetSpellTexture then icon = Plain(C_Spell.GetSpellTexture(id)) end
	local list = AuraCfg().list
	for _, e in ipairs(list) do
		if e.name == name and e.unit == unit and (e.debuff or false) == (debuff or false) then return false, L("Ya está en la lista.") end
	end
	if #list >= 40 then return false, L("La lista ya tiene 40 auras.") end
	list[#list + 1] = { name = name, id = id, icon = icon, unit = unit or "player", debuff = debuff or nil, mine = mine or nil }
	RW.AuraChanged()
	return true
end

H:On("GH_READY", function()
	if H.db.trackers.auras.shown then RW.ShowAuras(true) end
end)

H:On("GH_TOGGLE_TRACKER", function(which)
	if which == "auras" then RW.ShowAuras() end
end)

-------------------------------------------------------------------------------
-- Configuración (pestaña Auras de Herramientas)
-------------------------------------------------------------------------------
function RW.OpenConfig(tab)
	H.toolsTab = tab
	UI.ShowPage("raidtools")
	if UI.RefreshCurrent then UI.RefreshCurrent() end
end

local Card, InfoCard, Buttons, Hint = UI.Card, UI.InfoCard, UI.CardButtons, UI.CardHint

function RW.BuildAuraConfig(p)
	local info = InfoCard(p, L("Rastreador de auras"),
		L("Una ventanita con las auras que elijas: en vos, en tu objetivo, en tu foco o en todo el grupo (cuántos la tienen y a quién le falta).\nEn combate el juego oculta las auras: las que ya se veían siguen con su tiempo, y la del grupo queda con la última foto."))
	local acts = Buttons(Card(p, L("Acciones"), info, 92), {
		{ L("Mostrar / ocultar la ventana"), function() RW.ShowAuras() end },
	})
	Hint(acts, L("Atajo: /gh auras  ·  Clic derecho sobre la ventana abre esta configuración."))

	local add = Card(p, L("Agregar aura"), acts, 96)
	p.edit = UI.Edit(add, 220, 22, { max = 80, onEnter = function() p.doAdd() end })
	p.edit:SetPoint("TOPLEFT", 12, -32)
	UI.Tooltip(p.edit, L("Nombre o número del hechizo"), L("Por ejemplo: Escudo de poder: Palabra, o 17 (número del hechizo)."))
	p.unit = "player"; p.debuff = false; p.mine = false
	p.unitDrop = UI.Dropdown(add, 120, function()
		local t = {}
		for _, k in ipairs(UNIT_ORDER) do t[#t + 1] = { value = k, text = L(UNITS[k]) } end
		return t
	end, function() return p.unit end, function(v) p.unit = v end)
	p.unitDrop:SetPoint("LEFT", p.edit, "RIGHT", 8, 0)
	p.typeDrop = UI.Dropdown(add, 120, function()
		return { { value = false, text = L("Beneficio") }, { value = true, text = L("Perjuicio") } }
	end, function() return p.debuff end, function(v) p.debuff = v end)
	p.typeDrop:SetPoint("LEFT", p.unitDrop, "RIGHT", 8, 0)
	p.mineCheck = UI.Check(add, L("Sólo las mías"), function() return p.mine end, function(v) p.mine = v end, L("Sólo cuenta si la puso tu personaje."))
	p.mineCheck:SetPoint("LEFT", p.typeDrop, "RIGHT", 10, 0)
	p.doAdd = function()
		local ok, err = RW.AddAura(p.edit:GetText(), p.unit, p.debuff, p.mine)
		if ok then p.edit:SetText(""); p.msg:SetText(""); RW.RefreshAuraConfig(p) else p.msg:SetText("|cffff6060" .. err .. "|r") end
	end
	local addBtn = UI.Button(add, L("Agregar"), 100, 22, p.doAdd)
	addBtn:SetPoint("TOPLEFT", p.edit, "BOTTOMLEFT", 0, -8)
	p.msg = UI.Text(add, "GameFontHighlightSmall", "")
	p.msg:SetPoint("LEFT", addBtn, "RIGHT", 10, 0)

	local opts = Card(p, L("Opciones"), add, 62)
	local c1 = UI.Check(opts, L("Mostrar las que faltan (en gris)"), function() return AuraCfg().missing end, function(v) AuraCfg().missing = v; RW.AuraChanged() end)
	c1:SetPoint("TOPLEFT", 10, -30)
	local c2 = UI.Check(opts, L("Mostrar a quién se vigila debajo del ícono"), function() return AuraCfg().labels end, function(v) AuraCfg().labels = v; RW.AuraChanged() end)
	c2:SetPoint("LEFT", c1.label, "RIGHT", 30, 0)
	p.checks = { c1, c2, p.mineCheck }

	local sz = H.Trackers.SizeCard(p, opts, "auras", function() if auraFrame then auraFrame.dirty = true end end)
	local lc = Card(p, L("Auras vigiladas"), sz, 230)
	p.list = UI.List(lc, 24, function(row)
		row.icon = row:CreateTexture(nil, "ARTWORK"); row.icon:SetSize(20, 20); row.icon:SetPoint("LEFT", 4, 0)
		row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
		row.text = UI.Text(row, "GameFontHighlight", ""); row.text:SetPoint("LEFT", 30, 0); row.text:SetPoint("RIGHT", -150, 0)
		row.text:SetWordWrap(false)
		row.where = UI.Text(row, "GameFontHighlightSmall", ""); row.where:SetPoint("RIGHT", -34, 0); row.where:SetWidth(110)
		row.where:SetJustifyH("RIGHT")
		row.del = UI.IconButton(row, "Interface\\Buttons\\UI-StopButton", 14, function()
			if row.index then table.remove(AuraCfg().list, row.index); RW.AuraChanged(); RW.RefreshAuraConfig(p) end
		end, L("Quitar de la lista"))
		row.del:SetPoint("RIGHT", -8, 0)
	end, function(row, e)
		row.icon:SetTexture(e.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
		row.text:SetText((e.name or "?") .. (e.id and ("  |cff888888#" .. e.id .. "|r") or ""))
		row.where:SetText(L(UNITS[e.unit] or e.unit) .. " · " .. (e.debuff and L("Perjuicio") or L("Beneficio")) .. (e.mine and L(" · mías") or ""))
	end)
	p.list:SetPoint("TOPLEFT", 6, -28); p.list:SetPoint("BOTTOMRIGHT", -6, 6)
end

function RW.RefreshAuraConfig(p)
	if not p or not p.list then return end
	p.unitDrop:Refresh(); p.typeDrop:Refresh()
	for _, c in ipairs(p.checks) do c:Refresh() end
	p.list:SetItems(AuraCfg().list)
end

function RW.BuildPalaConfig(p)
	p.checks = {}
	local pa = Card(p, L("Auras de paladín"), nil, 92)
	RW.palaCheck = UI.Check(pa, L("Mostrar la ventana de auras de paladín"), function() return RW.palaFrame ~= nil and RW.palaFrame:IsShown() end,
		function(v) RW.ShowPala(v and true or false); if not v then RW.PalaCfg().closedByUser = true end end,
		L("Qué aura tiene puesta cada paladín, en rojo si dos tienen la misma. También con /gh paladin."))
	RW.palaCheck:SetPoint("TOPLEFT", 10, -30)
	local pa2 = UI.Check(pa, L("Abrirla sola en banda con dos paladines o más"), function() return RW.PalaCfg().auto end, function(v) RW.PalaCfg().auto = v end)
	pa2:SetPoint("TOPLEFT", 10, -54)
	p.checks[#p.checks + 1] = RW.palaCheck
	p.checks[#p.checks + 1] = pa2
	H.Trackers.SizeCard(p, pa, "pala", function() if RW.palaFrame then RW.palaFrame.dirty = true end end)
end

function RW.RefreshPalaConfig(p)
	if not p or not p.checks then return end
	for _, c in ipairs(p.checks) do c:Refresh() end
end

-------------------------------------------------------------------------------
-- Invocaciones: quién está lejos de la banda (otra zona o desconectado) y en qué
-- quedó su invocación (en camino, aceptada, rechazada).
-------------------------------------------------------------------------------
local SUMMON_TEXT = {
	[1] = "|cffffd100En camino|r",
	[2] = "|cff40ff40Aceptó|r",
	[3] = "|cffff6060Rechazó|r",
}

local function SummonCfg()
	H.db.trackers.summon = H.db.trackers.summon or {}
	local c = H.db.trackers.summon
	if c.auto == nil then c.auto = true end
	return c
end
RW.SummonCfg = SummonCfg

local function SummonStatus(unit)
	if not C_IncomingSummon or not C_IncomingSummon.IncomingSummonStatus then return 0 end
	local ok, s = pcall(C_IncomingSummon.IncomingSummonStatus, unit)
	return ok and tonumber(Plain(s)) or 0
end

-- Los que no están en tu zona: { name, class, zone, status, offline }
local function Away(out)
	wipe(out)
	if H.Trackers and H.Trackers.test then
		out[1] = { name = "Borak", class = "WARRIOR", zone = "Orgrimmar", status = 1 }
		out[2] = { name = "Fenn", class = "MAGE", zone = "Tanaris", status = 2 }
		out[3] = { name = "Joss", class = "ROGUE", zone = "Feralas", status = 0 }
		out[4] = { name = "Iria", class = "HUNTER", offline = true }
		return out
	end
	local myZone = Plain(GetRealZoneText and GetRealZoneText())
	if IsInRaid() then
		for i = 1, GetNumGroupMembers() do
			local name, _, _, _, _, class, zone, online = GetRaidRosterInfo(i)
			name, class, zone, online = Plain(name), Plain(class), Plain(zone), Plain(online)
			local unit = "raid" .. i
			if name and not Plain(UnitIsUnit(unit, "player")) then
				if online == false then
					out[#out + 1] = { name = H.FullName(name) or name, class = class, offline = true }
				elseif zone and myZone and zone ~= myZone then
					out[#out + 1] = { name = H.FullName(name) or name, class = class, zone = zone, status = SummonStatus(unit) }
				end
			end
		end
	elseif IsInGroup() then
		local myMap = C_Map and C_Map.GetBestMapForUnit and Plain(C_Map.GetBestMapForUnit("player"))
		for i = 1, 4 do
			local unit = "party" .. i
			if UnitExists(unit) then
				local _, class = UnitClass(unit)
				local name = H.UnitFullName(unit)
				if Plain(UnitIsConnected(unit)) == false then
					out[#out + 1] = { name = name, class = Plain(class), offline = true }
				else
					local map = C_Map and C_Map.GetBestMapForUnit and Plain(C_Map.GetBestMapForUnit(unit))
					if map and myMap and map ~= myMap then
						local info = C_Map.GetMapInfo and C_Map.GetMapInfo(map)
						out[#out + 1] = { name = name, class = Plain(class), zone = info and Plain(info.name) or "?", status = SummonStatus(unit) }
					end
				end
			end
		end
	end
	table.sort(out, function(a, b)
		if (a.offline or false) ~= (b.offline or false) then return not a.offline end
		return (a.name or "") < (b.name or "")
	end)
	return out
end
RW.Away = Away

function RW.AnnounceAway()
	local list = Away({})
	if #list == 0 then H.Print(L("Están todos en la zona.")); return end
	local names = {}
	for i, p in ipairs(list) do names[i] = H.Short(p.name) .. (p.offline and L(" (desc.)") or "") end
	local ch = IsInRaid() and "RAID" or "PARTY"
	H.SendChat(L("[GuildHub] Faltan venir: ") .. table.concat(names, ", "), ch)
end

function RW.ShowSummons(show)
	if not RW.summonFrame then
		local f = H.Trackers.MakeWindow("summon", L("Invocaciones"), 240, 150)
		f.data = {}
		f.list = UI.List(f, 18, function(row)
			row.name = UI.Text(row, "GameFontHighlightSmall", ""); row.name:SetPoint("LEFT", 4, 0); row.name:SetWidth(90); row.name:SetWordWrap(false)
			row.zone = UI.Text(row, "GameFontDisableSmall", ""); row.zone:SetPoint("LEFT", 96, 0); row.zone:SetPoint("RIGHT", -70, 0); row.zone:SetWordWrap(false)
			row.state = UI.Text(row, "GameFontHighlightSmall", "", "RIGHT"); row.state:SetPoint("RIGHT", -4, 0); row.state:SetWidth(66)
		end, function(row, p)
			row.name:SetText(H.ColorName(p.name, p.class))
			row.zone:SetText(p.offline and L("Desconectado") or (p.zone or ""))
			row.state:SetText(p.offline and "" or (SUMMON_TEXT[p.status] and L(SUMMON_TEXT[p.status]) or "|cff888888—|r"))
		end)
		f.list:SetPoint("TOPLEFT", 4, -20); f.list:SetPoint("BOTTOMRIGHT", -4, 30)
		f.empty = UI.Text(f, "GameFontDisableSmall", L("Están todos en la zona."), "CENTER")
		f.empty:SetPoint("CENTER", 0, 6)
		f.ann = UI.Button(f, L("Anunciar"), 80, 18, RW.AnnounceAway, L("Dice en el chat del grupo quiénes faltan venir."))
		f.ann:SetPoint("BOTTOMLEFT", 6, 8)
		f.count = UI.Text(f, "GameFontDisableSmall", ""); f.count:SetPoint("LEFT", f.ann, "RIGHT", 8, 0)
		local acc = 2
		f:SetScript("OnUpdate", function(self, e)
			acc = acc + e
			if acc < 1 then return end
			acc = 0
			Away(self.data)
			self.list:SetItems(self.data)
			self.empty:SetShown(#self.data == 0)
			self.count:SetText(#self.data > 0 and (L("%d lejos")):format(#self.data) or "")
		end)
		RW.summonFrame = f
	end
	if show == nil then show = not RW.summonFrame:IsShown() end
	SummonCfg().shown = show
	RW.summonFrame:SetShown(show)
end

-- Al entrar a una banda, si falta gente, se abre sola (una vez por entrada)
H:On("PLAYER_ENTERING_WORLD", function()
	C_Timer.After(8, function()
		local _, itype = IsInInstance()
		if Plain(itype) ~= "raid" or not IsInRaid() or not SummonCfg().auto then return end
		if #Away({}) > 0 then RW.ShowSummons(true) end
	end)
end)

-------------------------------------------------------------------------------
-- Piedras de alma: qué brujo le pone piedra a quién. Fuera de combate se ve si el
-- elegido la tiene (y cuánto le queda) y si la piedra del brujo está lista.
-------------------------------------------------------------------------------
local function SSCfg()
	H.db.trackers.ss = H.db.trackers.ss or {}
	local c = H.db.trackers.ss
	c.assign = c.assign or {}
	return c
end
RW.SSCfg = SSCfg

local SS_NAME
local function SoulstoneName()
	if not SS_NAME then
		SS_NAME = C_Spell and C_Spell.GetSpellName and Plain(C_Spell.GetSpellName(20707)) or "Soulstone Resurrection"
	end
	return SS_NAME
end

local function UnitByName(name)
	for _, u in ipairs(GroupUnits()) do
		if H.UnitFullName(u) == name then return u end
	end
end

-- Brujos del grupo
function RW.Warlocks()
	local out = {}
	if H.Trackers and H.Trackers.test then return { "Gala" } end
	for _, u in ipairs(GroupUnits()) do
		local _, class = UnitClass(u)
		if Plain(class) == "WARLOCK" then out[#out + 1] = H.UnitFullName(u) end
	end
	table.sort(out)
	return out
end

-- Candidatos a recibir piedra: sanadores primero (por rol del chequeo o clase), después el resto
function RW.SSCandidates()
	local heal, rest = {}, {}
	for _, u in ipairs(GroupUnits()) do
		local name = H.UnitFullName(u)
		local _, class = UnitClass(u)
		class = Plain(class)
		local role = Plain(UnitGroupRolesAssigned(u))
		if name then
			local isHeal = role == "HEALER" or (role ~= "TANK" and role ~= "DAMAGER" and (class == "PRIEST" or class == "PALADIN" or class == "DRUID" or class == "SHAMAN"))
			table.insert(isHeal and heal or rest, { name = name, class = class, healer = isHeal })
		end
	end
	table.sort(heal, function(a, b) return a.name < b.name end)
	table.sort(rest, function(a, b) return a.name < b.name end)
	for _, p in ipairs(rest) do heal[#heal + 1] = p end
	return heal
end

-- Reparto automático: cada brujo a un sanador distinto que todavía no tenga piedra asignada
function RW.SSAuto()
	local assign = SSCfg().assign
	local taken = {}
	for _, t in pairs(assign) do taken[t] = true end
	local cands = RW.SSCandidates()
	for _, w in ipairs(RW.Warlocks()) do
		if not assign[w] then
			for _, c in ipairs(cands) do
				if c.healer and not taken[c.name] and c.name ~= w then assign[w] = c.name; taken[c.name] = true; break end
			end
		end
	end
	if RW.ssFrame then RW.ssFrame.dirty = true end
end

-- Estado de una asignación: tiene piedra (segundos que le quedan) y si el brujo la tiene lista
local ssSeen = {}   -- [objetivo] = { exp = GetTime, by = brujo }
local function ScanStones()
	if H.AurasSecret() or not C_UnitAuras or not C_UnitAuras.GetAuraDataBySpellName then return end
	local name = SoulstoneName()
	for _, u in ipairs(GroupUnits()) do
		local who = H.UnitFullName(u)
		if who then
			local ok, a = pcall(C_UnitAuras.GetAuraDataBySpellName, u, name, "HELPFUL")
			if ok and a then
				local exp = Plain(a.expirationTime)
				local src = Plain(a.sourceUnit)
				ssSeen[who] = { exp = type(exp) == "number" and exp or nil, by = src and H.UnitFullName(src) or nil }
			else
				ssSeen[who] = nil
			end
		end
	end
end

local function SSRows(out)
	wipe(out)
	local assign = SSCfg().assign
	local test = H.Trackers and H.Trackers.test
	local now = GetTime()
	if test then
		out[1] = { warlock = "Gala", target = "Cira", has = true, left = 1260, ready = 0 }
		return out
	end
	local cds = H.Trackers and H.Trackers.cds or {}
	for _, w in ipairs(RW.Warlocks()) do
		local t = assign[w]
		local seen = t and ssSeen[t]
		local ready = cds[w] and cds[w].soulstone
		out[#out + 1] = {
			warlock = w, target = t,
			has = seen ~= nil, left = seen and seen.exp and math.max(0, seen.exp - now) or nil,
			ready = ready and math.max(0, ready - H.Now()) or nil,
			present = t and UnitByName(t) ~= nil,
		}
	end
	return out
end

local function ClassOf(name)
	local u = UnitByName(name)
	if u then local _, c = UnitClass(u); return Plain(c) end
	local test = H.Trackers and H.Trackers.TEST
	for _, p in ipairs(test or {}) do if p.name == name then return p.class end end
end

function RW.AnnounceSS()
	local parts = {}
	for w, t in pairs(SSCfg().assign) do
		if UnitByName(w) then parts[#parts + 1] = H.Short(w) .. " > " .. H.Short(t) end
	end
	if #parts == 0 then H.Print(L("No hay piedras asignadas a brujos del grupo.")); return end
	table.sort(parts)
	H.SendChat(L("[GuildHub] Piedras de alma: ") .. table.concat(parts, " · "), IsInRaid() and "RAID" or "PARTY")
	-- y a los brujos con GuildHub
	local ch = GroupChannel()
	if ch and not H.MessagingLocked() then Comm:Send("SSA", SSCfg().assign, ch) end
end

Comm:Register("SSA", function(sender, data)
	if type(data) ~= "table" then return end
	local t = data[H.Me()]
	if type(t) == "string" then
		H.Print((L("%s te asignó la piedra de alma para |cffffffff%s|r.")):format(H.Short(sender), H.Short(t)))
		SSCfg().assign[H.Me()] = t
		if RW.ssFrame then RW.ssFrame.dirty = true end
	end
end)

function RW.ShowSS(show)
	if not RW.ssFrame then
		local f = H.Trackers.MakeWindow("ss", L("Piedras de alma"), 250, 110)
		f.data = {}
		f.list = UI.List(f, 18, function(row)
			row.text = UI.Text(row, "GameFontHighlightSmall", ""); row.text:SetPoint("LEFT", 4, 0); row.text:SetPoint("RIGHT", -84, 0); row.text:SetWordWrap(false)
			row.state = UI.Text(row, "GameFontHighlightSmall", "", "RIGHT"); row.state:SetPoint("RIGHT", -4, 0); row.state:SetWidth(80)
		end, function(row, r)
			local tgt = r.target and H.ColorName(r.target, ClassOf(r.target)) or "|cff888888" .. L("sin asignar") .. "|r"
			row.text:SetText(H.ColorName(r.warlock, "WARLOCK") .. "  >  " .. tgt)
			local s
			if not r.target then s = ""
			elseif r.has then s = "|cff40ff40" .. (r.left and (r.left >= 60 and ("%d min"):format(r.left / 60) or ("%d s"):format(r.left)) or L("Tiene")) .. "|r"
			elseif r.ready and r.ready > 0 then s = ("|cffffd100%d:%02d|r"):format(r.ready / 60, r.ready % 60)
			else s = "|cffff6060" .. L("Falta") .. "|r" end
			row.state:SetText(s)
		end)
		f.list:SetPoint("TOPLEFT", 4, -20); f.list:SetPoint("BOTTOMRIGHT", -4, 14)
		f.empty = UI.Text(f, "GameFontDisableSmall", L("Sin brujos en el grupo."), "CENTER")
		f.empty:SetPoint("CENTER")
		local gear = UI.IconButton(f, "Interface\\Buttons\\UI-OptionsButton", 12, function() RW.OpenConfig("ss") end, L("Asignar piedras"))
		gear:SetPoint("RIGHT", f.closeBtn, "LEFT", -4, 0)
		local acc = 2
		f:SetScript("OnUpdate", function(self, e)
			acc = acc + e
			if acc < 1 and not self.dirty then return end
			acc, self.dirty = 0, false
			ScanStones()
			SSRows(self.data)
			self.list:SetItems(self.data)
			self.empty:SetShown(#self.data == 0)
		end)
		RW.ssFrame = f
	end
	if show == nil then show = not RW.ssFrame:IsShown() end
	SSCfg().shown = show
	RW.ssFrame:SetShown(show)
end

-- En el chequeo de listos: aviso local si a alguien asignado le falta la piedra
H:On("READY_CHECK", function()
	ScanStones()
	local miss = {}
	for w, t in pairs(SSCfg().assign) do
		if UnitByName(w) and UnitByName(t) and not ssSeen[t] then miss[#miss + 1] = H.Short(t) .. " (" .. H.Short(w) .. ")" end
	end
	if #miss > 0 then H.Print(L("Les falta la piedra de alma: ") .. table.concat(miss, ", ")) end
end)

H:On("GH_READY", function()
	if SummonCfg().shown then RW.ShowSummons(true) end
	if SSCfg().shown then RW.ShowSS(true) end
end)

H:On("GH_TOGGLE_TRACKER", function(which)
	if which == "summon" then RW.ShowSummons() elseif which == "ss" then RW.ShowSS() end
end)

-- Configuración de piedras: una fila por brujo con el elegido (va en la pestaña Cooldowns)
function RW.BuildSSConfig(card)
	card.rows = {}
	local function Items()
		local t = { { value = "", text = L("Sin asignar") } }
		for _, c in ipairs(RW.SSCandidates()) do
			t[#t + 1] = { value = c.name, text = H.ColorName(c.name, c.class) .. (c.healer and L(" · sanador") or "") }
		end
		return t
	end
	for i = 1, 6 do
		local row = CreateFrame("Frame", nil, card)
		row:SetSize(420, 24)
		row:SetPoint("TOPLEFT", 12, -30 - (i - 1) * 26)
		row.name = UI.Text(row, "GameFontHighlight", ""); row.name:SetPoint("LEFT"); row.name:SetWidth(150); row.name:SetWordWrap(false)
		row.drop = UI.Dropdown(row, 220, Items, function() return row.w and SSCfg().assign[row.w] or "" end, function(v)
			if row.w then SSCfg().assign[row.w] = (v ~= "" and v) or nil end
			if RW.ssFrame then RW.ssFrame.dirty = true end
		end)
		row.drop:SetPoint("LEFT", 156, 0)
		card.rows[i] = row
	end
	card.none = UI.Text(card, "GameFontDisableSmall", L("No hay brujos en el grupo."))
	card.none:SetPoint("TOPLEFT", 12, -34)
end

function RW.RefreshSSConfig(card)
	if not card or not card.rows then return end
	local ws = RW.Warlocks()
	for i, row in ipairs(card.rows) do
		row.w = ws[i]
		row:SetShown(ws[i] ~= nil)
		if ws[i] then row.name:SetText(H.ColorName(ws[i], "WARLOCK")); row.drop:Refresh() end
	end
	card.none:SetShown(#ws == 0)
end

-- Para la ventana de cooldowns: a quién tiene la piedra de ese brujo (vista en las auras) o, si
-- no se ve ninguna, a quién se la asignaron. Devuelve nombre, la tiene, segundos que le quedan.
local lastScan = 0
function RW.StoneFor(warlock)
	if GetTime() - lastScan > 8 and not H.CombatRestricted() then lastScan = GetTime(); ScanStones() end
	local now = GetTime()
	for who, s in pairs(ssSeen) do
		if s.by == warlock then return who, true, s.exp and math.max(0, s.exp - now) or nil end
	end
	local t = SSCfg().assign[warlock]
	if t then return t, ssSeen[t] ~= nil, nil end
	if H.Trackers and H.Trackers.test and warlock == "Gala" then return "Cira", true, 1260 end
end

-------------------------------------------------------------------------------
-- Auras de paladín: qué aura tiene puesta cada paladín, para que no haya dos iguales.
--   · Los paladines con GuildHub avisan su aura al cambiarla (exacto, también en combate).
--   · De los demás se ve cuando la cambian (el lanzamiento) y, fuera de combate, en sus beneficios.
--   · Si un paladín tiene encima la misma aura puesta por otro, es que la repiten: la de menor
--     rango queda tapada por la del otro.
-------------------------------------------------------------------------------
local PALA_AURAS = {
	{ key = "devo", id = 465,   label = "Devoción",              en = "Devotion Aura" },
	{ key = "ret",  id = 7294,  label = "Retribución",           en = "Retribution Aura" },
	{ key = "conc", id = 19746, label = "Concentración",         en = "Concentration Aura" },
	{ key = "shad", id = 19876, label = "Resistencia a las Sombras", en = "Shadow Resistance Aura" },
	{ key = "frost", id = 19888, label = "Resistencia a la Escarcha", en = "Frost Resistance Aura" },
	{ key = "fire", id = 19891, label = "Resistencia al Fuego",  en = "Fire Resistance Aura" },
	{ key = "sanct", id = 20218, label = "Santidad",             en = "Sanctity Aura" },
	{ key = "crus", id = 32223, label = "Cruzado",               en = "Crusader Aura" },
}
H.LT(PALA_AURAS)
local PA_BY_KEY, PA_BY_NAME = {}, {}
local function ResolvePala()
	if next(PA_BY_NAME) then return end
	for _, a in ipairs(PALA_AURAS) do
		PA_BY_KEY[a.key] = a
		local n = C_Spell and C_Spell.GetSpellName and Plain(C_Spell.GetSpellName(a.id))
		a.name = n or a.en
		PA_BY_NAME[a.name] = a
		PA_BY_NAME[a.en] = a
		a.icon = C_Spell and C_Spell.GetSpellTexture and Plain(C_Spell.GetSpellTexture(a.id)) or "Interface\\Icons\\Spell_Holy_DevotionAura"
	end
end

local function PalaCfg()
	H.db.trackers.pala = H.db.trackers.pala or {}
	local c = H.db.trackers.pala
	if c.auto == nil then c.auto = true end
	return c
end
RW.PalaCfg = PalaCfg

RW.palaAura = {}       -- [nombre] = { key, src = "comm" | "cast" | "buff", at, by = otro paladín si la repite }

local function SetPala(name, key, src)
	local cur = RW.palaAura[name]
	-- lo que avisa el propio paladín manda sobre lo deducido
	if cur and cur.src == "comm" and src ~= "comm" and GetTime() - cur.at < 600 then return end
	RW.palaAura[name] = key and { key = key, src = src, at = GetTime() } or nil
	if RW.palaFrame then RW.palaFrame.dirty = true end
end

-- Mi aura: la forma activa (las auras del paladín son «formas» en la barra)
local function MyAura()
	ResolvePala()
	if not GetNumShapeshiftForms then return nil end
	for i = 1, GetNumShapeshiftForms() do
		local _, active, _, spellID = GetShapeshiftFormInfo(i)
		if Plain(active) then
			local n = C_Spell and C_Spell.GetSpellName and Plain(C_Spell.GetSpellName(Plain(spellID) or 0))
			local a = n and PA_BY_NAME[n]
			if a then return a.key end
		end
	end
end

local lastSent
local function SendMine(force)
	local _, class = UnitClass("player")
	if Plain(class) ~= "PALADIN" then return end
	local key = MyAura()
	SetPala(H.Me(), key, "comm")
	local ch = GroupChannel()
	if not ch or H.MessagingLocked() then return end
	if key == lastSent and not force then return end
	lastSent = key
	Comm:Send("PAU", { k = key or "" }, ch, nil, "HIGH")
end
H:On("UPDATE_SHAPESHIFT_FORM", function() C_Timer.After(0.2, function() SendMine() end) end)
H:On("GROUP_JOINED", function() C_Timer.After(4, function() SendMine(true) end) end)
Comm:Register("PAU", function(sender, data)
	if type(data) ~= "table" then return end
	ResolvePala()
	local k = data.k
	SetPala(sender, (type(k) == "string" and PA_BY_KEY[k]) and k or nil, "comm")
	if data.ask then SendMine(true) end
end)

-- Cambios de aura que se ven
H:On("UNIT_SPELLCAST_SUCCEEDED", function(unit, _, spellID)
	if not (RW.palaFrame and RW.palaFrame:IsShown()) then return end   -- sólo con la ventana abierta
	unit, spellID = Plain(unit), Plain(spellID)
	if not unit or not spellID or unit == "player" or not (H.Trackers.GROUP_UNIT and H.Trackers.GROUP_UNIT[unit]) then return end
	ResolvePala()
	local n = CastName(spellID)
	local a = n and PA_BY_NAME[n]
	if not a then return end
	local who = H.UnitFullName(unit)
	if who and who ~= H.Me() then SetPala(who, a.key, "cast") end
end)

local function Paladins()
	local out = {}
	if H.Trackers and H.Trackers.test then
		out[1] = { name = "Dorn", class = "PALADIN" }
		out[2] = { name = "Kael", class = "PALADIN" }
		out[3] = { name = "Lior", class = "PALADIN" }
		return out
	end
	for _, u in ipairs(GroupUnits()) do
		local _, c = UnitClass(u)
		if Plain(c) == "PALADIN" then out[#out + 1] = { name = H.UnitFullName(u), unit = u, class = "PALADIN" } end
	end
	table.sort(out, function(a, b) return (a.name or "") < (b.name or "") end)
	return out
end
RW.Paladins = Paladins

-- Fuera de combate: en los beneficios de cada paladín, un aura puesta por él mismo; si tiene
-- encima la misma puesta por otro paladín, se anota que la repiten.
local function ScanPala()
	if H.AurasSecret() or not C_UnitAuras or not C_UnitAuras.GetAuraDataByIndex then return end
	ResolvePala()
	for _, p in ipairs(Paladins()) do
		if p.unit and p.name then
			local own, other, otherBy
			for i = 1, 40 do
				local ok, a = pcall(C_UnitAuras.GetAuraDataByIndex, p.unit, i, "HELPFUL")
				if not ok or not a then break end
				local pa = PA_BY_NAME[Plain(a.name) or ""]
				if pa then
					local src = Plain(a.sourceUnit)
					local by = src and H.UnitFullName(src)
					if by == p.name then own = pa.key elseif by then other, otherBy = pa.key, by end
				end
			end
			local cur = RW.palaAura[p.name]
			if own then SetPala(p.name, own, "buff")
			elseif other and cur and cur.key == other then cur.by = otherBy end
		end
	end
end

local function PalaRows(out)
	wipe(out)
	if H.Trackers and H.Trackers.test then
		ResolvePala()
		out[1] = { name = "Dorn", key = "devo" }
		out[2] = { name = "Kael", key = "devo" }
		out[3] = { name = "Lior", key = "conc" }
	else
		for _, p in ipairs(Paladins()) do
			local s = RW.palaAura[p.name]
			out[#out + 1] = { name = p.name, key = s and s.key, by = s and s.by, src = s and s.src }
		end
	end
	local count = {}
	for _, r in ipairs(out) do if r.key then count[r.key] = (count[r.key] or 0) + 1 end end
	for _, r in ipairs(out) do r.dup = r.key and count[r.key] > 1 end
	return out
end

function RW.AnnouncePala()
	local rows = PalaRows({})
	if #rows == 0 then H.Print(L("No hay paladines en el grupo.")) return end
	local parts, dups = {}, {}
	for _, r in ipairs(rows) do
		local a = r.key and PA_BY_KEY[r.key]
		parts[#parts + 1] = H.Short(r.name) .. ": " .. (a and a.label or "?")
		if r.dup then dups[a.label] = true end
	end
	local ch = GroupChannel()
	if not ch then return end
	H.SendChat(L("[GuildHub] Auras: ") .. table.concat(parts, " · "), ch)
	local d = {}
	for k in pairs(dups) do d[#d + 1] = k end
	if #d > 0 then H.SendChat(L("[GuildHub] Aura repetida: ") .. table.concat(d, ", "), ch) end
end

local function PalaTooltip(self)
	local r = self.row
	if not r then return end
	local a = r.key and PA_BY_KEY[r.key]
	GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
	if a then GameTooltip:SetSpellByID(a.id) else GameTooltip:SetText(L("Aura desconocida"), 1, 1, 1) end
	if r.dup then GameTooltip:AddLine(L("Otro paladín tiene la misma aura: conviene cambiar una."), 1, 0.4, 0.4, true) end
	if r.by then GameTooltip:AddLine((L("Tiene encima la de %s.")):format(H.Short(r.by)), 1, 0.6, 0.3) end
	local src = ({ comm = L("La avisa su GuildHub."), cast = L("Se lo vio ponérsela."), buff = L("Se ve en sus beneficios.") })[r.src or ""]
	if src then GameTooltip:AddLine(src, 0.6, 0.6, 0.6) end
	if not a then GameTooltip:AddLine(L("No tiene GuildHub y no se lo vio cambiarla. Fuera de combate se ve en sus beneficios."), 0.6, 0.6, 0.6, true) end
	GameTooltip:Show()
end

function RW.ShowPala(show)
	if not RW.palaFrame then
		local f = H.Trackers.MakeWindow("pala", L("Auras de paladín"), 230, 110)
		f.data = {}
		f.list = UI.List(f, 20, function(row)
			row.icon = row:CreateTexture(nil, "ARTWORK"); row.icon:SetSize(18, 18); row.icon:SetPoint("LEFT", 2, 0)
			row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
			row.name = UI.Text(row, "GameFontHighlightSmall", ""); row.name:SetPoint("LEFT", 24, 0); row.name:SetWidth(90); row.name:SetWordWrap(false)
			row.aura = UI.Text(row, "GameFontHighlightSmall", ""); row.aura:SetPoint("LEFT", 116, 0); row.aura:SetPoint("RIGHT", -2, 0); row.aura:SetWordWrap(false)
			row.warn = row:CreateTexture(nil, "BACKGROUND"); row.warn:SetAllPoints(); row.warn:SetColorTexture(1, 0.15, 0.1, 0.18)
			row:SetScript("OnEnter", PalaTooltip)
			row:SetScript("OnLeave", function() GameTooltip:Hide() end)
		end, function(row, r)
			row.row = r
			local a = r.key and PA_BY_KEY[r.key]
			local sz = f.sz
			if sz and row.szKey ~= sz.key then
				row.szKey = sz.key
				row.icon:SetSize(sz.icon, sz.icon)
				row.name:SetFontObject(sz.font); row.aura:SetFontObject(sz.font)
				row.name:SetPoint("LEFT", sz.icon + 6, 0); row.name:SetWidth(sz.nameW)
				row.aura:SetPoint("LEFT", sz.icon + 8 + sz.nameW, 0)
			end
			row.icon:SetTexture(a and a.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
			row.icon:SetDesaturated(not a)
			row.name:SetText(H.ColorName(r.name, "PALADIN"))
			row.aura:SetText(a and ((r.dup and "|cffff6060" or "|cffffffff") .. a.label .. "|r") or "|cff888888?|r")
			row.warn:SetShown(r.dup == true)
		end)
		f.list:SetPoint("TOPLEFT", 4, -20); f.list:SetPoint("BOTTOMRIGHT", -4, 26)
		f.empty = UI.Text(f, "GameFontDisableSmall", L("No hay paladines en el grupo."), "CENTER"); f.empty:SetPoint("CENTER", 0, 4)
		f.status = UI.Text(f, "GameFontDisableSmall", ""); f.status:SetPoint("BOTTOMLEFT", 6, 8); f.status:SetPoint("RIGHT", -70, 0)
		f.status:SetJustifyH("LEFT"); f.status:SetWordWrap(false)
		f.ann = UI.Button(f, L("Anunciar"), 62, 18, RW.AnnouncePala, L("Dice en el chat del grupo qué aura tiene cada paladín y si hay alguna repetida."))
		f.ann:SetPoint("BOTTOMRIGHT", -6, 5)
		local gear = UI.IconButton(f, "Interface\\Buttons\\UI-OptionsButton", 12, function() RW.OpenConfig("pala") end, L("Opciones"))
		gear:SetPoint("RIGHT", f.closeBtn, "LEFT", -4, 0)
		local acc, scanAcc = 1, 15
		f:SetScript("OnUpdate", function(self, e)
			acc, scanAcc = acc + e, scanAcc + e
			if acc < 0.5 and not self.dirty then return end
			acc, self.dirty = 0, false
			if scanAcc >= 5 then scanAcc = 0; ScanPala() end
			PalaRows(self.data)
			local iconSz, fontSz = H.Trackers.Size("pala")
			local key = (iconSz or 0) .. ":" .. (fontSz or 0)
			if not self.sz or self.sz.key ~= key then
				local ic = iconSz or 18
				self.sz = { key = key, icon = ic, font = UI.SizedFont("GameFontHighlightSmall", fontSz), nameW = fontSz and math.floor(90 * fontSz / 10) or 90 }
				self.list:SetRowHeight(math.max(ic + 2, (fontSz or 10) + 8))
			end
			self.list:SetItems(self.data)
			self.empty:SetShown(#self.data == 0)
			local dups = {}
			for _, r in ipairs(self.data) do if r.dup then dups[PA_BY_KEY[r.key].label] = true end end
			local d = {}
			for k in pairs(dups) do d[#d + 1] = k end
			self.status:SetText(#d > 0 and ("|cffff6060" .. L("Repetida: ") .. table.concat(d, ", ") .. "|r") or (#self.data > 0 and L("|cff40ff40Sin auras repetidas|r") or ""))
		end)
		f:HookScript("OnShow", function()
			-- pedir a los paladines con GuildHub su aura
			local ch = GroupChannel()
			if ch and not H.MessagingLocked() then Comm:Send("PAU", { k = MyAura() or "", ask = true }, ch) end
		end)
		RW.palaFrame = f
	end
	if show == nil then show = not RW.palaFrame:IsShown() end
	PalaCfg().shown = show
	RW.palaFrame:SetShown(show)
	if RW.palaCheck then RW.palaCheck:Refresh() end
end

-- Se abre sola en banda si hay dos paladines o más (y se cierra si quedan menos)
local palaDeb = H.Debounce(3, function()
	local c = PalaCfg()
	if not c.auto or H.CombatRestricted() then return end
	local n = #Paladins()
	if IsInRaid() and n >= 2 and not c.shown and not c.closedByUser then RW.ShowPala(true) end
end)
H:On("GROUP_ROSTER_UPDATE", palaDeb)
H:On("GROUP_LEFT", function() PalaCfg().closedByUser = nil end)
H:On("GH_READY", function() if PalaCfg().shown then RW.ShowPala(true) end end)
H:On("GH_TOGGLE_TRACKER", function(which) if which == "pala" then RW.ShowPala() end end)
