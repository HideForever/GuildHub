-- GuildHub :: tiradas de dados para repartir botín
--
-- Se abre con /gh dados, desde Botín, o sola cuando el líder, un asistente o el maestro
-- despojador enlaza un objeto en la banda. Cuenta sólo la PRIMERA tirada de cada jugador
-- (las repetidas se marcan) y separa los rangos (1-100, 1-99...). Muestra si el jugador
-- reservó el objeto y cuántas cosas ya recibió esta noche.
local _, H = ...
local L = H.L
local UI = H.UI
local Plain = H.Plain

local Rolls = {}
H.Rolls = Rolls

local session = nil   -- { item, id, start, dur, rolls = { [name] = { v, lo, hi, n, t } }, order = {}, closed }
local win

-------------------------------------------------------------------------------
-- Lectura de las tiradas del chat del sistema ("X tira los dados y obtiene 57 (1-100).")
-------------------------------------------------------------------------------
local rollPattern
local function RollPattern()
	if rollPattern then return rollPattern end
	local fmt = RANDOM_ROLL_RESULT or "%s rolls %d (%d-%d)"
	fmt = fmt:gsub("([%(%)%.%-%+%*%?%[%]%^%$])", "%%%1")
	fmt = fmt:gsub("%%s", "(.+)"):gsub("%%d", "(%%d+)")
	rollPattern = "^" .. fmt .. "$"
	return rollPattern
end

local function NightStart()
	-- la noche de banda empieza 6 h antes de ahora como mucho (o al primer jefe de hoy)
	return H.Now() - 6 * 3600
end

-- Cosas que ya recibió un jugador esta noche (historial de botín).
local function WonTonight(name)
	local n = 0
	local since = NightStart()
	for _, r in pairs(H.G().loot) do
		if type(r) == "table" and not r.del and r.w == name and (r.at or 0) > since then n = n + 1 end
	end
	return n
end

local function Reserved(name, id)
	if not id or not H.SR or not H.SR.Reservers then return false end
	local list = H.SR.Reservers(id)
	if not list then return false end
	local short = H.Short(name):lower()
	for _, p in ipairs(list) do
		if type(p) == "string" and H.Short(p):lower() == short then return true end
	end
	return false
end

-------------------------------------------------------------------------------
-- Sesión
-------------------------------------------------------------------------------
function Rolls.Start(item, dur)
	local id = item and tonumber(item:match("item:(%d+)"))
	session = { item = item, id = id, start = GetTime(), dur = dur or (H.db.rollDur or 15), rolls = {}, order = {} }
	Rolls.Show()
end

function Rolls.Close()
	if session then session.closed = true end
	if win and win:IsShown() then win:Update() end
end

