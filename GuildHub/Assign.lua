-- GuildHub :: asignaciones por jefe, rotación de cooldowns, turnos de interrupción y marcas
--
-- Cada core guarda un plan por jefe (r.plans[clave]) que se comparte con el core:
--   rows  = { { t = "Tanque principal", w = "Juan, Pedro" }, ... }      (tareas)
--   cds   = { { at = 45, s = "Inervar", w = "Druida", to = "Sacerdote" } } (cooldowns por tiempo)
--   kicks = { "A", "B", "C" }, kt = "objetivo"                          (orden de interrupciones)
-- En la pelea cada uno ve sólo lo suyo; los cooldowns se avisan con cuenta desde el pull, sin
-- mensajes (durante el encuentro el juego no deja enviarlos).
local _, H = ...
local L = H.L
local Plain = H.Plain

local A = {}
H.Assign = A

-------------------------------------------------------------------------------
-- Texto <-> plan (se edita como texto: una línea por tarea)
-------------------------------------------------------------------------------
function A.PlanKey(encID, name)
	if tonumber(encID) then return "e:" .. tonumber(encID) end
	return "n:" .. (name or "?"):lower()
end

function A.RowsToText(rows)
	local out = {}
	for _, r in ipairs(rows or {}) do out[#out + 1] = (r.t or "") .. ": " .. (r.w or "") end
	return table.concat(out, "\n")
end

function A.TextToRows(text)
	local out = {}
	for line in (text or ""):gmatch("[^\n]+") do
		local t, w = line:match("^%s*(.-)%s*:%s*(.-)%s*$")
		if t and t ~= "" and w and w ~= "" then out[#out + 1] = { t = t, w = w }
		elseif H.Trim(line) ~= "" then out[#out + 1] = { t = H.Trim(line), w = "" } end
	end
	return out
end

local function FmtAt(s) return ("%d:%02d"):format(math.floor(s / 60), s % 60) end
A.FmtAt = FmtAt

function A.CdsToText(cds)
	local out = {}
	for _, c in ipairs(cds or {}) do
		out[#out + 1] = ("%s %s: %s%s"):format(FmtAt(c.at or 0), c.s or "?", c.w or "?", c.to and (" > " .. c.to) or "")
	end
	return table.concat(out, "\n")
end

-- "0:45 Inervar: Druida > Sacerdote"  (el "> objetivo" es opcional)
function A.TextToCds(text)
	local out, bad = {}, 0
	for line in (text or ""):gmatch("[^\n]+") do
		local m, s, spell, rest = line:match("^%s*(%d+):(%d%d)%s+(.-)%s*:%s*(.-)%s*$")
		if m then
			local who, to = rest:match("^(.-)%s*>%s*(.-)$")
			out[#out + 1] = { at = tonumber(m) * 60 + tonumber(s), s = spell, w = who or rest, to = (to and to ~= "") and to or nil }
		elseif H.Trim(line) ~= "" then
			bad = bad + 1
		end
	end
	table.sort(out, function(a, b) return a.at < b.at end)
	return out, bad
end

function A.KicksToText(k) return table.concat(k or {}, ", ") end
function A.TextToKicks(text)
	local out = {}
	for n in (text or ""):gmatch("[^,;]+") do
		n = H.Trim(n)
		if n ~= "" then out[#out + 1] = n end
	end
	return out
end

-------------------------------------------------------------------------------
-- ¿Una tarea me corresponde? Por nombre (con o sin reino), "G3" (mi grupo) o mi clase/rol.
-------------------------------------------------------------------------------
local function MyGroup()
	if not IsInRaid() then return 1 end
	for i = 1, GetNumGroupMembers() do
		local n, _, sub = GetRaidRosterInfo(i)
		if Plain(n) and H.FullName(Plain(n)) == H.Me() then return Plain(sub) end
	end
end

local function Mentions(text, name)
	if not text or not name then return false end
	local low = " " .. text:lower():gsub("[,;/%+&]", " ") .. " "
	local short = H.Short(name):lower()
	if low:find(" " .. short .. " ", 1, true) or low:find(" " .. short .. "-", 1, true) then return true end
	return false
end
A.Mentions = Mentions

local function IsMine(text)
	local me = H.Me()
	if Mentions(text, me) then return true end
	local g = MyGroup()
	if g and (" " .. (text or ""):lower() .. " "):find("[^%w]g" .. g .. "[^%w]") then return true end
	local low = " " .. (text or ""):lower():gsub("[,;]", " ") .. " "
	if low:find(" todos ", 1, true) or low:find(" everyone ", 1, true) or low:find(" all ", 1, true) then return true end
	return false
end
A.IsMine = IsMine

-------------------------------------------------------------------------------
-- Plan para el encuentro actual: el del core activo, o el de un core en el que estoy.
-------------------------------------------------------------------------------
function A.FindPlan(encID, name)
	local k1, k2 = A.PlanKey(encID), A.PlanKey(nil, name)
	-- jefes de la lista fija del planificador (clave «b:» según el mapa del jefe)
	local mk = H.BossMap and H.BossMap.MapFor and H.BossMap.MapFor(name)
	local k3 = mk and ("b:" .. mk)
	local best, bestCore
	local me = H.Me()
	for _, r in ipairs(H.Live("rosters")) do
		local p = r.plans and (r.plans[k1] or r.plans[k2] or (k3 and r.plans[k3]))
		if p then
			if r.id == H.activeCore then return p, r end
			if r.members and me and r.members[me] and not best then best, bestCore = p, r end
		end
	end
	return best, bestCore
end

-------------------------------------------------------------------------------
-- Ventana en la pelea: mis tareas, próximos cooldowns y turno de interrupción
-------------------------------------------------------------------------------
local fight          -- { plan, start, name, kickIdx, alerted = {}, warned = {} }
local frame, big

local function BigAlert(text)
	if not big then
		big = CreateFrame("Frame", nil, UIParent)
		big:SetSize(800, 60); big:SetPoint("TOP", 0, -180)
		big:SetFrameStrata("HIGH")
		big.text = big:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
		big.text:SetPoint("CENTER")
		big.text:SetShadowColor(0, 0, 0, 1); big.text:SetShadowOffset(2, -2)
		big:Hide()
	end
	big.text:SetText(text)
	big.until_ = GetTime() + 4
	big:Show()
	big:SetScript("OnUpdate", function(self)
		local left = self.until_ - GetTime()
		if left <= 0 then self:Hide(); self:SetScript("OnUpdate", nil) return end
		self:SetAlpha(left < 1 and left or 1)
	end)
	if PlaySound and SOUNDKIT and SOUNDKIT.RAID_WARNING then pcall(PlaySound, SOUNDKIT.RAID_WARNING) end
end
A.BigAlert = BigAlert

local function Frame()
	if frame then return frame end
	local UI = H.UI
	local f = CreateFrame("Frame", "GuildHubFightPlan", UIParent, "BackdropTemplate")
	f:SetSize(300, 160)
	f:SetPoint("RIGHT", -220, 60)
	f:SetFrameStrata("MEDIUM")
	f:SetMovable(true); f:EnableMouse(true); f:RegisterForDrag("LeftButton")
	f:SetClampedToScreen(true)
	f:SetScript("OnDragStart", f.StartMoving)
	f:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		local p, _, rp, x, y = self:GetPoint()
		H.db.fightPos = { p, rp, x, y }
	end)
	if H.db.fightPos then
		local p = H.db.fightPos
		f:ClearAllPoints(); f:SetPoint(p[1], UIParent, p[2], p[3], p[4])
	end
	UI.Backdrop(f, 0.85, 0.3)
	f.title = UI.Text(f, "GameFontNormal")
	f.title:SetPoint("TOPLEFT", 8, -6); f.title:SetPoint("RIGHT", -24, 0); f.title:SetJustifyH("LEFT")
	local close = CreateFrame("Button", nil, f)
	close:SetSize(16, 16); close:SetPoint("TOPRIGHT", -4, -4)
	close.t = close:CreateFontString(nil, "OVERLAY", "GameFontNormal"); close.t:SetPoint("CENTER"); close.t:SetText("×")
	close:SetScript("OnClick", function() f:Hide() end)
	f.mapBtn = H.UI.Button(f, L("Mapa"), 50, 16, function() if fight and fight.plan then H.BossMap.Show(fight.plan, fight.name, false) end end)
	f.mapBtn:SetPoint("RIGHT", close, "LEFT", -4, 0)
	f.mapBtn:Hide()
	f.text = UI.Text(f, "GameFontHighlightSmall")
	f.text:SetPoint("TOPLEFT", 8, -24); f.text:SetPoint("RIGHT", -8, 0); f.text:SetJustifyH("LEFT")
	f:Hide()
	frame = f
	return f
end

local function KickLine()
	local k = fight and fight.plan.kicks
	if not k or #k == 0 then return nil end
	local idx = ((fight.kickIdx or 1) - 1) % #k + 1
	local parts = {}
	for i = 0, math.min(#k, 4) - 1 do
		local n = k[(idx - 1 + i) % #k + 1]
		parts[#parts + 1] = i == 0 and ("|cffffd100" .. n .. "|r") or n
	end
	local mine = Mentions(k[idx], H.Me())
	return (mine and L("|cffff4040¡TE TOCA INTERRUMPIR!|r ") or L("Interrumpe: ")) .. table.concat(parts, " > ") ..
		(fight.plan.kt and fight.plan.kt ~= "" and ("  |cff888888(" .. fight.plan.kt .. ")|r") or ""), mine
end

local function Render()
	if not fight then return end
	local f = Frame()
	local now = GetTime() - fight.start
	local lines = {}
	for _, r in ipairs(fight.plan.rows or {}) do
		if IsMine(r.w) then lines[#lines + 1] = ("|cffffd100%s:|r %s"):format(r.t, r.w) end
	end
	if #lines == 0 and #(fight.plan.rows or {}) > 0 then lines[#lines + 1] = L("|cff888888Sin tareas a tu nombre en este jefe.|r") end
	-- próximos cooldowns (los míos resaltados)
	local shown = 0
	for _, c in ipairs(fight.plan.cds or {}) do
		local left = c.at - now
		if left > -3 and shown < 4 then
			shown = shown + 1
			local mine = IsMine(c.w)
			local txt = ("%s %s: %s%s"):format(left > 0 and FmtAt(math.floor(left + 0.5)) or L("ahora"), c.s, c.w, c.to and (" > " .. c.to) or "")
			lines[#lines + 1] = mine and ("|cff40ff40" .. txt .. "|r") or ("|cffaaaaaa" .. txt .. "|r")
		end
	end
	local kl = KickLine()
	if kl then lines[#lines + 1] = kl end
	f.title:SetText(("%s  |cff888888%s|r"):format(fight.name or "?", FmtAt(math.max(0, math.floor(now)))))
	f.text:SetText(table.concat(lines, "\n"))
	f:SetHeight(math.max(50, f.text:GetStringHeight() + 34))
	f:Show()
end

local function Tick()
	if not fight then return end
	local now = GetTime() - fight.start
	for i, c in ipairs(fight.plan.cds or {}) do
		if IsMine(c.w) then
			if not fight.warned[i] and c.at - now <= 5 and c.at - now > 0 then
				fight.warned[i] = true
				H.Print(L("%s en 5 s%s."), c.s, c.to and (" > " .. c.to) or "")
			end
			if not fight.alerted[i] and now >= c.at then
				fight.alerted[i] = true
				BigAlert(("|cff40ff40%s|r%s"):format(c.s, c.to and (" > " .. c.to) or "") .. L("  ¡ahora!"))
			end
		end
	end
	Render()
end

-- Turnos de interrupción: si el juego deja ver el registro de combate, avanza solo.
local cleu = CreateFrame("Frame")
cleu:SetScript("OnEvent", function()
	if not fight or not fight.plan.kicks or #fight.plan.kicks == 0 then return end
	local ok, _, sub, _, _, srcName = pcall(CombatLogGetCurrentEventInfo)
	if not ok or Plain(sub) ~= "SPELL_INTERRUPT" then return end
	srcName = Plain(srcName)
	if not srcName then return end
	local k = fight.plan.kicks
	for i, n in ipairs(k) do
		if Mentions(n, srcName) then
			fight.kickIdx = i + 1
			local _, mine = KickLine()
			if mine then BigAlert(L("|cffff4040¡Te toca interrumpir!|r")) end
			Render()
			return
		end
	end
end)

local ticker
function A.StartFight(plan, name, preview)
	if not plan then return end
	fight = { plan = plan, start = GetTime(), name = name, kickIdx = 1, alerted = {}, warned = {}, preview = preview }
	if ticker then ticker:Cancel() end
	ticker = H.Ticker(0.5, Tick)
	if plan.kicks and #plan.kicks > 0 then pcall(cleu.RegisterEvent, cleu, "COMBAT_LOG_EVENT_UNFILTERED") end
	Render()
	if frame then frame.mapBtn:SetShown(plan.map ~= nil and plan.map.m ~= nil and #plan.map.m > 0) end
	local _, mine = KickLine()
	if mine then BigAlert(L("|cffff4040¡Te toca interrumpir primero!|r")) end
end

function A.StopFight()
	fight = nil
	if ticker then ticker:Cancel(); ticker = nil end
	pcall(cleu.UnregisterEvent, cleu, "COMBAT_LOG_EVENT_UNFILTERED")
	if frame then C_Timer.After(8, function() if not fight and frame then frame:Hide() end end) end
end

H:On("ENCOUNTER_START", function(encounterID, encounterName)
	if H.db.fightPlan == false then return end
	local plan = A.FindPlan(Plain(encounterID), Plain(encounterName))
	if plan then A.StartFight(plan, Plain(encounterName)) end
end)
H:On("ENCOUNTER_END", function() if fight and not fight.preview then A.StopFight() end end)

-- Anuncia el plan en la banda (de a una línea, sin saturar el chat).
function A.Announce(plan, bossName)
	local ch = IsInRaid() and "RAID" or IsInGroup() and "PARTY"
	if not ch then H.Print(L("No estás en grupo.")) return end
	local lines = { ("[GuildHub] %s"):format(bossName or "?") }
	for _, r in ipairs(plan.rows or {}) do lines[#lines + 1] = ("%s: %s"):format(r.t, r.w) end
	for _, c in ipairs(plan.cds or {}) do lines[#lines + 1] = ("%s %s: %s%s"):format(FmtAt(c.at), c.s, c.w, c.to and (" > " .. c.to) or "") end
	if plan.kicks and #plan.kicks > 0 then lines[#lines + 1] = L("Interrupciones: ") .. table.concat(plan.kicks, " > ") end
	for i, l in ipairs(lines) do
		C_Timer.After((i - 1) * 0.35, function() H.SendChat(l, ch) end)
	end
end

-------------------------------------------------------------------------------
-- Marcas automáticas al pasar el mouse (líder o asistente)
-------------------------------------------------------------------------------
local ICONS = {
	estrella = 1, star = 1, circulo = 2, ["círculo"] = 2, circle = 2, diamante = 3, diamond = 3,
	triangulo = 4, ["triángulo"] = 4, triangle = 4, luna = 5, moon = 5, cuadrado = 6, square = 6,
	cruz = 7, cross = 7, x = 7, calavera = 8, skull = 8,
}
A.ICON_NAMES = { "Estrella", "Círculo", "Diamante", "Triángulo", "Luna", "Cuadrado", "Cruz", "Calavera" }

-- "Nombre del bicho: calavera, cruz" -> { [nombre en minúsculas] = { 8, 7 } }
function A.ParseMarks(text)
	local out, n = {}, 0
	for line in (text or ""):gmatch("[^\n]+") do
		local mob, icons = line:match("^%s*(.-)%s*:%s*(.-)%s*$")
		if mob and mob ~= "" then
			local list = {}
			for w in icons:gmatch("[^,;%s]+") do
				local i = tonumber(w) or ICONS[w:lower()]
				if i and i >= 1 and i <= 8 then list[#list + 1] = i end
			end
			if #list > 0 then out[mob:lower()] = list; n = n + 1 end
		end
	end
	return out, n
end

local parsedMarks, parsedFrom
local used = {}       -- [guid] = icono puesto por nosotros
local function CanMark()
	if IsInRaid() then return UnitIsGroupLeader("player") or UnitIsGroupAssistant("player") end
	return true
end

H:On("UPDATE_MOUSEOVER_UNIT", function()
	local cfg = H.db.marks
	if not cfg or not cfg.on or not cfg.text or cfg.text == "" then return end
	if not UnitExists("mouseover") or UnitIsPlayer("mouseover") or UnitIsDead("mouseover") or not UnitCanAttack("player", "mouseover") then return end
	if not CanMark() then return end
	if parsedFrom ~= cfg.text then parsedMarks, parsedFrom = A.ParseMarks(cfg.text), cfg.text end
	local name = Plain(UnitName("mouseover"))
	local list = name and parsedMarks[name:lower()]
	if not list then return end
	local guid = Plain(UnitGUID("mouseover"))
	if not guid or used[guid] or (GetRaidTargetIndex("mouseover") or 0) > 0 then return end
	-- primer ícono de la lista que no esté puesto en otro bicho
	local taken = {}
	for _, i in pairs(used) do taken[i] = true end
	for _, icon in ipairs(list) do
		if not taken[icon] then
			local ok = pcall(SetRaidTarget, "mouseover", icon)
			if ok then used[guid] = icon end
			return
		end
	end
end)

-- Al salir de combate (o con el botón) se olvidan las marcas puestas, para el próximo pull.
function A.ResetMarks() wipe(used) end
H:On("PLAYER_REGEN_ENABLED", function() C_Timer.After(2, function() if not InCombatLockdown() then wipe(used) end end) end)
