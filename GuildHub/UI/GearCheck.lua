-- GuildHub :: revisión de equipo de la banda (vista «Equipo» del control de beneficios)
--   Una fila por jugador con su nivel de objeto y las piezas que se encantan: verde si está
--   encantada, roja si no, gris «?» sin datos (o datos de hace mucho), vacía si no hay pieza.
--   Los datos salen de lo que comparte cada usuario de GuildHub y de las inspecciones; con la
--   vista abierta y fuera de combate se inspecciona de a uno a los que faltan (sólo a quienes
--   están al alcance), como la inspección suave de siempre.
local _, H = ...
local L = H.L
local UI = H.UI
local D = H.Data
local Plain = H.Plain

local GC = {}
H.GearCheck = GC

-- Ranuras que se revisan (las que se pueden encantar)
GC.SLOTS = {
	{ id = 1, name = "Cabeza", inv = "HeadSlot" }, { id = 3, name = "Hombros", inv = "ShoulderSlot" }, { id = 15, name = "Espalda", inv = "BackSlot" },
	{ id = 5, name = "Pecho", inv = "ChestSlot" }, { id = 9, name = "Muñecas", inv = "WristSlot" }, { id = 10, name = "Manos", inv = "HandsSlot" },
	{ id = 7, name = "Piernas", inv = "LegsSlot" }, { id = 8, name = "Pies", inv = "FeetSlot" }, { id = 16, name = "Mano derecha", inv = "MainHandSlot" },
	{ id = 17, name = "Mano izquierda", inv = "SecondaryHandSlot" }, { id = 18, name = "A distancia", inv = "RangedSlot" },
}
local OLD = 14 * 86400        -- dato viejo: se muestra como «?»
local REFRESH = 12 * 3600     -- dato que conviene volver a inspeccionar

GC.cache = {}                 -- [nombre] = { gear, il, at }: inspecciones de esta sesión

local function Ago(at)
	local s = math.max(0, H.Now() - (at or 0))
	if s < 3600 then return (L("hace %d min")):format(math.max(1, math.floor(s / 60))) end
	if s < 86400 then return (L("hace %d h")):format(math.floor(s / 3600)) end
	return (L("hace %d días")):format(math.floor(s / 86400))
end

