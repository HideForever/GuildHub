-- GuildHub :: seguimiento de cooldowns de banda y control de beneficios
--
-- Cooldowns (sin registro de combate, que el cliente bloquea):
--   1) lanzamientos visibles de miembros del grupo (UNIT_SPELLCAST_SUCCEEDED),
--      cuando el cliente no oculta el hechizo;
--   2) cada usuario del addon difunde sus propios lanzamientos y, fuera de
--      combate, el estado real de sus cooldowns (incluye talentos conocidos).
-- Beneficios: lectura de auras fuera de combate (en combate son secretas):
--   se congela la última foto hasta salir de combate.
local _, H = ...
local L = H.L
local UI = H.UI
local D = H.Data
local Plain = H.Plain
local Comm = H.Comm

local Tr = {}
H.Trackers = Tr
Tr.cds = {}            -- [name] = { [key] = readyServerTime }
local cds = Tr.cds

local function GroupChannel()
	if IsInRaid() then return "RAID" end
	if IsInGroup() then return "PARTY" end
end

-- name -> unit del grupo actual
local unitOf = {}
local function RebuildUnits()
	wipe(unitOf)
	if IsInRaid() then
		for i = 1, GetNumGroupMembers() do
			local n = H.UnitFullName("raid" .. i)
			if n then unitOf[n] = "raid" .. i end
		end
	else
		local me = H.Me()
		if me then unitOf[me] = "player" end
		for i = 1, 4 do
			local n = UnitExists("party" .. i) and H.UnitFullName("party" .. i)
			if n then unitOf[n] = "party" .. i end
		end
	end
end
H:On("GROUP_ROSTER_UPDATE", H.Debounce(0.5, RebuildUnits))
H:On("PLAYER_ENTERING_WORLD", RebuildUnits)

local function SetCD(name, key, ready)
	local t = cds[name]
	if not t then t = {}; cds[name] = t end
	t[key] = ready
	if Tr.cdFrame and Tr.cdFrame:IsShown() then Tr.cdFrame.dirty = true end
end

-------------------------------------------------------------------------------
-- Detección de lanzamientos
-------------------------------------------------------------------------------
H:On("UNIT_SPELLCAST_SUCCEEDED", function(unit, _, spellID)
	unit = Plain(unit)
	if not unit or not (unit == "player" or unit:find("^raid%d") or unit:find("^party%d")) then return end
	local cd = D.CooldownFromSpell(spellID)
	if not cd then return end
	local name = H.UnitFullName(unit)
	if not name then return end
	local ready = H.Now() + cd.cd
	SetCD(name, cd.key, ready)
	if unit == "player" then
		local ch = GroupChannel()
		if ch then Comm:Send("CD", { k = cd.key, r = ready }, ch, nil, "HIGH") end
	end
end)

Comm:Register("CD", function(sender, data)
	if type(data) ~= "table" or not D.CD_BY_KEY or not D.CD_BY_KEY[data.k] or type(data.r) ~= "number" then return end
	SetCD(sender, data.k, data.r)
end)

Comm:Register("CDS", function(sender, data)
	if type(data) ~= "table" or not D.CD_BY_KEY then return end
	for key, ready in pairs(data) do
		if D.CD_BY_KEY[key] and type(ready) == "number" then SetCD(sender, key, ready) end
	end
end)

-- Estado real de mis cooldowns (fuera de combate los valores no son secretos)
function Tr.Knows(id)
	local f = IsPlayerSpell or (C_SpellBook and C_SpellBook.IsSpellKnown)
	if not f then return false end
	local ok, known = pcall(f, id)
	return ok and Plain(known) == true
