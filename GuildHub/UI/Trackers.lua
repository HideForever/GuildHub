-- GuildHub :: seguimiento de cooldowns de banda y control de beneficios
--
-- Cooldowns (sin registro de combate, que el cliente bloquea):
--   1) lanzamientos visibles de miembros del grupo (UNIT_SPELLCAST_SUCCEEDED),
--      cuando el cliente no oculta el hechizo;
--   2) cada usuario del addon difunde sus propios lanzamientos y, fuera de
--      combate, el estado real de sus cooldowns (incluye talentos conocidos);
--   3) fuera de combate, las auras que dejan algunos cooldowns (con su lanzador).
--   Los cooldowns de talento se muestran también si se sabe la especialización.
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
local CAST_UNIT = { player = true }
for i = 1, 40 do CAST_UNIT["raid" .. i] = true end
for i = 1, 4 do CAST_UNIT["party" .. i] = true end
Tr.GROUP_UNIT = CAST_UNIT
H:On("UNIT_SPELLCAST_SUCCEEDED", function(unit, _, spellID)
	unit = Plain(unit)
	if not unit or not CAST_UNIT[unit] then return end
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

-- Otros addons de cooldowns de uso común en Forever mandan el estado de cada jugador
-- ("S1|muerto|clave:faltan:duración,..."): lo leemos para saber de quienes no tienen
-- GuildHub. Al entrar a un grupo pedimos que lo manden ("H1|").
local EXT_PREFIX = "Cooldowny"
local EXT_KEYS = { soul = "soulstone", innerv = "innervate", tide = "manatide", di = "divint",
	fward = "fearward", swall = "shieldwall", lstand = "laststand", iblock = "iceblock" }
local function InGroupUnit(name)
	if unitOf[name] then return true end
	RebuildUnits()
	return unitOf[name] ~= nil
end
H:On("CHAT_MSG_ADDON", function(prefix, text, channel, sender)
	if Plain(prefix) ~= EXT_PREFIX then return end
	text, channel = Plain(text), Plain(channel)
	if type(text) ~= "string" or (channel ~= "RAID" and channel ~= "PARTY" and channel ~= "INSTANCE_CHAT") then return end
	local list = text:match("^S1|%d|(.*)$")
	local name = list and H.FullName(sender)
	if not name or name == H.Me() or not InGroupUnit(name) or not D.CD_BY_KEY then return end
	local now = H.Now()
	for key, left in list:gmatch("(%w+):(%d+):%d+") do
		key = EXT_KEYS[key] or key
		if D.CD_BY_KEY[key] then SetCD(name, key, now + tonumber(left)) end
	end
end)
local lastExtAsk = 0
local function AskExt()
	local ch = GroupChannel()
	if not ch or GetTime() - lastExtAsk < 60 or H.MessagingLocked() then return end
	lastExtAsk = GetTime()
	pcall(C_ChatInfo.SendAddonMessage, EXT_PREFIX, "H1|", ch)
end
Tr.AskExt = AskExt
H:On("GH_DB_READY", function()
	if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then pcall(C_ChatInfo.RegisterAddonMessagePrefix, EXT_PREFIX) end
end)
H:On("GROUP_JOINED", function() C_Timer.After(3, AskExt) end)

-- Estado real de mis cooldowns (fuera de combate los valores no son secretos)
function Tr.Knows(id)
	local f = IsPlayerSpell or (C_SpellBook and C_SpellBook.IsSpellKnown)
	if not f then return false end
	local ok, known = pcall(f, id)
	return ok and Plain(known) == true
end
-- Rango más alto que conoce el personaje (o el hechizo que dice que lo tiene)
local function KnownId(cd)
	local list = cd.learn or cd.ids
	if not list then return Tr.Knows(cd.id) and cd.id end
	for i = #list, 1, -1 do
		if Tr.Knows(list[i]) then return cd.learn and cd.id or list[i] end
	end
end
local lastSig
local function MyCooldowns()
	if not D.COOLDOWNS or H.CombatRestricted() then return nil end
	local class = select(2, UnitClass("player"))
	local out, sig = {}, {}
	local nowGT, nowS = GetTime(), H.Now()
	for _, cd in ipairs(D.COOLDOWNS) do
		local id = cd.class == class and KnownId(cd)
		if id then
			local ready = 0
			local start, dur
			if cd.items then
				local get = (C_Container and C_Container.GetItemCooldown) or GetItemCooldown
				for _, item in ipairs(cd.items) do
					local ok, s, d = pcall(get, item)
					s, d = ok and Plain(s), ok and Plain(d)
					if type(s) == "number" and type(d) == "number" and d > 1.5 and s > 0 then start, dur = s, d break end
				end
			else
				local ok, info = pcall(C_Spell.GetSpellCooldown, id)
				if ok and type(info) == "table" then start, dur = Plain(info.startTime), Plain(info.duration) end
			end
			if start and dur and dur > 1.5 and start > 0 then
				ready = nowS + math.floor(start + dur - nowGT + 0.5)
				D.LearnCooldown(cd.key, dur)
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

-- Cooldowns que dejan un beneficio con su lanzador (piedra de alma, Estimular,
-- Infusión de poder, Custodia contra el miedo...): fuera de combate se leen de las
-- auras del grupo, así se sabe también de quienes no tienen GuildHub. Lo que dura
-- el aura dice cuándo se lanzó.
local function IsGroupUnit(u)
	return u == "player" or u:find("^raid%d+$") or u:find("^party%d+$")
end
-- De a 8 jugadores cada 3 s (antes los 40 juntos cada 15 s, que daba un tirón).
local scanList, scanPos = {}, 0
local function ScanCastAuras()
	if not GroupChannel() or not D.CD_BY_NAME or H.CombatRestricted() or H.AurasSecret() then return end
	if not C_UnitAuras or not C_UnitAuras.GetAuraDataByIndex then return end
	local nowGT, nowS = GetTime(), H.Now()
	if scanPos >= #scanList then
		wipe(scanList)
		for _, u in pairs(unitOf) do scanList[#scanList + 1] = u end
		scanPos = 0
	end
	local last = math.min(#scanList, scanPos + 8)
	for idx = scanPos + 1, last do
		local unit = scanList[idx]
		for i = 1, 40 do
			local ok, a = pcall(C_UnitAuras.GetAuraDataByIndex, unit, i, "HELPFUL")
			if not ok or not a then break end
			local n = Plain(a.name)
			local cd = n and D.CD_BY_NAME[n]
			local src = cd and Plain(a.sourceUnit)
			local dur, exp = Plain(a.duration), Plain(a.expirationTime)
			if src and IsGroupUnit(src) and type(dur) == "number" and type(exp) == "number" and dur > 0 then
				local caster = H.UnitFullName(src)
				if caster then
					local castAt = nowS + math.floor(exp - dur - nowGT + 0.5)
					local known = cds[caster] and cds[caster][cd.key]
					-- sólo si lo que sabíamos es de antes de este lanzamiento
					if not known or known < castAt + 2 then SetCD(caster, cd.key, castAt + cd.cd) end
				end
			end
		end
	end
	scanPos = last
end
H.Ticker(3, ScanCastAuras)
H:On("GH_SPEC_SEEN", function()
	if Tr.cdFrame and Tr.cdFrame:IsShown() then Tr.cdFrame.dirty = true end
end)

-- Cooldown de talento que corresponde a la especialización conocida del jugador
local function SpecHasCd(name, class, cd)
	if not cd.specs then return false end
	local main = H.SpecOf(name, class)
	if not main then return false end
	for _, s in ipairs(cd.specs) do if s == main then return true end end
	return false
end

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
	-- los cooldowns nuevos que vienen apagados de entrada, una sola vez cada uno
	c.seen = c.seen or {}
	for _, cd in ipairs(D.COOLDOWNS or {}) do
		if not c.seen[cd.key] then
			c.seen[cd.key] = true
			if cd.optin then c.off[cd.key] = true end
		end
	end
	return c
end
Tr.CdCfg = CdCfg

-------------------------------------------------------------------------------
-- Modo de prueba: las ventanas se llenan con jugadores inventados para ubicarlas
-- y configurarlas sin estar en banda. Se apaga solo al entrar en combate.
-------------------------------------------------------------------------------
Tr.TEST = {
	{ name = "Aelin", class = "DRUID" }, { name = "Borak", class = "WARRIOR" }, { name = "Cira", class = "PRIEST" },
	{ name = "Dorn", class = "PALADIN" }, { name = "Elsa", class = "SHAMAN" }, { name = "Fenn", class = "MAGE" },
	{ name = "Gala", class = "WARLOCK" }, { name = "Hugo", class = "SHAMAN" }, { name = "Iria", class = "HUNTER" },
	{ name = "Joss", class = "ROGUE" },
}
Tr.TEST_HEALERS = { Aelin = true, Cira = true, Dorn = true, Elsa = true }
local testSaved

function Tr.IsTest() return Tr.test == true end

function Tr.SetTest(on)
	if on == nil then on = not Tr.test end
	if on == (Tr.test == true) then return end
	local t = H.db.trackers
	if on then
		Tr.test, Tr.testStart = true, GetTime()
		testSaved = { cd = t.cd.shown, mana = t.mana and t.mana.shown, auras = t.auras.shown, pala = t.pala and t.pala.shown }
		Tr.ShowCD(true); Tr.ShowMana(true)
		if H.RaidWatch then H.RaidWatch.ShowAuras(true) end
		if H.RaidWatch and H.RaidWatch.ShowPala then H.RaidWatch.ShowPala(true) end
		UI.Toast(L("Modo de prueba encendido: las ventanas muestran jugadores inventados. Se apaga con el mismo botón o al entrar en combate."), "warn", 5)
	else
		Tr.test = nil
		if testSaved then
			Tr.ShowCD(testSaved.cd and true or false); Tr.ShowMana(testSaved.mana and true or false)
			if H.RaidWatch then H.RaidWatch.ShowAuras(testSaved.auras and true or false) end
			if H.RaidWatch and H.RaidWatch.ShowPala then H.RaidWatch.ShowPala(testSaved.pala and true or false) end
		end
		testSaved = nil
		UI.Toast(L("Modo de prueba apagado."))
	end
	H:Fire("GH_TEST_MODE", Tr.test == true)
end
H:On("PLAYER_REGEN_DISABLED", function() if Tr.test then Tr.SetTest(false) end end)

local function TestCooldownRows(out, cfg)
	local t = GetTime() - (Tr.testStart or 0)
	for i, p in ipairs(Tr.TEST) do
		for k, cd in ipairs(D.COOLDOWNS or {}) do
			if cd.class == p.class and not cd.selfOnly and not cfg.off[cd.key] then
				local cycle = (i * 37 + k * 53) % 5
				local left = cycle <= 1 and 0 or math.max(0, (cd.cd * cycle / 5) - t)
				out[#out + 1] = { name = p.name, class = p.class, cd = cd, left = math.floor(left), dead = i == 4 and cycle == 2 }
			end
		end
	end
end

local rowPool = {}
local function CooldownRows(out)
	wipe(out)
	local used = 0
	local cfg = CdCfg()
	local now = H.Now()
	if Tr.test then TestCooldownRows(out, cfg) end
	for name, unit in pairs(Tr.test and {} or unitOf) do
		local _, class = UnitClass(unit)
		class = Plain(class)
		local known = cds[name]
		for _, cd in ipairs(D.COOLDOWNS or {}) do
			if cd.class == class and not cd.selfOnly and not cfg.off[cd.key] then
				local ready = known and known[cd.key]
				if (ready or not cd.talent or SpecHasCd(name, class, cd)) and (ready or cfg.unknown or cd.key == "soulstone") then
					local dead = Plain(UnitIsDeadOrGhost(unit))
					local online = Plain(UnitIsConnected(unit))
					used = used + 1
					local r = rowPool[used]
					if not r then r = {}; rowPool[used] = r end
					r.name, r.class, r.cd = name, class, cd
					r.left = ready and math.max(0, ready - now) or nil
					r.dead, r.offline = dead, online == false
					out[#out + 1] = r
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
Tr.MakeWindow = MakeTrackerWindow

-- Tamaño de íconos y letra de una ventana (H.db.trackers[key].icon / .font; nil = automático).
function Tr.Size(key)
	local c = H.db.trackers[key] or {}
	return c.icon, c.font
end

-- Tarjeta «Tamaño» para la configuración de una ventana. onChange se llama al mover un
-- deslizador. iconText cambia el título del primero (la ventana de maná no tiene íconos).
function Tr.SizeCard(pane, anchor, key, onChange, iconText, iconMin, iconMax)
	H.db.trackers[key] = H.db.trackers[key] or {}
	local cfg = H.db.trackers[key]
	local card = UI.Card(pane, L("Tamaño"), anchor, 100)
	iconMin, iconMax = iconMin or 10, iconMax or 48
	card.icon = UI.Slider(card, 170, iconText or L("Íconos"), iconMin, iconMax, 2,
		function() return cfg.icon end, function(v) cfg.icon = v; onChange() end,
		{ autoAt = iconMin, fmt = function(v) return v .. " px" end })
	card.icon:SetPoint("TOPLEFT", 12, -32)
	card.font = UI.Slider(card, 170, L("Letra"), 7, 20, 1,
		function() return cfg.font end, function(v) cfg.font = v; onChange() end,
		{ autoAt = 7, fmt = function(v) return v .. " pt" end })
	card.font:SetPoint("LEFT", card.icon, "RIGHT", 24, 0)
	local reset = UI.Button(card, L("Automático"), 100, 20, function()
		cfg.icon, cfg.font = nil, nil
		card.icon:Refresh(); card.font:Refresh(); onChange()
	end, L("Vuelve a que el tamaño se acomode solo al tamaño de la ventana."))
	reset:SetPoint("LEFT", card.font, "RIGHT", 16, -4)
	UI.CardHint(card, L("En «Auto» se acomoda solo al tamaño de la ventana."))
	function card:Refresh() self.icon:Refresh(); self.font:Refresh() end
	return card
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

local function ClassOfName(name)
	local u = unitOf[name]
	if u then local _, c = UnitClass(u); return Plain(c) end
	for _, p in ipairs(Tr.TEST) do if p.name == name then return p.class end end
end

local function CellTooltip(self)
	local it = self.item
	if not it then return end
	GameTooltip:SetOwner(self, "ANCHOR_LEFT")
	GameTooltip:SetText(it.cd.name or it.cd.en, 1, 1, 1)
	GameTooltip:AddLine(H.ColorName(it.name, it.class))
	GameTooltip:AddLine((L("Enfriamiento base: %s · %s")):format(FormatLeft(it.cd.cd), D.CD_CAT_NAME[it.cd.cat] or ""), 0.8, 0.8, 0.8)
	if it.cd.key == "soulstone" and H.RaidWatch and H.RaidWatch.StoneFor then
		local who, has, left = H.RaidWatch.StoneFor(it.name)
		if who and has then
			GameTooltip:AddLine((L("Piedra puesta en %s%s")):format(H.Short(who), left and left > 0 and (" · " .. FormatLeft(math.floor(left))) or ""), 0.4, 1, 0.4)
		elseif who then
			GameTooltip:AddLine((L("Asignada a %s, que no la tiene")):format(H.Short(who)), 1, 0.4, 0.4)
		else
			GameTooltip:AddLine(L("Sin piedra puesta ni asignada (se asigna en Herramientas → Cooldowns)."), 0.6, 0.6, 0.6, true)
		end
	end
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
	local iconSz, fontSz = Tr.Size("cd")
	if iconSz then rh = iconSz + 2 end
	local fit = math.max(1, math.floor(Hh / rh)) * cols
	local shown = math.min(n, fit)
	if shown < n then shown = math.max(0, fit - 1) end   -- deja lugar para "+N"
	perCol = math.max(1, math.ceil(math.max(shown, 1) / cols))
	local cw = W / cols
	local font = fontSz and UI.SizedFont("GameFontHighlightSmall", fontSz) or FontFor(rh)
	f.cells = f.cells or {}
	-- la ubicación de las celdas sólo cambia con el tamaño o la cantidad (antes se rehacía
	-- cada medio segundo)
	local geo = math.floor(W) .. ":" .. math.floor(Hh) .. ":" .. shown .. ":" .. cols .. ":" .. (iconSz or 0) .. ":" .. (fontSz or 0)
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
		local label = H.ColorName(it.name, it.class)
		if it.cd.key == "soulstone" and H.RaidWatch and H.RaidWatch.StoneFor then
			local who, has = H.RaidWatch.StoneFor(it.name)
			if who then label = label .. (has and " |cff40ff40>|r " or " |cffff6060>|r ") .. H.ColorName(H.Short(who), ClassOfName(who)) end
		end
		c.name:SetText(label)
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
			if acc < 1 and not self.dirty then return end
			acc, self.dirty = 0, false
			CooldownRows(self.rowsData)
			Relayout(self)
		end)
		Tr.cdFrame = f
	end
	if show == nil then show = not Tr.cdFrame:IsShown() end
	H.db.trackers.cd.shown = show
	Tr.cdFrame:SetShown(show)
	if show then RebuildUnits(); AskExt() end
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
		local f = MakeTrackerWindow("buffs", L("Control de beneficios"), 300, 300)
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
		f.list:SetPoint("TOPLEFT", 4, -46); f.list:SetPoint("BOTTOMRIGHT", -4, 34)
		-- Beneficios | Equipo
		f.mode = "buffs"
		local function SetMode(m)
			f.mode = m
			local gear = m == "gear"
			if gear and not f.gear and H.GearCheck then f.gear = H.GearCheck.Build(f, -46) end
			f.list:SetShown(not gear)
			if f.gear then f.gear:SetShown(gear) end
			f.bBtn:SetAlpha(gear and 0.55 or 1); f.gBtn:SetAlpha(gear and 1 or 0.55)
			if gear and f:GetWidth() < 390 then f:SetWidth(390) end
			f.state:SetShown(not gear)
			if not gear then f.Update() end
		end
		f.SetMode = SetMode
		f.bBtn = UI.Button(f, L("Beneficios"), 100, 20, function() SetMode("buffs") end)
		f.bBtn:SetPoint("TOPLEFT", 6, -20)
		f.gBtn = UI.Button(f, L("Equipo"), 100, 20, function() SetMode("gear") end, L("Quién tiene piezas sin encantar."))
		f.gBtn:SetPoint("LEFT", f.bBtn, "RIGHT", 4, 0)
		f.state = UI.Text(f, "GameFontDisableSmall"); f.state:SetPoint("BOTTOMLEFT", 6, 8)
		f.announce = UI.Button(f, L("Anunciar"), 70, 20, function()
			if f.mode == "gear" and f.gear then
				if not H.GearCheck.CanAnnounce() then H.Print(L("Sólo el líder o un asistente puede anunciarlo en la banda.")) return end
				H.GearCheck.Announce(f.gear.rows or {}) return
			end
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
			if f.mode == "gear" then f.empty:Hide() return end
			local snap = Tr.ScanBuffs()
			f.list:SetItems(snap.rows)
			f.empty:SetShown(#snap.rows == 0)
			f.state:SetText(snap.frozen and L("|cffff8040Congelado: en combate|r") or L("|cff888888Actualizado|r"))
		end
		f.Update = Update
		local deb = H.Debounce(2, function() if f:IsShown() then Update() end end)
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
	if which == "cd" then Tr.ShowCD() elseif which == "buffs" then Tr.ShowBuffs() elseif which == "mana" then Tr.ShowMana() end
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
-- Maná de los sanadores: los que eligieron sanador en el chequeo de rol. En combate
-- el juego oculta el número, pero la barra y el texto lo pueden mostrar igual
-- (se le pasa el valor oculto al juego sin leerlo).
-------------------------------------------------------------------------------
local MANA = Enum and Enum.PowerType and Enum.PowerType.Mana or 0

local function ManaCfg()
	H.db.trackers.mana = H.db.trackers.mana or {}
	return H.db.trackers.mana
end

local function Healers(out)
	wipe(out)
	if Tr.test then
		for _, p in ipairs(Tr.TEST) do
			if Tr.TEST_HEALERS[p.name] then out[#out + 1] = { name = p.name, class = p.class, test = true } end
		end
		return out
	end
	for name, unit in pairs(unitOf) do
		if Plain(UnitGroupRolesAssigned(unit)) == "HEALER" then
			local _, class = UnitClass(unit)
			out[#out + 1] = { name = name, unit = unit, class = Plain(class) }
		end
	end
	table.sort(out, function(a, b) return a.name < b.name end)
	return out
end

-- valor 0-100 (puede venir oculto: sólo se le pasa al juego)
local function ManaValue(unit)
	if UnitPowerPercent and CurveConstants and CurveConstants.ScaleTo100 then
		local ok, v = pcall(UnitPowerPercent, unit, MANA, false, CurveConstants.ScaleTo100)
		if ok and v ~= nil then return v end
	end
	local okM, max = pcall(UnitPowerMax, unit, MANA)
	local okC, cur = pcall(UnitPower, unit, MANA)
	max, cur = okM and Plain(max), okC and Plain(cur)
	if type(max) == "number" and type(cur) == "number" and max > 0 then return cur / max * 100 end
end

local function ManaRow(f, i)
	local r = f.rows[i]
	if r then return r end
	r = CreateFrame("Frame", nil, f.body)
	r.name = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	r.name:SetPoint("LEFT", 2, 0); r.name:SetJustifyH("LEFT"); r.name:SetWordWrap(false)
	r.bar = CreateFrame("StatusBar", nil, r)
	r.bar:SetStatusBarTexture(UI.WHITE)
	r.bar:SetStatusBarColor(0.2, 0.45, 1, 0.85)
	r.bar:SetMinMaxValues(0, 100)
	r.bar.bg = r.bar:CreateTexture(nil, "BACKGROUND"); r.bar.bg:SetAllPoints(); r.bar.bg:SetColorTexture(0, 0, 0, 0.5)
	r.pct = r.bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	r.pct:SetPoint("CENTER")
	f.rows[i] = r
	return r
end

local function ManaUpdate(f)
	local list = f.data
	local W, Hh = f.body:GetWidth(), f.body:GetHeight()
	local n = #list
	local rh = n > 0 and math.max(12, math.min(26, math.floor(Hh / n))) or 16
	local barSz, fontSz = Tr.Size("mana")
	if barSz then rh = barSz + 2 end
	local font = UI.SizedFont("GameFontHighlightSmall", fontSz)
	local nameW = math.floor(math.max(50, math.min(120, W * 0.4)))
	local cfg = ManaCfg()
	for i, h in ipairs(list) do
		local r = ManaRow(f, i)
		r:ClearAllPoints()
		r:SetPoint("TOPLEFT", f.body, "TOPLEFT", 0, -(i - 1) * rh)
		r:SetSize(W, rh - 2)
		r.name:SetWidth(nameW - 4)
		r.name:SetFontObject(font); r.pct:SetFontObject(font)
		r.name:SetText(H.ColorName(h.name, h.class))
		r.bar:ClearAllPoints()
		r.bar:SetPoint("TOPLEFT", nameW, 0); r.bar:SetPoint("BOTTOMRIGHT", 0, 0)
		if h.test then
			local v = 50 + 45 * math.sin(GetTime() * 0.25 + i)
			r.bar:SetValue(v); r.pct:SetFormattedText("%.0f%%", v)
			if cfg.color ~= false then
				if v < 25 then r.bar:SetStatusBarColor(0.9, 0.2, 0.2, 0.85) elseif v < 50 then r.bar:SetStatusBarColor(0.9, 0.7, 0.2, 0.85) else r.bar:SetStatusBarColor(0.2, 0.45, 1, 0.85) end
			end
		elseif Plain(UnitIsConnected(h.unit)) == false then
			r.bar:SetValue(0); r.pct:SetText(L("|cff666666desc.|r"))
		elseif Plain(UnitIsDeadOrGhost(h.unit)) then
			r.bar:SetValue(0); r.pct:SetText(L("|cffff4040muerto|r"))
		else
			local v = ManaValue(h.unit)
			pcall(r.bar.SetValue, r.bar, v or 0)
			if v == nil then r.pct:SetText("--")
			elseif not pcall(r.pct.SetFormattedText, r.pct, "%.0f%%", v) then r.pct:SetText("") end
			-- color por nivel sólo cuando el número se puede leer
			local pv = Plain(v)
			if cfg.color ~= false and type(pv) == "number" then
				if pv < 25 then r.bar:SetStatusBarColor(0.9, 0.2, 0.2, 0.85)
				elseif pv < 50 then r.bar:SetStatusBarColor(0.9, 0.7, 0.2, 0.85)
				else r.bar:SetStatusBarColor(0.2, 0.45, 1, 0.85) end
			end
		end
		r:Show()
	end
	for i = n + 1, #f.rows do f.rows[i]:Hide() end
	f.empty:SetShown(n == 0)
end

function Tr.ShowMana(show)
	if not Tr.manaFrame then
		ManaCfg()
		local f = MakeTrackerWindow("mana", L("Maná de sanadores"), 200, 130)
		f.rows, f.data = {}, {}
		f.body = CreateFrame("Frame", nil, f)
		f.body:SetPoint("TOPLEFT", 4, -20); f.body:SetPoint("BOTTOMRIGHT", -4, 14)
		f.empty = UI.Text(f, "GameFontDisableSmall", L("Nadie eligió sanador en el chequeo de rol."), "CENTER")
		f.empty:SetPoint("LEFT", 8, 0); f.empty:SetPoint("RIGHT", -8, 0)
		local acc, rosterAcc = 1, 5
		f:SetScript("OnUpdate", function(self, e)
			acc, rosterAcc = acc + e, rosterAcc + e
			if acc < 0.5 then return end
			acc = 0
			if rosterAcc > 2 or self.wasTest ~= Tr.test then rosterAcc = 0; self.wasTest = Tr.test; Healers(self.data) end
			ManaUpdate(self)
		end)
		Tr.manaFrame = f
	end
	if show == nil then show = not Tr.manaFrame:IsShown() end
	ManaCfg().shown = show
	Tr.manaFrame:SetShown(show)
	if show then RebuildUnits() end
end
Tr.ManaCfg = ManaCfg

H:On("GH_READY", function()
	if ManaCfg().shown then Tr.ShowMana(true) end
end)
H:On("ROLE_CHANGED_INFORM", function()
	if Tr.manaFrame and Tr.manaFrame:IsShown() then Healers(Tr.manaFrame.data) end
end)

-------------------------------------------------------------------------------
-- Página "Herramientas de banda"
-------------------------------------------------------------------------------
local Card, InfoCard, Buttons, Hint = UI.Card, UI.InfoCard, UI.CardButtons, UI.CardHint

local function Build(f)
	local hdr = UI.Header(f, L("Herramientas de banda"))
	hdr:SetPoint("TOPLEFT", 4, -4)
	f.testBtn = UI.Button(f, L("Modo de prueba"), 130, 20, function() Tr.SetTest(); UI.RefreshCurrent() end,
		L("Llena las ventanas de cooldowns, maná y auras con jugadores inventados, para ubicarlas y configurarlas sin estar en banda. Se apaga al entrar en combate."))
	f.testBtn:SetPoint("LEFT", hdr, "RIGHT", 16, 0)

	-- pestañas (5); cada una con secciones apiladas que se recorren con la rueda
	f.panes, f.tabs, f.secs = {}, {}, {}
	local x = 4
	local function Tab(key, text, w, plain)
		local b = UI.Button(f, text, w, 24, function() H.toolsTab = key; UI.RefreshCurrent() end)
		b:SetPoint("TOPLEFT", x, -32)
		x = x + w + 6
		b.key = key
		f.tabs[#f.tabs + 1] = b
		local pane
		if plain then
			pane = CreateFrame("Frame", nil, f)
		else
			pane = UI.ScrollPane(f)
		end
		pane:SetPoint("TOPLEFT", 0, -64); pane:SetPoint("BOTTOMRIGHT", 0, 0)
		f.panes[key] = pane
		return pane
	end
	local function Sec(pane, key)
		local s = pane:Section()
		f.secs[key] = { pane = pane, frame = s }
		return s
	end
	local cdp = Tab("cd", L("Cooldowns"), 120)
	local rap = Tab("raid", L("Banda"), 120)
	local aup = Tab("auras", L("Auras"), 120)
	local pup = Tab("pull", L("Antes del pull"), 130)
	local ap = Tab("autoinv", L("Auto-invitar"), 120, true)

	-- Cooldowns
	local cp = Sec(cdp, "cd")
	local ci = InfoCard(cp, L("Cooldowns de banda"),
		L("Muestra Renacer, Estimular, Piedra de alma, Intervención divina, Muro de escudo, Marea de maná, Infusión de poder y más, con el tiempo que le falta a cada jugador.\nSe alimenta de los lanzamientos que se ven y de lo que avisa cada usuario de GuildHub (talentos incluidos). Quien no tiene GuildHub aparece con «?» hasta que se lo vea lanzar."))
	local ca = Buttons(Card(cp, L("Acciones"), ci, 92), {
		{ L("Mostrar / ocultar la ventana"), function() Tr.ShowCD() end },
		{ L("Elegir cooldowns"), function() Tr.CdMenu() end, L("Qué cooldowns muestra la ventana y cómo se agrupan. También con clic derecho sobre la ventana.") },
	})
	Hint(ca, L("Atajo: /gh cd  ·  La ventana se mueve arrastrando y se estira desde la esquina; acomoda columnas y tamaño sola."))
	Tr.SizeCard(cp, ca, "cd", function() if Tr.cdFrame then Tr.cdFrame.geo = nil; Tr.cdFrame.dirty = true end end)
	-- Piedras de alma
	local ssp = Sec(cdp, "ss")
	local ss = Card(ssp, L("Piedras de alma"), nil, 236)
	f.ssCard = ss
	if H.RaidWatch then
		H.RaidWatch.BuildSSConfig(ss)
		local b1 = UI.Button(ss, L("Ventana de piedras"), 160, 22, function() H.RaidWatch.ShowSS() end, L("Cada brujo, a quién le pone la piedra, si ya la tiene y cuánto le falta a la piedra del brujo."))
		b1:SetPoint("BOTTOMLEFT", 12, 12)
		local b2 = UI.Button(ss, L("Repartir solo"), 130, 22, function() H.RaidWatch.SSAuto(); H.RaidWatch.RefreshSSConfig(ss) end, L("A cada brujo sin asignar le toca un sanador distinto."))
		b2:SetPoint("LEFT", b1, "RIGHT", 8, 0)
		local b3 = UI.Button(ss, L("Anunciar"), 110, 22, function() H.RaidWatch.AnnounceSS() end, L("Dice el reparto en el chat de banda y se lo manda a los brujos con GuildHub."))
		b3:SetPoint("LEFT", b2, "RIGHT", 8, 0)
	end

	-- Banda: beneficios y equipo, maná de sanadores, invocaciones
	local bp = Sec(rap, "buffs")
	local bi = InfoCard(bp, L("Control de beneficios"),
		L("Revisa Entereza, Intelecto, Marca/Don de lo Salvaje, Bendiciones, frascos y comida en cada miembro, y dice a quién le falta cada uno.\nFuera de combate se actualiza solo; en combate el juego oculta las auras y se conserva la última foto. El botón «Anunciar» de la ventana lo publica en el chat de banda."))
	local ba = Buttons(Card(bp, L("Acciones"), bi, 92), {
		{ L("Mostrar / ocultar el control"), function() Tr.ShowBuffs() end },
		{ L("Revisar equipo"), function() Tr.ShowBuffs(true); if Tr.buffFrame.SetMode then Tr.buffFrame.SetMode("gear") end end, L("La misma ventana en la vista «Equipo»: quién tiene piezas sin encantar.") },
	})
	Hint(ba, L("Atajos: /gh buffs · /gh equipo"))
	local bo = Card(bp, L("Opciones"), ba, 66)
	f.rc = UI.Check(bo, L("Abrir el control de beneficios en cada chequeo de listos"), function() return H.db.trackers.readyCheck end, function(v) H.db.trackers.readyCheck = v end)
	f.rc:SetPoint("TOPLEFT", 10, -30)
	local mp2 = Sec(rap, "mana")
	local ma = Buttons(Card(mp2, L("Maná de sanadores"), nil, 92), {
		{ L("Mostrar / ocultar la ventana"), function() Tr.ShowMana() end, L("El maná de los que eligieron sanador en el chequeo de rol, con una barra cada uno. En combate se sigue viendo.") },
	})
	Hint(ma, L("Atajo: /gh mana  ·  Muestra a los que eligieron sanador en el chequeo de rol."))
	Tr.SizeCard(mp2, ma, "mana", function() end, L("Alto de las barras"), 10, 40)
	local smp = Sec(rap, "summon")
	local sm = Card(smp, L("Invocaciones"), nil, 92)
	local smb = UI.Button(sm, L("Mostrar / ocultar la ventana"), 220, 26, function() if H.RaidWatch then H.RaidWatch.ShowSummons() end end, L("Quién está en otra zona o desconectado, y si su invocación está en camino, aceptada o rechazada."))
	smb:SetPoint("TOPLEFT", 12, -32)
	f.smAuto = UI.Check(sm, L("Abrirla sola al entrar a la banda si falta gente"), function() return H.RaidWatch and H.RaidWatch.SummonCfg().auto end, function(v) H.RaidWatch.SummonCfg().auto = v end)
	f.smAuto:SetPoint("LEFT", smb, "RIGHT", 14, 0)
	Hint(sm, L("Atajo: /gh invocar"))

	-- Antes del pull: consumibles y marcas
	local pp = Sec(pup, "cons")
	local pi = InfoCard(pp, L("Consumibles antes del pull |cffff8040(experimental)|r"),
		L("Tu lista de elixires, frascos, aceites y comida, como íconos. Un clic en cada uno lo toma (el juego pide un clic por cada uso).\nSi ya lo tenés activo te avisa cuánto le queda, cuenta cuántos te faltan y calcula el tiempo para tomarlos. Sólo fuera de combate. Cada personaje tiene su propia lista."))
	local pa = Buttons(Card(pp, L("Acciones"), pi, 92), {
		{ L("Abrir mi lista de consumibles"), function() if H.PrePull then H.PrePull.Show(true) end end },
	})
	Hint(pa, L("Atajo: /gh pre  ·  Se agregan con el + de la ventana (desde tus bolsas o arrastrándolos); clic derecho en un ícono para moverlo o quitarlo."))

	local mp = Sec(pup, "marks")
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
		UI.Toast((L("Marcas guardadas: %d bichos.")):format(n), "ok")
	end)
	ms:SetPoint("BOTTOMLEFT", 12, 12)
	local mr = UI.Button(ml, L("Olvidar marcas puestas"), 200, 26, function() H.Assign.ResetMarks(); UI.Toast(L("Listo: se vuelven a marcar desde cero."), "ok") end)
	mr:SetPoint("LEFT", ms, "RIGHT", 10, 0)
	f.markPane = mp

	-- Auras: auras de paladín, rastreador de auras, abalorios
	local top = Sec(aup, "pala")
	local ausec = Sec(aup, "auratrack")
	local tp = Sec(aup, "trinkets")
	if H.RaidWatch then H.RaidWatch.BuildPalaConfig(top); H.RaidWatch.BuildAuraConfig(ausec) end
	local ti = InfoCard(tp, L("Ventana de abalorios"),
		L("Tus dos abalorios con su enfriamiento, en una ventanita aparte.\nClic: usarlo. Clic derecho: elegir otro de las bolsas para esa ranura (en combate el juego no deja cambiarlos: queda marcado y se cambia al salir). En gris, los que están en enfriamiento."))
	local ta = Buttons(Card(tp, L("Acciones"), ti, 92), {
		{ L("Mostrar / ocultar la ventana"), function() if H.Trinkets then H.Trinkets.Toggle() end end },
		{ L("Volver al centro"), function() if H.Trinkets then H.Trinkets.ResetPosition() end end, L("La pone otra vez en el medio de la pantalla, con su tamaño original.") },
	})
	Hint(ta, L("Atajo: /gh abalorios  ·  Se mueve arrastrándola y se agranda o achica desde la esquina."))

	if H.AutoInviteUI then H.AutoInviteUI.Build(ap) end
end

-- Claves viejas de pestaña (atajos y botones de engranaje) → pestaña y sección
local TAB_ALIAS = {
	tools = { "cd" }, cd = { "cd", "cd" }, ss = { "cd", "ss" },
	buffs = { "raid", "buffs" }, raid = { "raid" }, mana = { "raid", "mana" }, summon = { "raid", "summon" },
	auras = { "auras" }, auratrack = { "auras", "auratrack" }, pala = { "auras", "pala" }, trinkets = { "auras", "trinkets" },
	cons = { "pull", "cons" }, pull = { "pull" }, marks = { "pull", "marks" }, autoinv = { "autoinv" },
}

local function Refresh(f)
	f.testBtn:SetText(Tr.test and L("Apagar prueba") or L("Modo de prueba"))
	local want = H.toolsTab or "cd"
	local alias = TAB_ALIAS[want] or { "cd" }
	local tab, sec = alias[1], alias[2]
	if not f.panes[tab] then tab = "cd" end
	H.toolsTab = tab
	for _, b in ipairs(f.tabs) do
		local on = b.key == tab
		UI.TabState(b, on)
	end
	for key, pane in pairs(f.panes) do pane:SetShown(key == tab) end
	f.rc:Refresh()
	if f.smAuto then f.smAuto:Refresh() end
	if tab == "cd" and H.RaidWatch then H.RaidWatch.RefreshSSConfig(f.ssCard) end
	if tab == "pull" then
		f.markOn:Refresh()
		if not f.markText.edit:HasFocus() then f.markText:SetText(H.db.marks and H.db.marks.text or "") end
	end
	if tab == "autoinv" and H.AutoInviteUI then H.AutoInviteUI.Refresh(f.panes.autoinv) end
	if tab == "auras" and H.RaidWatch then
		H.RaidWatch.RefreshAuraConfig(f.secs.auratrack.frame)
		H.RaidWatch.RefreshPalaConfig(f.secs.pala.frame)
	end
	local pane = f.panes[tab]
	if pane.Fit then
		C_Timer.After(0, function()
			pane:Fit()
			C_Timer.After(0.15, function() pane:Fit() end)
			-- ir a la sección pedida (desde un atajo o un engranaje)
			local s = sec and want ~= tab and f.secs[sec]
			if s and s.frame:GetTop() and pane.child:GetTop() then
				local off = pane.child:GetTop() - s.frame:GetTop()
				pane:SetVerticalScroll(H.Clamp(off, 0, math.max(0, pane.child:GetHeight() - pane:GetHeight())))
			end
		end)
	end
end

UI.RegisterPage("raidtools", "Herramientas", "Interface\\Icons\\Spell_Nature_Rejuvenation", Build, Refresh, 45)