local function GroupUnits()
	local out = {}
	if IsInRaid() then
		for i = 1, GetNumGroupMembers() do out[#out + 1] = "raid" .. i end
	else
		out[1] = "player"
		for i = 1, GetNumSubgroupMembers() do out[#out + 1] = "party" .. i end
	end
	return out
end

-- Mi equipo, leído en el momento
local function MyGear()
	local parts = {}
	for _, s in ipairs(GC.SLOTS) do
		local link = Plain(GetInventoryItemLink("player", s.id))
		local id, ench = link and link:match("item:(%d+):(%d*)")
		if id then parts[#parts + 1] = ("%d:%s:%s"):format(s.id, id, ench ~= "" and ench or "0") end
	end
	local il
	if GetAverageItemLevel then
		local ok, overall, equipped = pcall(GetAverageItemLevel)
		il = ok and (Plain(equipped) or Plain(overall)) or nil
		if il then il = math.floor(il * 10 + 0.5) / 10 end
	end
	return table.concat(parts, ","), il
end

-- El dato más nuevo de un jugador: gear, il, fecha
local function GearFor(name)
	if name == H.Me() then
		local g, il = MyGear()
		return g, il, H.Now()
	end
	local g, il, at
	local Char = H.Char
	if Char and Char.GearOf then
		local gg, ii, _, _, _, when = Char.GearOf(name)
		if gg and gg ~= "" then g, il, at = gg, ii, when or 0 end
	end
	local c = GC.cache[name]
	if c and (not g or (c.at or 0) > (at or 0)) then g, il, at = c.gear, c.il, c.at end
	return g, il, at
end

-- ¿Esa pieza se puede encantar? (lo sostenido en la mano izquierda y las reliquias no; a
-- distancia, sólo arcos, armas de fuego y ballestas de los cazadores)
local function Applies(slot, itemID, class)
	if not itemID then return true end
	local _, _, _, loc, _, classID, subID
	if C_Item and C_Item.GetItemInfoInstant then
		local ok, a, b, c, d, e, f, g = pcall(C_Item.GetItemInfoInstant, itemID)
		if ok then _, _, _, loc, _, classID, subID = a, b, c, d, e, f, g end
	end
	loc, classID, subID = Plain(loc), Plain(classID), Plain(subID)
	if slot == 17 then return loc ~= "INVTYPE_HOLDABLE" and loc ~= "INVTYPE_RELIC" end
	if slot == 18 then
		if class ~= "HUNTER" then return false end
		if loc == "INVTYPE_RELIC" or loc == "INVTYPE_THROWN" then return false end
		return classID == 2 and (subID == 2 or subID == 3 or subID == 18)
	end
	return true
end

local function ItemIcon(id)
	if not id then return nil end
	if C_Item and C_Item.GetItemIconByID then
		local ok, t = pcall(C_Item.GetItemIconByID, id)
		if ok and Plain(t) then return Plain(t) end
	end
	local ok, _, _, _, _, icon = pcall(C_Item.GetItemInfoInstant, id)
	return ok and Plain(icon) or nil
end

-- Una fila: { name, class, il, at, cells = { [i] = { id, ench, state } }, missing, nodata }
--   state: "ok", "no", "na" (no se encanta), "empty", "unknown"
local function BuildRow(name, class)
	local g, il, at = GearFor(name)
	local row = { name = name, class = class, il = il, at = at, cells = {}, missing = 0 }
	local fresh = g and g ~= "" and (H.Now() - (at or 0)) < OLD
	row.nodata = not fresh
	local parsed = fresh and H.Char.ParseGear(g) or {}
	for i, s in ipairs(GC.SLOTS) do
		local it = parsed[s.id]
		local cell = { slot = s.id }
		if not fresh then
			cell.state = "unknown"
		elseif not it then
			cell.state = "empty"
		else
			cell.id, cell.ench = it.id, it.ench
			if not Applies(s.id, it.id, class) then cell.state = "na"
			elseif (it.ench or 0) > 0 then cell.state = "ok"
			else cell.state = "no"; row.missing = row.missing + 1 end
		end
		row.cells[i] = cell
	end
	return row
end

local TEST = {
	{ "Aelin", "DRUID", 2 }, { "Borak", "WARRIOR", 0 }, { "Cira", "PRIEST", 1 }, { "Dorn", "PALADIN", 0 },
	{ "Fenn", "MAGE", 3 }, { "Gala", "WARLOCK", -1 }, { "Iria", "HUNTER", 1 },
}
local function TestRows()
	local out = {}
	for _, t in ipairs(TEST) do
		local row = { name = t[1], class = t[2], il = 60 + #t[1], at = H.Now() - 600, cells = {}, missing = math.max(0, t[3]), nodata = t[3] < 0 }
		for i, s in ipairs(GC.SLOTS) do
			local st = t[3] < 0 and "unknown" or (i <= t[3] and "no" or "ok")
			if s.id == 18 and t[2] ~= "HUNTER" then st = t[3] < 0 and "unknown" or "na" end
			row.cells[i] = { slot = s.id, state = st, id = st ~= "unknown" and 6948 or nil }
		end
		out[#out + 1] = row
	end
	return out
end

function GC.Rows()
	if H.Trackers and H.Trackers.test then return TestRows() end
	local out = {}
	if not IsInGroup() then
		local _, c = UnitClass("player")
		out[1] = BuildRow(H.Me(), Plain(c))
		return out
	end
	for _, u in ipairs(GroupUnits()) do
		local name = H.UnitFullName(u)
		local _, c = UnitClass(u)
		if name then out[#out + 1] = BuildRow(name, Plain(c)) end
	end
	table.sort(out, function(a, b)
		if a.missing ~= b.missing then return a.missing > b.missing end
		if a.nodata ~= b.nodata then return a.nodata end
		return a.name < b.name
	end)
	return out
end

function GC.Summary(rows)
	local miss, nodata = 0, 0
	for _, r in ipairs(rows) do
		if r.missing > 0 then miss = miss + 1 end
		if r.nodata then nodata = nodata + 1 end
	end
	if miss == 0 and nodata == 0 then return L("|cff40ff40Todos con todo encantado.|r") end
	return (L("|cffff6060%d|r con piezas sin encantar · |cffaaaaaa%d|r sin datos")):format(miss, nodata)
end

function GC.Announce(rows)
	local ch = IsInRaid() and "RAID" or (IsInGroup() and "PARTY")
	if not ch then return end
	local lines = {}
	for _, r in ipairs(rows) do
		if r.missing > 0 then
			local slots = {}
			for i, c in ipairs(r.cells) do if c.state == "no" then slots[#slots + 1] = L(GC.SLOTS[i].name) end end
			lines[#lines + 1] = ("%s: %s"):format(H.Short(r.name), table.concat(slots, ", "))
		end
	end
	if #lines == 0 then H.SendChat(L("[GuildHub] Todos tienen el equipo encantado."), ch) return end
	H.SendChat(L("[GuildHub] Sin encantar:"), ch)
	for i, l in ipairs(lines) do
		if i > 8 then H.SendChat((L("…y %d más")):format(#lines - 8), ch) break end
		H.SendChat(l, ch)
	end
end

function GC.CanAnnounce()
	if not IsInRaid() then return IsInGroup() end
	return Plain(UnitIsGroupLeader("player")) or Plain(UnitIsGroupAssistant("player")) or false
end

-------------------------------------------------------------------------------
-- Inspección de los que faltan, de a uno, sólo con la vista abierta y fuera de combate
-------------------------------------------------------------------------------
GC.active = false
local asked = {}      -- [nombre] = GetTime() del último pedido
local pending

local function Step()
	if not GC.active or H.CombatRestricted() or not IsInGroup() then return end
	if pending and GetTime() - pending.at > 6 then pending = nil end
	if pending then return end
	if InspectFrame and InspectFrame:IsShown() then return end
	if not (NotifyInspect and CanInspect) then return end
	local Char = H.Char
	if Char and Char.InspectBusy and Char.InspectBusy() then return end
	for _, u in ipairs(GroupUnits()) do
		if not Plain(UnitIsUnit(u, "player")) and Plain(UnitIsConnected(u)) and not Plain(UnitAffectingCombat(u)) then
			local name = H.UnitFullName(u)
			local _, _, at = GearFor(name)
			local stale = not at or (H.Now() - at) > REFRESH
			if name and stale and (not asked[name] or GetTime() - asked[name] > 300)
				and Plain(CanInspect(u)) and (not CheckInteractDistance or Plain(CheckInteractDistance(u, 1))) then
				local guid = Plain(UnitGUID(u))
				if guid then
					asked[name] = GetTime()
					pending = { guid = guid, unit = u, name = name, at = GetTime() }
					pcall(NotifyInspect, u)
					return
				end
			end
		end
	end
end
H.Ticker(4, Step)

H:On("INSPECT_READY", function(guid)
	guid = Plain(guid)
	if not pending or guid ~= pending.guid then return end
	local p = pending
	pending = nil
	local tries = 0
	local function Try()
		if Plain(UnitGUID(p.unit)) ~= guid or H.CombatRestricted() then return end
		local gear, il, complete = H.Char.ReadInspected(p.unit)
		if (not gear or not complete) and tries < 5 then
			tries = tries + 1
			C_Timer.After(1, Try)
			return
		end
		if gear then
			GC.cache[p.name] = { gear = gear, il = il, at = H.Now() }
			if GC.onChange then GC.onChange() end
		end
	end
	C_Timer.After(0.5, Try)
end)

-------------------------------------------------------------------------------
-- Vista dentro de la ventana del control de beneficios
-------------------------------------------------------------------------------
local CELL = 20
local function SlotTexture(s)
	if s.tex == nil then
		local ok, _, tex = pcall(GetInventorySlotInfo, s.inv)
		s.tex = ok and Plain(tex) or false
	end
	return s.tex or "Interface\\Icons\\INV_Misc_QuestionMark"
end
local STATE_COLOR = { ok = { 0.25, 0.9, 0.25 }, no = { 1, 0.2, 0.2 }, unknown = { 0.5, 0.5, 0.5 } }

local function CellEnter(self)
	local c = self.cell
	if not c then return end
	local row = self:GetParent().item
	GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
	local slotName = L(GC.SLOTS[self.index].name)
	if c.id then
		local ok = pcall(GameTooltip.SetHyperlink, GameTooltip, ("item:%d:%d"):format(c.id, c.ench or 0))
		if not ok then GameTooltip:SetText(slotName) end
	else
		GameTooltip:SetText(slotName, 1, 1, 1)
	end
	local msg = ({ ok = L("|cff40ff40Encantada|r"), no = L("|cffff4040Sin encantar|r"), na = L("|cff888888No se encanta|r"),
		empty = L("|cff888888Sin pieza en esta ranura|r"), unknown = L("|cff888888Sin datos (o de hace mucho)|r") })[c.state]
	GameTooltip:AddLine(msg)
	if row and row.at and c.state ~= "unknown" then GameTooltip:AddLine((L("Visto %s")):format(Ago(row.at)), 0.6, 0.6, 0.6) end
	if c.id then GameTooltip:AddLine(L("Shift+clic: enlazarlo en el chat"), 0.6, 0.6, 0.6) end
	GameTooltip:Show()
end

local function CellClick(self)
	local c = self.cell
	if not (c and c.id and IsShiftKeyDown()) then return end
	local _, link = C_Item.GetItemInfo(("item:%d:%d"):format(c.id, c.ench or 0))
	link = Plain(link)
	if link and ChatEdit_InsertLink then ChatEdit_InsertLink(link) end
end

function GC.Build(f, top)
	local view = CreateFrame("Frame", nil, f)
	view:SetPoint("TOPLEFT", 4, top); view:SetPoint("BOTTOMRIGHT", -4, 34)
	view.sum = UI.Text(view, "GameFontHighlightSmall", "")
	view.sum:SetPoint("TOPLEFT", 2, 0); view.sum:SetPoint("RIGHT", -2, 0); view.sum:SetJustifyH("LEFT")
	-- cabecera con las ranuras
	for i, s in ipairs(GC.SLOTS) do
		local h = view:CreateTexture(nil, "ARTWORK")
		h:SetSize(CELL - 4, CELL - 4)
		h:SetPoint("TOPLEFT", 152 + (i - 1) * CELL, -14)
		h:SetTexture(SlotTexture(s))
		h:SetAlpha(0.8)
	end
	view.list = UI.List(view, CELL + 2, function(row)
		row.name = UI.Text(row, "GameFontHighlightSmall", ""); row.name:SetPoint("LEFT", 2, 0); row.name:SetWidth(108); row.name:SetWordWrap(false)
		row.il = UI.Text(row, "GameFontDisableSmall", "", "RIGHT"); row.il:SetPoint("LEFT", 110, 0); row.il:SetWidth(34)
		row.cells = {}
		for i = 1, #GC.SLOTS do
			local b = CreateFrame("Button", nil, row)
			b:SetSize(CELL - 2, CELL - 2)
			b:SetPoint("LEFT", 150 + (i - 1) * CELL, 0)
			b.bg = b:CreateTexture(nil, "BACKGROUND"); b.bg:SetAllPoints(); b.bg:SetColorTexture(0, 0, 0, 0.5)
			b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetPoint("TOPLEFT", 1, -1); b.icon:SetPoint("BOTTOMRIGHT", -1, 1)
			b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
			b.mark = b:CreateTexture(nil, "OVERLAY"); b.mark:SetSize(7, 7); b.mark:SetPoint("BOTTOMRIGHT", 0, 0); b.mark:SetTexture(UI.WHITE)
			b.q = b:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall"); b.q:SetPoint("CENTER"); b.q:SetText("?")
			b.index = i
			b:SetScript("OnEnter", CellEnter)
			b:SetScript("OnLeave", function() GameTooltip:Hide() end)
			b:SetScript("OnClick", CellClick)
			row.cells[i] = b
		end
	end, function(row, r)
		row.name:SetText(H.ColorName(r.name, r.class))
		row.il:SetText(r.il and (r.nodata and "|cff888888" or "") .. ("%d"):format(r.il) or "")
		for i, b in ipairs(row.cells) do
			local c = r.cells[i]
			b.cell = c
			local st = c and c.state or "unknown"
			local tex = c and c.id and ItemIcon(c.id)
			if st == "empty" then tex = SlotTexture(GC.SLOTS[i]) end
			b.icon:SetTexture(tex)
			b.icon:SetShown(tex ~= nil and st ~= "unknown")
			b.icon:SetDesaturated(st == "na" or st == "empty")
			b.icon:SetAlpha((st == "na" or st == "empty") and 0.35 or 1)
			local col = STATE_COLOR[st]
			b.mark:SetShown(col ~= nil and st ~= "unknown")
			if col then b.mark:SetVertexColor(col[1], col[2], col[3]) end
			b.q:SetShown(st == "unknown")
		end
	end)
	view.list:SetPoint("TOPLEFT", 0, -30); view.list:SetPoint("BOTTOMRIGHT")
	function view:Update()
		local rows = GC.Rows()
		self.rows = rows
		self.sum:SetText(GC.Summary(rows))
		self.list:SetItems(rows)
	end
	view:SetScript("OnShow", function(self) GC.active = true; self:Update() end)
	view:SetScript("OnHide", function() GC.active = false end)
	GC.onChange = H.Debounce(0.5, function() if view:IsShown() then view:Update() end end)
	-- se actualiza solo cada tanto (lo mío y lo que llega del gremio)
	local acc = 0
	view:SetScript("OnUpdate", function(self, e)
		acc = acc + e
		if acc < 5 then return end
		acc = 0
		self:Update()
	end)
	return view
end
H.LT(GC.SLOTS)