end
local lastSig
local function MyCooldowns()
	if not D.COOLDOWNS or H.CombatRestricted() then return nil end
	local class = select(2, UnitClass("player"))
	local out, sig = {}, {}
	local nowGT, nowS = GetTime(), H.Now()
	for _, cd in ipairs(D.COOLDOWNS) do
		if cd.class == class and Tr.Knows(cd.id) then
			local ready = 0
			local ok, info = pcall(C_Spell.GetSpellCooldown, cd.id)
			if ok and type(info) == "table" then
				local start, dur = Plain(info.startTime), Plain(info.duration)
				if start and dur and dur > 1.5 then ready = nowS + math.floor(start + dur - nowGT + 0.5) end
			end
			out[cd.key] = ready
			sig[#sig + 1] = cd.key .. math.floor(ready / 10)
		end
	end
	return out, table.concat(sig, ",")
end

local lastBroadcast = 0
C_Timer.NewTicker(20, function()
	local ch = GroupChannel()
	if not ch or H.MessagingLocked() then return end
	local mine, sig = MyCooldowns()
	if not mine or not next(mine) then return end
	local me = H.Me()
	for k, v in pairs(mine) do SetCD(me, k, v) end
	if sig ~= lastSig or GetTime() - lastBroadcast > 180 then
		lastSig, lastBroadcast = sig, GetTime()
		Comm:Send("CDS", mine, ch)
	end
end)
H:On("GROUP_JOINED", function() lastSig = nil end)

-------------------------------------------------------------------------------
-- Ventana de cooldowns
-------------------------------------------------------------------------------
local function CooldownRows(out)
	wipe(out)
	local now = H.Now()
	for name, unit in pairs(unitOf) do
		local _, class = UnitClass(unit)
		class = Plain(class)
		local known = cds[name]
		for _, cd in ipairs(D.COOLDOWNS or {}) do
			if cd.class == class and not cd.selfOnly then
				local ready = known and known[cd.key]
				if ready or not cd.talent then
					local dead = Plain(UnitIsDeadOrGhost(unit))
					local online = Plain(UnitIsConnected(unit))
					out[#out + 1] = {
						name = name, class = class, cd = cd,
						left = ready and math.max(0, ready - now) or nil,
						dead = dead, offline = online == false,
					}
				end
			end
		end
	end
	table.sort(out, function(a, b)
		if a.cd.key ~= b.cd.key then return a.cd.key < b.cd.key end
		return (a.left or -1) < (b.left or -1)
	end)
	return out
end

local function FormatLeft(s)
	if s >= 60 then return ("%d:%02d"):format(math.floor(s / 60), s % 60) end
	return s .. "s"
end

local function MakeTrackerWindow(key, title, w, h)
	local db = H.db.trackers[key]
	local f = CreateFrame("Frame", "GuildHubTracker_" .. key, UIParent, "BackdropTemplate")
	f:SetSize(db.w or w, db.h or h)
	UI.Backdrop(f, 0.8, 0.2)
	f:SetFrameStrata("MEDIUM")
	f:SetClampedToScreen(true)
	f:SetMovable(true)
	f:SetResizable(true)
	if f.SetResizeBounds then f:SetResizeBounds(180, 100, 600, 800) end
	f:EnableMouse(true)
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", f.StartMoving)
	f:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		local p, _, rp, x, y = self:GetPoint(1)
		db.point = { p, rp, x, y }
	end)
	if db.point then f:SetPoint(db.point[1], UIParent, db.point[2], db.point[3], db.point[4]) else f:SetPoint("CENTER", 300, 0) end
	f.title = UI.Text(f, "GameFontNormalSmall", title)
	f.title:SetPoint("TOPLEFT", 6, -5)
	local close = UI.IconButton(f, "Interface\\Buttons\\UI-StopButton", 12, function() f:Hide(); db.shown = false end, L("Cerrar"))
	close:SetPoint("TOPRIGHT", -4, -4)
	local grip = CreateFrame("Button", nil, f)
	grip:SetSize(12, 12); grip:SetPoint("BOTTOMRIGHT", -1, 1)
	grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
	grip:SetScript("OnMouseDown", function() f:StartSizing("BOTTOMRIGHT") end)
	grip:SetScript("OnMouseUp", function()
		f:StopMovingOrSizing(); db.w, db.h = f:GetSize()
		if f.list then f.list:Refresh() end
	end)
	f:Hide()
	return f
end