-- Ganador: la tirada más alta del rango más alto (1-100 antes que 1-99...).
local function Sorted()
	local out = {}
	if not session then return out end
	for name, r in pairs(session.rolls) do
		out[#out + 1] = { name = name, v = r.v, lo = r.lo, hi = r.hi, n = r.n, late = r.late }
	end
	table.sort(out, function(a, b)
		if (a.late and 1 or 0) ~= (b.late and 1 or 0) then return not a.late end
		if a.hi ~= b.hi then return a.hi > b.hi end
		if a.v ~= b.v then return a.v > b.v end
		return a.name < b.name
	end)
	return out
end

local function Winner()
	local list = Sorted()
	local w = list[1]
	if not w or w.late then return nil end
	-- empate: avisar
	local tied = {}
	for _, r in ipairs(list) do if r.hi == w.hi and r.v == w.v and not r.late then tied[#tied + 1] = r.name end end
	return w, #tied > 1 and tied or nil
end

local function Channel(warning)
	if IsInRaid() then
		if warning and (UnitIsGroupLeader("player") or UnitIsGroupAssistant("player")) then return "RAID_WARNING" end
		return "RAID"
	elseif IsInGroup() then return "PARTY" end
end

function Rolls.Announce()
	if not session or not session.item then return end
	local ch = Channel(true)
	if not ch then H.Print(L("No estás en grupo.")) return end
	H.SendChat((L("Tirá por %s (%d s) — sólo cuenta la primera tirada")):format(session.item, session.dur), ch)
	session.start = GetTime()
	session.closed = nil
end

function Rolls.AnnounceWinner()
	local w, tied = Winner()
	if not session or not w then H.Print(L("Todavía no hay tiradas.")) return end
	local ch = Channel(true)
	if not ch then return end
	if tied then
		H.SendChat((L("Empate en %s entre %s (%d): vuelvan a tirar sólo ellos.")):format(session.item or "?", table.concat(tied, ", "), w.v), ch)
	else
		H.SendChat((L("%s gana %s con %d (%d-%d).")):format(H.Short(w.name), session.item or "?", w.v, w.lo, w.hi), ch)
	end
end

-------------------------------------------------------------------------------
-- Entregar con maestro despojador (botón de cada fila). Siempre pide confirmación
-- y entrega UNA copia por clic: si cayeron dos iguales, se vuelve a tocar para la otra.
-------------------------------------------------------------------------------
local function ItemID(link) return link and tonumber(link:match("item:(%d+)")) end

-- Ranura del cadáver abierto con ese objeto (primero el enlace exacto, después el mismo id).
local function LootSlotFor(item)
	local okN, n = pcall(GetNumLootItems)
	n = okN and Plain(n) or 0
	if n == 0 then return nil end
	local id, byId = ItemID(item)
	for slot = 1, n do
		local link = Plain(GetLootSlotLink(slot))
		if link then
			if link == item then return slot end
			if not byId and id and ItemID(link) == id then byId = slot end
		end
	end
	return byId
end

local function CandidateIndex(slot, name)
	local key = H.FullName(name)
	for ci = 1, 40 do
		local ok, cand = pcall(GetMasterLootCandidate, slot, ci)
		cand = ok and Plain(cand)
		if cand and H.FullName(cand) == key then return ci end
	end
end

local function IsMasterLooter()
	local ok, method = pcall(GetLootMethod)
	return ok and Plain(method) == "master"
end

-- ¿Se puede entregar ahora? Devuelve la ranura o nil y el motivo.
function Rolls.CanGive()
	if not session or not session.item then return nil, L("No hay objeto en la tirada.") end
	if not GiveMasterLoot or not GetMasterLootCandidate then return nil, L("El juego no permite entregar desde aquí.") end
	if not IsMasterLooter() then return nil, L("El botín no está en modo maestro despojador.") end
	local slot = LootSlotFor(session.item)
	if not slot then return nil, L("Abrí el botín del cuerpo que tiene este objeto.") end
	return slot
end

function Rolls.Give(name)
	local slot, why = Rolls.CanGive()
	if not slot then H.Print(why) return end
	if not CandidateIndex(slot, name) then
		H.Print(L("%s no puede recibir este objeto (no está cerca o no puede despojar ese cuerpo)."), H.Short(name))
		return
	end
	local item = session.item
	UI.Confirm((L("¿Entregar %s a %s?")):format(item, H.Short(name)), function()
		-- todo puede haber cambiado mientras estaba abierta la pregunta: volver a mirar
		if not session or session.item ~= item then return end
		local s2 = LootSlotFor(item)
		local ci = s2 and CandidateIndex(s2, name)
		if not ci then H.Print(L("No se pudo entregar: el objeto o el jugador ya no están disponibles.")) return end
		local ok = pcall(GiveMasterLoot, s2, ci)
		if ok then
			session.given = session.given or {}
			session.given[name] = (session.given[name] or 0) + 1
			if win and win:IsShown() then win:Update() end
		else
			H.Print(L("No se pudo entregar el objeto."))
		end
	end)
end

-------------------------------------------------------------------------------
-- Eventos
-------------------------------------------------------------------------------
H:On("CHAT_MSG_SYSTEM", function(msg)
	if not session or session.closed then return end
	msg = Plain(msg)
	if type(msg) ~= "string" then return end
	local name, v, lo, hi = msg:match(RollPattern())
	if not name then return end
	name = H.FullName(name)
	v, lo, hi = tonumber(v), tonumber(lo), tonumber(hi)
	if not name or not v then return end
	local r = session.rolls[name]
	if r then
		r.n = r.n + 1   -- tiró de nuevo: no cuenta
	else
		local late = session.dur > 0 and GetTime() - session.start > session.dur + 1
		session.rolls[name] = { v = v, lo = lo, hi = hi, n = 1, late = late }
	end
	if win and win:IsShown() then win:Update() end
end)

-- El líder, un asistente o el maestro despojador anuncia un objeto con /rw: tirada nueva.
local function FromLeader(author)
	if not IsInRaid() then return false end
	for i = 1, GetNumGroupMembers() do
		local name, rank = GetRaidRosterInfo(i)
		if Plain(name) and H.FullName(Plain(name)) == author then
			if (Plain(rank) or 0) > 0 then return true end
			local ok, _, _, raidIdx = pcall(GetLootMethod)
			if ok and raidIdx == i then return true end
			return false
		end
	end
	return false
end

local function OnRaidChat(msg, author)
	if H.db.rollAuto == false then return end
	msg, author = Plain(msg), H.FullName(Plain(author))
	if type(msg) ~= "string" or not author then return end
	local links = {}
	for link in msg:gmatch("|c[^|]+|Hitem:[^|]+|h[^|]*|h|r") do links[#links + 1] = link end
	if #links ~= 1 or not FromLeader(author) then return end
	-- es nuestro propio anuncio de la tirada en curso
	if session and session.item == links[1] and (author == H.Me() or GetTime() - session.start < 3) then return end
	Rolls.Start(links[1])
end
-- sólo con aviso de banda (/rw): enlazar un objeto en el chat normal no abre nada
H:On("CHAT_MSG_RAID_WARNING", OnRaidChat)

-- el botón «Entregar» se activa sólo con el botín del cuerpo abierto
local function LootChanged() if win and win:IsShown() then win:Update() end end
H:On("LOOT_OPENED", LootChanged)
H:On("LOOT_CLOSED", LootChanged)
H:On("LOOT_SLOT_CLEARED", LootChanged)

-------------------------------------------------------------------------------
-- Ventana
-------------------------------------------------------------------------------
local DURS = { { value = 10, text = "10 s" }, { value = 15, text = "15 s" }, { value = 20, text = "20 s" }, { value = 30, text = "30 s" }, { value = 0, text = "Sin límite" } }

local function Build()
	local w = UI.Window("GuildHubRolls", L("Tiradas de botín"), 480, 420)
	w.icon:SetTexture("Interface\\Buttons\\UI-GroupLoot-Dice-Up")
	w:SetFrameStrata("DIALOG")

	-- objeto (se puede hacer shift+clic en un objeto con el campo activo)
	w.itemBtn = CreateFrame("Button", nil, w)
	w.itemBtn:SetSize(32, 32); w.itemBtn:SetPoint("TOPLEFT", 12, -40)
	w.itemBtn.tex = w.itemBtn:CreateTexture(nil, "ARTWORK"); w.itemBtn.tex:SetAllPoints()
	w.itemBtn:SetScript("OnEnter", function(self)
		if not session or not session.item then return end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:SetHyperlink(session.item); GameTooltip:Show()
	end)
	w.itemBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
	w.item = UI.Edit(w, 250, 22, { max = 255, onEnter = function(t)
		if t:find("|Hitem:") then Rolls.Start(t:match("(|c[^|]+|Hitem:[^|]+|h[^|]*|h|r)") or t) end
	end })
	w.item:SetPoint("TOPLEFT", 52, -40)
	w.itemHint = UI.Text(w, "GameFontDisableSmall", L("Shift+clic en un objeto con este campo activo"))
	w.itemHint:SetPoint("TOPLEFT", 54, -64)
	w.dur = UI.Dropdown(w, 90, function() return DURS end, function() return H.db.rollDur or 15 end, function(v)
		H.db.rollDur = v
		if session then session.dur = v end
	end)
	w.dur:SetPoint("LEFT", w.item, "RIGHT", 8, 0)

	w.timer = UI.Text(w, "GameFontNormalLarge")
	w.timer:SetPoint("TOPLEFT", 14, -84)
	w.info = UI.Text(w, "GameFontDisableSmall", nil, "RIGHT")
	w.info:SetPoint("TOPRIGHT", -14, -90)

	local lp = UI.Panel(w)
	lp:SetPoint("TOPLEFT", 10, -108); lp:SetPoint("BOTTOMRIGHT", -10, 72)
	w.list = UI.List(lp, 20, function(row)
		row.rank = UI.Text(row, "GameFontDisableSmall"); row.rank:SetPoint("LEFT", 4, 0); row.rank:SetWidth(18)
		row.name = UI.Text(row, "GameFontHighlightSmall"); row.name:SetPoint("LEFT", 24, 0); row.name:SetWidth(112); row.name:SetWordWrap(false)
		-- lo que tiene puesto en esa ranura (dos en anillos, abalorios y armas de una mano)
		row.eq = {}
		for k = 1, 2 do
			local b = CreateFrame("Button", nil, row)
			b:SetSize(18, 18); b:SetPoint("LEFT", 138 + (k - 1) * 20, 0)
			b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetAllPoints()
			b:SetScript("OnEnter", function(self)
				GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
				if self.link then pcall(GameTooltip.SetHyperlink, GameTooltip, self.link)
				elseif self.empty then GameTooltip:SetText(L("No tiene nada en esa ranura"), 1, 1, 1)
				else GameTooltip:SetText(L("Sin datos de su equipo"), 1, 1, 1); GameTooltip:AddLine(L("No usa GuildHub y todavía no se lo inspeccionó."), 0.8, 0.8, 0.8, true) end
				GameTooltip:Show()
			end)
			b:SetScript("OnLeave", function() GameTooltip:Hide() end)
			b:SetScript("OnClick", function(self) if self.link and IsModifiedClick("CHATLINK") and ChatEdit_InsertLink then ChatEdit_InsertLink(self.link) end end)
			row.eq[k] = b
		end
		row.roll = UI.Text(row, "GameFontHighlight"); row.roll:SetPoint("LEFT", 182, 0); row.roll:SetWidth(36)
		row.range = UI.Text(row, "GameFontDisableSmall"); row.range:SetPoint("LEFT", 220, 0); row.range:SetWidth(50)
		row.give = UI.Button(row, L("Entregar"), 62, 18, function(self)
			local it = self:GetParent().item
			if it then Rolls.Give(it.name) end
		end)
		row.give:SetPoint("RIGHT", -2, 0)
		row.give:HookScript("OnEnter", function(self)
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetText(L("Entregar con maestro despojador"))
			local _, why = Rolls.CanGive()
			GameTooltip:AddLine(why or L("Entrega una copia; pide confirmación antes."), why and 1 or 0.8, why and 0.4 or 0.8, why and 0.4 or 0.8, true)
			GameTooltip:Show()
		end)
		row.give:HookScript("OnLeave", function() GameTooltip:Hide() end)
		row.extra = UI.BadgeRow(row, 15); row.extra:SetPoint("LEFT", 272, 0); row.extra:SetPoint("RIGHT", row.give, "LEFT", -4, 0)
	end, function(row, r)
		row.give:SetAlpha(Rolls.CanGive() and 1 or 0.4)
		local class = H.roster[r.name] and H.roster[r.name].class
		if not class then
			for i = 1, GetNumGroupMembers() do
				local n, _, _, _, _, cls = GetRaidRosterInfo(i)
				if Plain(n) and H.FullName(Plain(n)) == r.name then class = Plain(cls) break end
			end
		end
		row.rank:SetText(r.idx)
		row.name:SetText(H.ColorName(r.name, class))
		row.roll:SetText((r.late and "|cff777777" or (r.idx == 1 and "|cff40ff40" or "")) .. r.v .. "|r")
		row.range:SetText(("%d-%d"):format(r.lo, r.hi))
		local eq = session and session.id and H.Char.EquippedFor(r.name, session.id)
		local _, _, _, eqLoc = session and session.id and C_Item.GetItemInfoInstant and C_Item.GetItemInfoInstant(session.id)
		for k, b in ipairs(row.eq) do
			local e = eq and eq[k]
			if e then
				b.empty = nil
				b.link = e.link or ("item:%d:%d"):format(e.id, e.ench or 0)
				b.icon:SetTexture(C_Item.GetItemIconByID and C_Item.GetItemIconByID(e.id) or "Interface\\Icons\\INV_Misc_QuestionMark")
				b.icon:SetDesaturated(false); b:SetAlpha(1); b:Show()
			elseif k == 1 and session and session.id and H.Char.LOC_SLOTS[eqLoc or ""] then
				b.link = nil
				b.icon:SetTexture(eq and "Interface\\PaperDoll\\UI-Backpack-EmptySlot" or "Interface\\Icons\\INV_Misc_QuestionMark")
				b.empty = eq ~= nil
				b.icon:SetDesaturated(true); b:SetAlpha(0.5); b:Show()
			else
				b.link = nil; b:Hide()
			end
		end
		local who = session and session.id and H.Bis and H.Bis.Who(session.id)
		local isB, isU = false, false
		if who then
			for _, n in ipairs(who.b or {}) do if n == r.name then isB = true end end
			for _, n in ipairs(who.u or {}) do if n == r.name then isU = true end end
		end
		local B, parts = UI.BADGE, {}
		local given = session and session.given and session.given[r.name]
		if given then parts[#parts + 1] = { (L("entregado%s")):format(given > 1 and (" x" .. given) or ""), B.green } end
		if session and Reserved(r.name, session.id) then parts[#parts + 1] = { L("reservó"), B.gold } end
		if isB then parts[#parts + 1] = { L("BiS"), B.green } elseif isU then parts[#parts + 1] = { L("mejora"), B.blue } end
		local won = WonTonight(r.name)
		if won > 0 then parts[#parts + 1] = { (L("ya ganó %d")):format(won), B.orange } end
		if r.n > 1 then parts[#parts + 1] = { (L("tiró %d veces")):format(r.n), B.red } end
		if r.late then parts[#parts + 1] = { L("fuera de tiempo"), B.grey } end
		row.extra:Set(parts)
	end)
	w.list:SetPoint("TOPLEFT", 4, -4); w.list:SetPoint("BOTTOMRIGHT", -4, 4)
	w.empty = UI.Text(lp, "GameFontDisable", L("Esperando tiradas (/roll)..."), "CENTER"); w.empty:SetPoint("CENTER")

	local b1 = UI.Button(w, L("Anunciar tirada"), 124, 24, Rolls.Announce, L("Avisa en la banda (aviso de banda si sos líder o asistente) y arranca el tiempo."))
	b1:SetPoint("BOTTOMLEFT", 10, 40)
	local b2 = UI.Button(w, L("Cerrar tirada"), 110, 24, Rolls.Close, L("Las tiradas que lleguen después no cuentan."))
	b2:SetPoint("LEFT", b1, "RIGHT", 6, 0)
	local b3 = UI.Button(w, L("Anunciar ganador"), 140, 24, Rolls.AnnounceWinner)
	b3:SetPoint("LEFT", b2, "RIGHT", 6, 0)
	w.auto = UI.Check(w, L("Abrir sola cuando el líder anuncia un objeto con /rw"), function() return H.db.rollAuto ~= false end,
		function(v) H.db.rollAuto = v and true or false end)
	w.auto:SetPoint("BOTTOMLEFT", 12, 14)

	function w:Update()
		local s = session
		self.itemBtn.tex:SetTexture(s and s.id and C_Item.GetItemIconByID and C_Item.GetItemIconByID(s.id) or "Interface\\Buttons\\UI-GroupLoot-Dice-Up")
		if s and s.item and not self.item.edit:HasFocus() then self.item:SetText(s.item) end
		local list = Sorted()
		for i, r in ipairs(list) do r.idx = i end
		self.list:SetItems(list)
		self.empty:SetShown(#list == 0)
		local w1, tied = Winner()
		self.info:SetText(#list > 0 and (tied and (L("|cffffd100Empate: %s|r")):format(table.concat(tied, ", "))
			or w1 and (L("Gana: %s")):format(H.ColorName(w1.name)) or "") or "")
		self.dur:Refresh(); self.auto:Refresh()
	end

	local acc = 0
	w:SetScript("OnUpdate", function(self, e)
		acc = acc + e
		if acc < 0.2 then return end
		acc = 0
		local s = session
		if not s then self.timer:SetText(L("|cff888888Sin tirada: enlazá un objeto o anunciala.|r")) return end
		if s.closed then self.timer:SetText(L("|cffff4040Tirada cerrada|r")) return end
		if s.dur <= 0 then self.timer:SetText(L("|cff40ff40Tirada abierta|r")) return end
		local left = s.dur - (GetTime() - s.start)
		if left <= 0 then
			s.closed = true
			self:Update()
		else
			self.timer:SetText((L("Quedan |cffffd100%.0f s|r")):format(left))
		end
	end)
	w:SetScript("OnShow", function(self) self:Update() end)
	return w
end

function Rolls.Show()
	win = win or Build()
	win:Show()
	win:Update()
end

-- Shift+clic en un objeto con el campo de la ventana activo: lo pega ahí.
if hooksecurefunc and ChatEdit_InsertLink then
	hooksecurefunc("ChatEdit_InsertLink", function(link)
		if win and win:IsShown() and win.item.edit:HasFocus() and type(link) == "string" and link:find("|Hitem:") then
			win.item:SetText(link)
			Rolls.Start(link)
			win.item.edit:ClearFocus()
		end
	end)
end

H.LT(DURS)
