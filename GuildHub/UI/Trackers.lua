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
H.Ticker(20, function()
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
-- Preferencias de la ventana: off = cooldowns ocultos, unknown = mostrar los
-- '?' (sin datos), group = "cd" (por hechizo) o "player" (por jugador).
local function CdCfg()
	local c = H.db.trackers.cd
	c.off = c.off or {}
	if c.unknown == nil then c.unknown = true end
	c.group = c.group or "cd"
	return c
end
Tr.CdCfg = CdCfg

local function CooldownRows(out)
	wipe(out)
	local cfg = CdCfg()
	local now = H.Now()
	for name, unit in pairs(unitOf) do
		local _, class = UnitClass(unit)
		class = Plain(class)
		local known = cds[name]
		for _, cd in ipairs(D.COOLDOWNS or {}) do
			if cd.class == class and not cd.selfOnly and not cfg.off[cd.key] then
				local ready = known and known[cd.key]
				if (ready or not cd.talent) and (ready or cfg.unknown) then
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
	local byPlayer = cfg.group == "player"
	table.sort(out, function(a, b)
		if byPlayer then
			if a.name ~= b.name then return a.name < b.name end
			return a.cd.key < b.cd.key
		end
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
	if f.SetResizeBounds then f:SetResizeBounds(140, 60, 1400, 1000) end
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
	f.closeBtn = close
	local grip = CreateFrame("Button", nil, f)
	grip:SetSize(12, 12); grip:SetPoint("BOTTOMRIGHT", -1, 1)
	grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
	grip:SetScript("OnMouseDown", function() f:StartSizing("BOTTOMRIGHT") end)
	grip:SetScript("OnMouseUp", function()
		f:StopMovingOrSizing(); db.w, db.h = f:GetSize()
		if f.list then f.list:Refresh() end
		if f.Relayout then f:Relayout() end
	end)
	f:Hide()
	return f
end

-------------------------------------------------------------------------------
-- Menú de opciones de la ventana de cooldowns
-------------------------------------------------------------------------------

-- Ventana para elegir cooldowns: una columna por clase con casillas, más las opciones.
local CLASS_ORDER = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "SHAMAN", "DRUID", "PRIEST", "MAGE", "WARLOCK" }
local pickWin

local function CdChanged() if Tr.cdFrame then Tr.cdFrame.dirty = true end end

local function BuildPicker()
	local cfg = CdCfg
	local w = UI.Window("GuildHubCdPicker", L("Elegir cooldowns"), 860, 470)
	w.icon:SetTexture("Interface\\Icons\\Spell_Nature_TimeStop")
	w.checks = {}
	-- clases que tienen cooldowns de banda, en orden fijo
	local byClass = {}
	for _, cd in ipairs(D.COOLDOWNS or {}) do
		if not cd.selfOnly then
			byClass[cd.class] = byClass[cd.class] or {}
			table.insert(byClass[cd.class], cd)
		end
	end
	local classes = {}
	for _, c in ipairs(CLASS_ORDER) do if byClass[c] then classes[#classes + 1] = c end end
	for c in pairs(byClass) do
		local known = false
		for _, x in ipairs(classes) do if x == c then known = true end end
		if not known then classes[#classes + 1] = c end
	end
	local COLS, COLW, ROWH = 4, 206, 20
	local maxRows = 0
	for _, c in ipairs(classes) do maxRows = math.max(maxRows, #byClass[c]) end
	local boxH = 34 + maxRows * ROWH + 8
	for i, class in ipairs(classes) do
		local col, row = (i - 1) % COLS, math.floor((i - 1) / COLS)
		local box = UI.Panel(w)
		box:SetSize(COLW - 6, boxH)
		box:SetPoint("TOPLEFT", 10 + col * COLW, -40 - row * (boxH + 6))
		local head = CreateFrame("Button", nil, box)
		head:SetPoint("TOPLEFT", 8, -6); head:SetSize(COLW - 22, 20)
		head.text = UI.Text(head, "GameFontNormal", "|c" .. H.ClassHex(class) .. (D.CLASS_NAME and D.CLASS_NAME[class] or class) .. "|r")
		head.text:SetPoint("LEFT")
		UI.Tooltip(head, L("Clic: marcar o desmarcar toda la clase"))
		head:SetScript("OnClick", function()
			local anyOn = false
			for _, cd in ipairs(byClass[class]) do if not cfg().off[cd.key] then anyOn = true end end
			for _, cd in ipairs(byClass[class]) do cfg().off[cd.key] = anyOn or nil end
			CdChanged(); Tr.RefreshPicker()
		end)
		table.sort(byClass[class], function(a, b) return (a.name or a.en or "") < (b.name or b.en or "") end)
		for r, cd in ipairs(byClass[class]) do
			local label = ("|T%s:14|t %s"):format(cd.icon or "Interface\\Icons\\INV_Misc_QuestionMark", cd.name or cd.en or cd.key)
			local c = UI.Check(box, label, function() return not cfg().off[cd.key] end,
				function(v) cfg().off[cd.key] = (not v) or nil; CdChanged() end,
				D.CD_CAT_NAME and D.CD_CAT_NAME[cd.cat] or nil)
			c:SetPoint("TOPLEFT", 10, -32 - (r - 1) * ROWH)
			c.label:SetWidth(COLW - 50); c.label:SetWordWrap(false)
			w.checks[#w.checks + 1] = c
		end
	end
	-- opciones
	local rows = math.ceil(#classes / COLS)
	local y = -40 - rows * (boxH + 6) - 6
	local opt = UI.Panel(w)
	opt:SetPoint("TOPLEFT", 10, y); opt:SetPoint("RIGHT", -10, 0); opt:SetHeight(36)
	local unk = UI.Check(opt, L("Mostrar los que no tienen datos (?)"), function() return cfg().unknown end, function(v) cfg().unknown = v; CdChanged() end)
	unk:SetPoint("LEFT", 10, 0)
	w.checks[#w.checks + 1] = unk
	local gl = UI.Text(opt, "GameFontHighlightSmall", L("Agrupar:")); gl:SetPoint("LEFT", unk.label, "RIGHT", 30, 0)
	w.group = UI.Dropdown(opt, 160, function()
		return { { value = "cd", text = L("Por hechizo") }, { value = "player", text = L("Por jugador") } }
	end, function() return cfg().group end, function(v) cfg().group = v; CdChanged() end)
	w.group:SetPoint("LEFT", gl, "RIGHT", 8, 0)
	local none = UI.Button(opt, L("Ocultar todos"), 110, 22, function()
		for _, cd in ipairs(D.COOLDOWNS or {}) do cfg().off[cd.key] = true end
		CdChanged(); Tr.RefreshPicker()
	end)
	none:SetPoint("RIGHT", -8, 0)
	local all = UI.Button(opt, L("Mostrar todos"), 110, 22, function() wipe(cfg().off); CdChanged(); Tr.RefreshPicker() end)
	all:SetPoint("RIGHT", none, "LEFT", -6, 0)
	w:SetHeight(-y + 36 + 12)
	return w
end

function Tr.RefreshPicker()
	if not pickWin or not pickWin:IsShown() then return end
	for _, c in ipairs(pickWin.checks) do c:Refresh() end
	pickWin.group:Refresh()
end

local function CdMenu()
	pickWin = pickWin or BuildPicker()
	pickWin:Show()
	Tr.RefreshPicker()
end
Tr.CdMenu = CdMenu

-------------------------------------------------------------------------------
-- Ventana de cooldowns: grilla que se adapta al tamaño (columnas según el
-- ancho, alto de fila e íconos según el alto disponible).
-------------------------------------------------------------------------------
local CELL_MIN_W, ROW_MIN, ROW_MAX = 150, 14, 34

local function CellTooltip(self)
	local it = self.item
	if not it then return end
	GameTooltip:SetOwner(self, "ANCHOR_LEFT")
	GameTooltip:SetText(it.cd.name or it.cd.en, 1, 1, 1)
	GameTooltip:AddLine(H.ColorName(it.name, it.class))
	GameTooltip:AddLine((L("Enfriamiento base: %s · %s")):format(FormatLeft(it.cd.cd), D.CD_CAT_NAME[it.cd.cat] or ""), 0.8, 0.8, 0.8)
	if not it.left then GameTooltip:AddLine(L("Estado desconocido: no se lo vio usar y no tiene el addon."), 0.6, 0.6, 0.6, true) end
	GameTooltip:AddLine(L("Clic derecho: elegir qué cooldowns mostrar"), 0.5, 0.8, 1)
	GameTooltip:Show()
end

local function NewCell(f)
	local c = CreateFrame("Button", nil, f.body)
	c:RegisterForClicks("RightButtonUp")
	c.icon = c:CreateTexture(nil, "ARTWORK")
	c.icon:SetPoint("LEFT", 1, 0)
	c.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	c.bar = c:CreateTexture(nil, "BACKGROUND", nil, 1); c.bar:SetTexture(UI.WHITE)
	c.name = c:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); c.name:SetJustifyH("LEFT"); c.name:SetWordWrap(false)
	c.state = c:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); c.state:SetJustifyH("RIGHT")
	c.state:SetPoint("RIGHT", -3, 0)
	c.name:SetPoint("RIGHT", c.state, "LEFT", -4, 0)
	c:SetScript("OnEnter", CellTooltip)
	c:SetScript("OnLeave", function() GameTooltip:Hide() end)
	c:SetScript("OnClick", function() CdMenu() end)
	return c
end

local function FontFor(h)
	if h >= 28 then return "GameFontHighlightLarge" end
	if h >= 21 then return "GameFontHighlight" end
	return "GameFontHighlightSmall"
end

local function Relayout(f)
	local rows = f.rowsData
	local W = math.max(1, f.body:GetWidth())
	local Hh = math.max(1, f.body:GetHeight())
	local n = #rows
	local cols = math.max(1, math.floor(W / CELL_MIN_W))
	if n > 0 then cols = math.min(cols, n) end
	local perCol = math.max(1, math.ceil(n / cols))
	local rh = math.floor(Hh / perCol)
	rh = math.max(ROW_MIN, math.min(ROW_MAX, rh))
	local fit = math.max(1, math.floor(Hh / rh)) * cols
	local shown = math.min(n, fit)
	if shown < n then shown = math.max(0, fit - 1) end   -- deja lugar para "+N"
	perCol = math.max(1, math.ceil(math.max(shown, 1) / cols))
	local cw = W / cols
	local font = FontFor(rh)
	f.cells = f.cells or {}
	-- la ubicación de las celdas sólo cambia con el tamaño o la cantidad (antes se rehacía
	-- cada medio segundo)
	local geo = math.floor(W) .. ":" .. math.floor(Hh) .. ":" .. shown .. ":" .. cols
	local moved = f.geo ~= geo
	f.geo = geo
	for i = 1, shown do
		local c = f.cells[i]
		if not c then c = NewCell(f); f.cells[i] = c; moved = true end
		if moved or not c.placed then
			c.placed = true
			local col = math.floor((i - 1) / perCol)
			local r = (i - 1) % perCol
			c:ClearAllPoints()
			c:SetPoint("TOPLEFT", f.body, "TOPLEFT", col * cw, -r * rh)
			c:SetSize(cw - 2, rh - 1)
			c.icon:SetSize(rh - 2, rh - 2)
			c.name:SetFontObject(font); c.state:SetFontObject(font)
			c.name:SetPoint("LEFT", rh + 2, 0)
			c.bar:ClearAllPoints()
			c.bar:SetPoint("TOPLEFT", rh, 0); c.bar:SetPoint("BOTTOMLEFT", rh, 0)
		end
		local it = rows[i]
		c.item = it
		c.icon:SetTexture(it.cd.icon)
		c.name:SetText(H.ColorName(it.name, it.class))
		local width = math.max(1, cw - 2 - rh)
		if it.offline then
			c.state:SetText(L("|cff666666desc.|r")); c.bar:Hide()
		elseif it.dead then
			c.state:SetText(L("|cffff4040muerto|r")); c.bar:Hide()
		elseif it.left == nil then
			c.state:SetText("|cff888888?|r"); c.bar:Hide()
		elseif it.left <= 0 then
			c.state:SetText(L("|cff40ff40Listo|r"))
			c.bar:SetWidth(width); c.bar:SetVertexColor(0.1, 0.5, 0.15, 0.35); c.bar:Show()
		else
			c.state:SetText(FormatLeft(it.left))
			c.bar:SetWidth(math.max(1, width * (1 - it.left / it.cd.cd)))
			c.bar:SetVertexColor(0.6, 0.35, 0.1, 0.35); c.bar:Show()
		end
		c:Show()
	end
	for i = shown + 1, #f.cells do f.cells[i]:Hide(); f.cells[i].item = nil; f.cells[i].placed = nil end
	f.more:SetText(shown < n and (L("+%d más (agrandá la ventana)")):format(n - shown) or "")
	f.empty:SetShown(n == 0)
end

function Tr.ShowCD(show)
	if not Tr.cdFrame then
		local f = MakeTrackerWindow("cd", L("Cooldowns de banda"), 240, 260)
		f.rowsData = {}
		local gear = UI.IconButton(f, "Interface\\Buttons\\UI-OptionsButton", 12, CdMenu, L("Elegir qué cooldowns mostrar"))
		gear:SetPoint("RIGHT", f.closeBtn, "LEFT", -4, 0)
		f.body = CreateFrame("Frame", nil, f)
		f.body:SetPoint("TOPLEFT", 4, -20); f.body:SetPoint("BOTTOMRIGHT", -4, 14)
		f.more = UI.Text(f, "GameFontDisableSmall"); f.more:SetPoint("BOTTOMLEFT", 6, 3)
		f.empty = UI.Text(f, "GameFontDisableSmall", L("Sin cooldowns de banda en el grupo."), "CENTER")
		f.empty:SetPoint("CENTER")
		f:SetScript("OnMouseUp", function(_, button) if button == "RightButton" then CdMenu() end end)
		f.Relayout = function(self) Relayout(self) end
		f:SetScript("OnSizeChanged", function(self) self.dirty = true end)
		local acc = 1
		f:SetScript("OnUpdate", function(self, e)
			acc = acc + e
			if acc < 0.5 and not self.dirty then return end
			acc, self.dirty = 0, false
			CooldownRows(self.rowsData)
			Relayout(self)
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

-- Nombres de los beneficios de la unidad; además, en out["@cat"] las
-- categorías de consumible (frasco, comida...) reconocidas por id o nombre.
local function UnitBuffNames(unit, out)
	wipe(out)
	if not C_UnitAuras or not C_UnitAuras.GetAuraDataByIndex then return out end
	for i = 1, 40 do
		local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, unit, i, "HELPFUL")
		if not ok or not aura then break end
		local n = Plain(aura.name)
		if n then out[n] = true end
		local cat = D.ConsCat and D.ConsCat(Plain(aura.spellId), n)
		if cat then out["@" .. cat] = true end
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
				local has = r.buff.cons and names["@" .. r.buff.cons] or false
				if not has then for n in pairs(r.buff.names) do if names[n] then has = true break end end end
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
			row.icon = row:CreateTexture(nil, "ARTWORK")
			row.icon:SetSize(24, 24); row.icon:SetPoint("TOPLEFT", 2, -2)
			row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
			row.label = UI.Text(row, "GameFontNormalSmall"); row.label:SetPoint("TOPLEFT", 30, -2); row.label:SetWidth(120)
			row.count = UI.Text(row, "GameFontHighlightSmall", nil, "RIGHT"); row.count:SetPoint("TOPRIGHT", -4, -2)
			row.miss = UI.Text(row, "GameFontHighlightSmall"); row.miss:SetPoint("TOPLEFT", 30, -15); row.miss:SetPoint("RIGHT", -4, 0)
			row.miss:SetWordWrap(false)
		end, function(row, r)
			row.icon:SetTexture(r.buff.tex or ("Interface\\Icons\\" .. (r.buff.icon or "INV_Misc_QuestionMark")))
			row.icon:SetDesaturated(#r.missing > 0 and not r.buff.optional)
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
local Card, InfoCard, Buttons, Hint = UI.Card, UI.InfoCard, UI.CardButtons, UI.CardHint

local function Build(f)
	local hdr = UI.Header(f, L("Herramientas de banda"))
	hdr:SetPoint("TOPLEFT", 4, -4)

	-- pestañas
	f.panes, f.tabs = {}, {}
	local x = 4
	local function Tab(key, text, w)
		local b = UI.Button(f, text, w, 24, function() H.toolsTab = key; UI.RefreshCurrent() end)
		b:SetPoint("TOPLEFT", x, -32)
		x = x + w + 6
		b.key = key
		f.tabs[#f.tabs + 1] = b
		local pane = CreateFrame("Frame", nil, f)
		pane:SetPoint("TOPLEFT", 0, -64); pane:SetPoint("BOTTOMRIGHT", 0, 0)
		f.panes[key] = pane
		return pane
	end
	local cp = Tab("cd", L("Cooldowns"), 130)
	local bp = Tab("buffs", L("Beneficios"), 130)
	local pp = Tab("cons", L("Consumibles"), 130)
	local ap = Tab("autoinv", L("Auto-invitar"), 130)
	local mp = Tab("marks", L("Marcas"), 130)

	-- Cooldowns
	local ci = InfoCard(cp, L("Cooldowns de banda"),
		L("Muestra Renacer, Estimular, Piedra de alma, Intervención divina, Muro de escudo, Marea de maná, Infusión de poder y más, con el tiempo que le falta a cada jugador.\nSe alimenta de los lanzamientos que se ven y de lo que avisa cada usuario de GuildHub (talentos incluidos). Quien no tiene GuildHub aparece con «?» hasta que se lo vea lanzar."))
	local ca = Buttons(Card(cp, L("Acciones"), ci, 92), {
		{ L("Mostrar / ocultar la ventana"), function() Tr.ShowCD() end },
		{ L("Elegir cooldowns"), function() Tr.CdMenu() end, L("Qué cooldowns muestra la ventana y cómo se agrupan. También con clic derecho sobre la ventana.") },
	})
	Hint(ca, L("Atajo: /gh cd  ·  La ventana se mueve arrastrando y se estira desde la esquina; acomoda columnas y tamaño sola."))

	-- Beneficios
	local bi = InfoCard(bp, L("Control de beneficios"),
		L("Revisa Entereza, Intelecto, Marca/Don de lo Salvaje, Bendiciones, frascos y comida en cada miembro, y dice a quién le falta cada uno.\nFuera de combate se actualiza solo; en combate el juego oculta las auras y se conserva la última foto. El botón «Anunciar» de la ventana lo publica en el chat de banda."))
	local ba = Buttons(Card(bp, L("Acciones"), bi, 92), {
		{ L("Mostrar / ocultar el control"), function() Tr.ShowBuffs() end },
	})
	Hint(ba, L("Atajo: /gh buffs"))
	local bo = Card(bp, L("Opciones"), ba, 66)
	f.rc = UI.Check(bo, L("Abrir el control de beneficios en cada chequeo de listos"), function() return H.db.trackers.readyCheck end, function(v) H.db.trackers.readyCheck = v end)
	f.rc:SetPoint("TOPLEFT", 10, -30)

	-- Consumibles
	local pi = InfoCard(pp, L("Consumibles antes del pull |cffff8040(experimental)|r"),
		L("Tu lista de elixires, frascos, aceites y comida, como íconos. Un clic en cada uno lo toma (el juego pide un clic por cada uso).\nSi ya lo tenés activo te avisa cuánto le queda, cuenta cuántos te faltan y calcula el tiempo para tomarlos. Sólo fuera de combate. Cada personaje tiene su propia lista."))
	local pa = Buttons(Card(pp, L("Acciones"), pi, 92), {
		{ L("Abrir mi lista de consumibles"), function() if H.PrePull then H.PrePull.Show(true) end end },
	})
	Hint(pa, L("Atajo: /gh pre  ·  Se agregan con el + de la ventana (desde tus bolsas o arrastrándolos); clic derecho en un ícono para moverlo o quitarlo."))

	-- Marcas automáticas
	local mi = InfoCard(mp, L("Marcas automáticas"),
		L("Al pasar el mouse por encima de un bicho de tu lista se le pone la primera marca libre. Necesitás ser líder o asistente en banda. Las marcas se liberan al salir de combate.\nUna línea por bicho: |cffffffffNombre del bicho: calavera, cruz|r (un mismo nombre puede llevar varias). Marcas: estrella, círculo, diamante, triángulo, luna, cuadrado, cruz, calavera (o 1 a 8)."))
	local mo = Card(mp, L("Opciones"), mi, 66)
	f.markOn = UI.Check(mo, L("Marcar al pasar el mouse"), function() return H.db.marks and H.db.marks.on end, function(v)
		H.db.marks = H.db.marks or {}
		H.db.marks.on = v or nil
	end)
	f.markOn:SetPoint("TOPLEFT", 10, -30)
	local ml = Card(mp, L("Lista de bichos"), mo, 250)
	f.markText = UI.Edit(ml, 620, 160, { multi = true, max = 3000 })
	f.markText:SetPoint("TOPLEFT", 12, -32)
	local ms = UI.Button(ml, L("Guardar"), 160, 26, function()
		H.db.marks = H.db.marks or {}
		H.db.marks.text = f.markText:GetText()
		local _, n = H.Assign.ParseMarks(H.db.marks.text)
		H.Print(L("Marcas guardadas: %d bichos."), n)
	end)
	ms:SetPoint("BOTTOMLEFT", 12, 12)
	local mr = UI.Button(ml, L("Olvidar marcas puestas"), 200, 26, function() H.Assign.ResetMarks(); H.Print(L("Listo: se vuelven a marcar desde cero.")) end)
	mr:SetPoint("LEFT", ms, "RIGHT", 10, 0)
	f.markPane = mp

	if H.AutoInviteUI then H.AutoInviteUI.Build(ap) end
end

local function Refresh(f)
	local tab = H.toolsTab or "cd"
	if tab == "tools" then tab = "cd" end
	if not f.panes[tab] then tab = "cd" end
	for _, b in ipairs(f.tabs) do
		local on = b.key == tab
		b.text:SetTextColor(on and 1 or 0.7, on and 0.82 or 0.7, on and 0.3 or 0.7)
	end
	for key, pane in pairs(f.panes) do pane:SetShown(key == tab) end
	f.rc:Refresh()
	if tab == "marks" then
		f.markOn:Refresh()
		if not f.markText.edit:HasFocus() then f.markText:SetText(H.db.marks and H.db.marks.text or "") end
	end
	if tab == "autoinv" and H.AutoInviteUI then H.AutoInviteUI.Refresh(f.panes.autoinv) end
end

UI.RegisterPage("raidtools", "Herramientas", "Interface\\Icons\\Spell_Nature_Rejuvenation", Build, Refresh, 45)