function Tr.ShowCD(show)
	if not Tr.cdFrame then
		local f = MakeTrackerWindow("cd", L("Cooldowns de banda"), 240, 260)
		f.rowsData = {}
		f.list = UI.List(f, 18, function(row)
			row.icon = row:CreateTexture(nil, "ARTWORK"); row.icon:SetSize(16, 16); row.icon:SetPoint("LEFT", 2, 0)
			row.bar = row:CreateTexture(nil, "BACKGROUND", nil, 1); row.bar:SetTexture(UI.WHITE)
			row.bar:SetPoint("TOPLEFT", 20, -1); row.bar:SetPoint("BOTTOMLEFT", 20, 1)
			row.name = UI.Text(row, "GameFontHighlightSmall"); row.name:SetPoint("LEFT", 22, 0); row.name:SetWordWrap(false)
			row.state = UI.Text(row, "GameFontHighlightSmall", nil, "RIGHT"); row.state:SetPoint("RIGHT", -4, 0)
			row.name:SetPoint("RIGHT", row.state, "LEFT", -4, 0)
			row:SetScript("OnEnter", function(self)
				if not self.item then return end
				GameTooltip:SetOwner(self, "ANCHOR_LEFT")
				GameTooltip:SetText(self.item.cd.name or self.item.cd.en, 1, 1, 1)
				GameTooltip:AddLine((L("Enfriamiento base: %s · %s")):format(FormatLeft(self.item.cd.cd), D.CD_CAT_NAME[self.item.cd.cat] or ""), 0.8, 0.8, 0.8)
				if not self.item.left then GameTooltip:AddLine(L("Estado desconocido: no se lo vio usar y no tiene el addon."), 0.6, 0.6, 0.6, true) end
				GameTooltip:Show()
			end)
			row:SetScript("OnLeave", function() GameTooltip:Hide() end)
		end, function(row, it)
			row.icon:SetTexture(it.cd.icon)
			row.name:SetText(H.ColorName(it.name, it.class))
			local width = math.max(1, row:GetWidth() - 22)
			if it.offline then
				row.state:SetText(L("|cff666666desc.|r")); row.bar:Hide()
			elseif it.dead then
				row.state:SetText(L("|cffff4040muerto|r")); row.bar:Hide()
			elseif it.left == nil then
				row.state:SetText("|cff888888?|r"); row.bar:Hide()
			elseif it.left <= 0 then
				row.state:SetText(L("|cff40ff40Listo|r"))
				row.bar:SetWidth(width); row.bar:SetVertexColor(0.1, 0.5, 0.15, 0.35); row.bar:Show()
			else
				row.state:SetText(FormatLeft(it.left))
				row.bar:SetWidth(math.max(1, width * (1 - it.left / it.cd.cd)))
				row.bar:SetVertexColor(0.6, 0.35, 0.1, 0.35); row.bar:Show()
			end
		end)
		f.list:SetPoint("TOPLEFT", 4, -20); f.list:SetPoint("BOTTOMRIGHT", -4, 14)
		f.empty = UI.Text(f, "GameFontDisableSmall", L("Sin cooldowns de banda en el grupo."), "CENTER")
		f.empty:SetPoint("CENTER")
		local acc = 1
		f:SetScript("OnUpdate", function(self, e)
			acc = acc + e
			if acc < 0.5 and not self.dirty then return end
			acc, self.dirty = 0, false
			CooldownRows(self.rowsData)
			self.list:SetItems(self.rowsData)
			self.empty:SetShown(#self.rowsData == 0)
		end)
		Tr.cdFrame = f
	end
	if show == nil then show = not Tr.cdFrame:IsShown() end
	H.db.trackers.cd.shown = show
	Tr.cdFrame:SetShown(show)
	if show then RebuildUnits() end
end

-------------------------------------------------------------------------------
-- Control de beneficios
-------------------------------------------------------------------------------
Tr.buffSnapshot = { time = 0, rows = {}, frozen = false }

local function UnitBuffNames(unit, out)
	wipe(out)
	if not C_UnitAuras or not C_UnitAuras.GetAuraDataByIndex then return out end
	for i = 1, 40 do
		local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, unit, i, "HELPFUL")
		if not ok or not aura then break end
		local n = Plain(aura.name)
		if n then out[n] = true end
	end
	return out
end

local scratch = {}
function Tr.ScanBuffs()
	local snap = Tr.buffSnapshot
	if H.AurasSecret() then snap.frozen = true return snap end
	snap.frozen = false
	RebuildUnits()
	local classesPresent = {}
	for _, unit in pairs(unitOf) do
		local _, c = UnitClass(unit); c = Plain(c)
		if c then classesPresent[c] = true end
	end
	local rows = {}
	for _, b in ipairs(D.BUFFS) do
		if b.names and (b.consumable or (b.class and classesPresent[b.class])) then
			rows[#rows + 1] = { buff = b, missing = {}, have = 0, total = 0 }
		end
	end
	for name, unit in pairs(unitOf) do
		if Plain(UnitIsConnected(unit)) ~= false and not Plain(UnitIsDeadOrGhost(unit)) then
			local _, class = UnitClass(unit)
			local names = UnitBuffNames(unit, scratch)
			for _, r in ipairs(rows) do
				r.total = r.total + 1
				local has = false
				for n in pairs(r.buff.names) do if names[n] then has = true break end end
				if has then r.have = r.have + 1 else r.missing[#r.missing + 1] = H.ColorName(name, Plain(class)) end
			end
		end
	end
	snap.rows, snap.time = rows, GetTime()
	return snap
end

local function BuffReport(snap)
	local lines = {}
	for _, r in ipairs(snap.rows) do
		if #r.missing > 0 and not r.buff.optional then
			local names = {}
			for i = 1, #r.missing do names[i] = r.missing[i]:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") end
			lines[#lines + 1] = ("%s: %s"):format(r.buff.label, table.concat(names, ", "))
		end
	end
	return lines
end

function Tr.ShowBuffs(show)
	if not Tr.buffFrame then
		local f = MakeTrackerWindow("buffs", L("Control de beneficios"), 300, 280)
		f.list = UI.List(f, 30, function(row)
			row.label = UI.Text(row, "GameFontNormalSmall"); row.label:SetPoint("TOPLEFT", 4, -2); row.label:SetWidth(120)
			row.count = UI.Text(row, "GameFontHighlightSmall", nil, "RIGHT"); row.count:SetPoint("TOPRIGHT", -4, -2)
			row.miss = UI.Text(row, "GameFontHighlightSmall"); row.miss:SetPoint("TOPLEFT", 4, -15); row.miss:SetPoint("RIGHT", -4, 0)
			row.miss:SetWordWrap(false)
		end, function(row, r)
			row.label:SetText(r.buff.label .. (r.buff.optional and L(" |cff888888(opcional)|r") or ""))
			local all = #r.missing == 0
			row.count:SetText((all and "|cff40ff40" or (r.buff.optional and "|cffaaaaaa" or "|cffff6040")) .. r.have .. "/" .. r.total .. "|r")
			row.miss:SetText(all and L("|cff40ff40Todos|r") or (L("Faltan: ") .. table.concat(r.missing, ", ")))
		end)
		f.list:SetPoint("TOPLEFT", 4, -20); f.list:SetPoint("BOTTOMRIGHT", -4, 34)
		f.state = UI.Text(f, "GameFontDisableSmall"); f.state:SetPoint("BOTTOMLEFT", 6, 8)
		f.announce = UI.Button(f, L("Anunciar"), 70, 20, function()
			local lines = BuffReport(Tr.buffSnapshot)
			local ch = IsInRaid() and "RAID" or (IsInGroup() and "PARTY")
			if not ch then return end
			if #lines == 0 then H.SendChat(L("[GuildHub] Beneficios completos."), ch) return end
			for i, l in ipairs(lines) do
				if i > 6 then break end
				H.SendChat(L("[Faltan] ") .. l, ch)
			end
		end, L("Publica en el chat de banda quién no tiene cada beneficio."))
		f.announce:SetPoint("BOTTOMRIGHT", -16, 6)
		f.empty = UI.Text(f, "GameFontDisableSmall", L("Formá un grupo para controlar beneficios."), "CENTER")
		f.empty:SetPoint("CENTER")
		local function Update()
			local snap = Tr.ScanBuffs()
			f.list:SetItems(snap.rows)
			f.empty:SetShown(#snap.rows == 0)
			f.state:SetText(snap.frozen and L("|cffff8040Congelado: en combate|r") or L("|cff888888Actualizado|r"))
		end
		f.Update = Update
		local deb = H.Debounce(1, function() if f:IsShown() then Update() end end)
		f:SetScript("OnEvent", deb)
		f:SetScript("OnShow", function(self)
			self:RegisterEvent("UNIT_AURA"); self:RegisterEvent("GROUP_ROSTER_UPDATE"); self:RegisterEvent("PLAYER_REGEN_ENABLED")
			Update()
		end)
		f:SetScript("OnHide", function(self) self:UnregisterAllEvents() end)
		Tr.buffFrame = f
	end
	if show == nil then show = not Tr.buffFrame:IsShown() end
	H.db.trackers.buffs.shown = show
	Tr.buffFrame:SetShown(show)
end

H:On("GH_TOGGLE_TRACKER", function(which)
	if which == "cd" then Tr.ShowCD() elseif which == "buffs" then Tr.ShowBuffs() end
end)

-- En cada chequeo de listos se abre el control de beneficios (configurable)
H:On("READY_CHECK", function()
	if H.db.trackers.readyCheck then Tr.ShowBuffs(true) end
end)

H:On("GH_READY", function()
	if H.db.trackers.cd.shown then Tr.ShowCD(true) end
	if H.db.trackers.buffs.shown then Tr.ShowBuffs(true) end
end)

-------------------------------------------------------------------------------
-- Página "Herramientas de banda"
-------------------------------------------------------------------------------
local function Build(f)
	local hdr = UI.Header(f, L("Herramientas de banda"))
	hdr:SetPoint("TOPLEFT", 4, -4)

	-- pestañas
	f.panes, f.tabs = {}, {}
	local function Tab(key, text, w, x)
		local b = UI.Button(f, text, w, 22, function() H.toolsTab = key; UI.RefreshCurrent() end)
		b:SetPoint("TOPLEFT", x, -32)
		b.key = key
		f.tabs[#f.tabs + 1] = b
		local pane = CreateFrame("Frame", nil, f)
		pane:SetPoint("TOPLEFT", 0, -62); pane:SetPoint("BOTTOMRIGHT", 0, 0)
		f.panes[key] = pane
		return pane
	end
	local tp = Tab("tools", L("Cooldowns y beneficios"), 180, 4)
	local ap = Tab("autoinv", L("Auto-invitar"), 130, 190)

	local txt = UI.Text(tp, "GameFontHighlight",
		L("|cffffd100Cooldowns de banda|r\nMuestra Renacer, Estimular, Piedra de alma, Intervención divina, Muro de escudo, Marea de maná, Infusión de poder y más, con el tiempo restante de cada jugador. Se alimenta de los lanzamientos visibles y de lo que difunde cada usuario del addon (talentos incluidos). Los jugadores sin addon aparecen como '?' hasta que se los vea lanzar.\n\n|cffffd100Control de beneficios|r\nRevisa Entereza, Intelecto, Marca/Don de lo Salvaje, Bendiciones, frascos y comida en cada miembro. Fuera de combate se actualiza solo; en combate el cliente oculta las auras y se conserva la última foto."))
	txt:SetPoint("TOPLEFT", 4, -4); txt:SetWidth(720)
	local b1 = UI.Button(tp, L("Abrir / cerrar cooldowns"), 200, 26, function() Tr.ShowCD() end)
	b1:SetPoint("TOPLEFT", 4, -160)
	local b2 = UI.Button(tp, L("Abrir / cerrar control de beneficios"), 240, 26, function() Tr.ShowBuffs() end)
	b2:SetPoint("LEFT", b1, "RIGHT", 10, 0)
	local hint = UI.Text(tp, "GameFontDisableSmall", L("Atajos: /gh cd   ·   /gh buffs   ·   Las ventanas se mueven arrastrando y se redimensionan desde la esquina."))
	hint:SetPoint("TOPLEFT", 4, -196)
	f.rc = UI.Check(tp, L("Abrir el control de beneficios en cada chequeo de listos"), function() return H.db.trackers.readyCheck end, function(v) H.db.trackers.readyCheck = v end)
	f.rc:SetPoint("TOPLEFT", 4, -226)

	if H.AutoInviteUI then H.AutoInviteUI.Build(ap) end
end

local function Refresh(f)
	local tab = H.toolsTab or "tools"
	if not f.panes[tab] then tab = "tools" end
	for _, b in ipairs(f.tabs) do
		local on = b.key == tab
		b.text:SetTextColor(on and 1 or 0.7, on and 0.82 or 0.7, on and 0.3 or 0.7)
	end
	for key, pane in pairs(f.panes) do pane:SetShown(key == tab) end
	f.rc:Refresh()
	if tab == "autoinv" and H.AutoInviteUI then H.AutoInviteUI.Refresh(f.panes.autoinv) end
end

UI.RegisterPage("raidtools", "Herramientas", "Interface\\Icons\\Spell_Nature_Rejuvenation", Build, Refresh, 45)
