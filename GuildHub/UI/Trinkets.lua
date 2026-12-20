-- GuildHub :: ventana de abalorios
-- Tus dos abalorios con su enfriamiento. Clic: usarlo. Clic derecho: elegir otro de las
-- bolsas para esa ranura (en combate el juego no deja cambiarlos: se cambia al salir).
-- Se abre con /gh abalorios o desde Ajustes > General. Se mueve arrastrando.
local _, H = ...
local L = H.L
local Plain = H.Plain
local UI = H.UI

local T = {}
H.Trinkets = T
local SLOTS = { 13, 14 }
local frame, fly
local queued = {} -- [slot] = enlace a poner al salir de combate

local function DB()
	H.db.trinket = H.db.trinket or { shown = false }
	return H.db.trinket
end

local function BagTrinkets(exclude)
	local out = {}
	if not (C_Container and C_Container.GetContainerNumSlots) then return out end
	for bag = 0, 4 do
		for s = 1, (Plain(C_Container.GetContainerNumSlots(bag)) or 0) do
			local link = Plain(C_Container.GetContainerItemLink(bag, s))
			local id = link and tonumber(link:match("item:(%d+)"))
			if id and id ~= exclude then
				local _, _, _, loc = C_Item.GetItemInfoInstant(id)
				if loc == "INVTYPE_TRINKET" then out[#out + 1] = { id = id, link = link } end
			end
		end
	end
	table.sort(out, function(a, b) return (a.link:match("%[(.-)%]") or "") < (b.link:match("%[(.-)%]") or "") end)
	return out
end

local function Equip(link, slot)
	if InCombatLockdown() then
		queued[slot] = link
		H.Print(L("En combate no se pueden cambiar abalorios: se cambia al salir de combate."))
		T.Update()
		return
	end
	queued[slot] = nil
	if C_Item.EquipItemByName then C_Item.EquipItemByName(link, slot) elseif EquipItemByName then EquipItemByName(link, slot) end
end

local function Flyout(btn)
	if not fly then
		fly = CreateFrame("Frame", "GuildHubTrinketFly", UIParent, "BackdropTemplate")
		fly:SetFrameStrata("DIALOG")
		UI.Backdrop(fly, 0.95)
		fly.btns = {}
		fly:RegisterEvent("GLOBAL_MOUSE_DOWN")
		fly:SetScript("OnEvent", function(self) if self:IsShown() and not self:IsMouseOver() and not (self.owner and self.owner:IsMouseOver()) then self:Hide() end end)
		fly.empty = UI.Text(fly, "GameFontDisableSmall", L("No tenés otros abalorios en las bolsas."))
		fly.empty:SetPoint("CENTER")
	end
	local list = BagTrinkets()
	for _, b in ipairs(fly.btns) do b:Hide() end
	for i, it in ipairs(list) do
		local b = fly.btns[i]
		if not b then
			b = CreateFrame("Button", nil, fly)
			b:SetSize(32, 32)
			b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetAllPoints()
			b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
			b:SetScript("OnEnter", function(self)
				GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
				pcall(GameTooltip.SetHyperlink, GameTooltip, self.link)
				GameTooltip:AddLine(L("Clic: ponerlo en esta ranura"), 0.5, 0.8, 1)
				GameTooltip:Show()
			end)
			b:SetScript("OnLeave", function() GameTooltip:Hide() end)
			b:SetScript("OnClick", function(self) Equip(self.link, fly.slot); fly:Hide() end)
			fly.btns[i] = b
		end
		b.link = it.link
		b.icon:SetTexture(C_Item.GetItemIconByID(it.id))
		b:ClearAllPoints()
		b:SetPoint("TOPLEFT", 6 + ((i - 1) % 6) * 34, -6 - math.floor((i - 1) / 6) * 34)
		b:Show()
	end
	local cols, rows = math.max(1, math.min(6, #list)), math.max(1, math.ceil(#list / 6))
	fly:SetSize(#list == 0 and 230 or (12 + cols * 34 - 2), #list == 0 and 30 or (12 + rows * 34 - 2))
	fly.empty:SetShown(#list == 0)
	fly.slot, fly.owner = btn.slot, btn
	fly:ClearAllPoints()
	fly:SetPoint("BOTTOMLEFT", btn, "TOPLEFT", 0, 4)
	fly:Show()
end

local function Build()
	local f = CreateFrame("Frame", "GuildHubTrinkets", UIParent, "BackdropTemplate")
	local sz = DB().size
	f:SetSize(sz and sz[1] or 94, sz and sz[2] or 52)
	f:SetResizable(true)
	if f.SetResizeBounds then f:SetResizeBounds(70, 40, 330, 180) elseif f.SetMinResize then f:SetMinResize(70, 40); f:SetMaxResize(330, 180) end
	UI.Backdrop(f, 0.85)
	f:SetMovable(true); f:EnableMouse(true); f:RegisterForDrag("LeftButton"); f:SetClampedToScreen(true)
	f:SetScript("OnDragStart", f.StartMoving)
	f:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		local p, _, rp, x, y = self:GetPoint()
		DB().point = { p, rp, x, y }
	end)
	local pt = DB().point
	if pt then f:SetPoint(pt[1], UIParent, pt[2], pt[3], pt[4]) else f:SetPoint("CENTER") end
	f.btns = {}
	for i, slot in ipairs(SLOTS) do
		-- botón seguro: usar un abalorio es una acción protegida
		local b = CreateFrame("Button", "GuildHubTrinket" .. i, f, "SecureActionButtonTemplate")
		b:SetSize(38, 38)
		b:SetPoint("LEFT", 7 + (i - 1) * 42, 0)
		-- al soltar el clic (así arrastrar para mover no lo usa)
		b:RegisterForClicks("AnyUp")
		b:SetAttribute("useOnKeyDown", false)
		b:SetAttribute("type1", "macro")
		b:SetAttribute("macrotext1", "/use " .. slot)
		b.slot = slot
		b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetAllPoints()
		-- arrastrar desde un abalorio también mueve la ventana
		b:RegisterForDrag("LeftButton")
		b:SetScript("OnDragStart", function() if not InCombatLockdown() then f:StartMoving() end end)
		b:SetScript("OnDragStop", function() f:GetScript("OnDragStop")(f) end)
		b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
		b.cd = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
		b.cd:SetScript("OnCooldownDone", function() b.icon:SetDesaturated(false) end)
		b.cd:SetAllPoints()
		b.queue = b:CreateTexture(nil, "OVERLAY"); b.queue:SetSize(16, 16); b.queue:SetPoint("TOPRIGHT", 2, 2)
		b.queue:SetTexture("Interface\\Buttons\\UI-RefreshButton"); b.queue:Hide()
		b:HookScript("OnClick", function(self, button, down)
			if button == "RightButton" then Flyout(self) end
		end)
		b:SetScript("OnEnter", function(self)
			GameTooltip:SetOwner(self, "ANCHOR_TOP")
			if GetInventoryItemLink("player", self.slot) then GameTooltip:SetInventoryItem("player", self.slot)
			else GameTooltip:SetText(L("Ranura de abalorio vacía"), 1, 1, 1) end
			if queued[self.slot] then GameTooltip:AddLine((L("Al salir de combate: %s")):format(queued[self.slot]), 1, 0.82, 0) end
			GameTooltip:AddLine(L("Clic: usar · Clic derecho: cambiar · Arrastrá para moverla"), 0.5, 0.8, 1, true)
			GameTooltip:Show()
		end)
		b:SetScript("OnLeave", function() GameTooltip:Hide() end)
		f.btns[i] = b
	end
	-- esquina para agrandar o achicar (los abalorios se acomodan al tamaño)
	local grip = CreateFrame("Button", nil, f)
	grip:SetSize(14, 14); grip:SetPoint("BOTTOMRIGHT", -1, 1)
	grip:SetFrameLevel(f:GetFrameLevel() + 10)
	grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
	grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
	grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
	grip:SetScript("OnMouseDown", function() if not InCombatLockdown() then f:StartSizing("BOTTOMRIGHT") end end)
	grip:SetScript("OnMouseUp", function()
		f:StopMovingOrSizing()
		DB().size = { math.floor(f:GetWidth() + 0.5), math.floor(f:GetHeight() + 0.5) }
		local p, _, rp, x, y = f:GetPoint()
		DB().point = { p, rp, x, y }
	end)
	f.Layout = function(self)
		if InCombatLockdown() then return end
		local w, h = self:GetWidth(), self:GetHeight()
		local gap = 4
		local s = math.floor(math.min((w - 14 - gap) / 2, h - 14))
		local x0 = (w - (s * 2 + gap)) / 2
		for i, b in ipairs(self.btns) do
			b:SetSize(s, s)
			b:ClearAllPoints()
			b:SetPoint("LEFT", x0 + (i - 1) * (s + gap), 0)
		end
	end
	f:SetScript("OnSizeChanged", function(self) self:Layout() end)
	f:Layout()
	f:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
	f:RegisterEvent("BAG_UPDATE_COOLDOWN")
	f:RegisterEvent("PLAYER_REGEN_ENABLED")
	f:SetScript("OnEvent", function(_, ev)
		if ev == "PLAYER_REGEN_ENABLED" then
			for slot, link in pairs(queued) do Equip(link, slot) end
			if T.pendingShow ~= nil then T.SetShown(T.pendingShow) end
		end
		T.Update()
	end)
	f:Hide()
	return f
end

function T.Update()
	if not frame or not frame:IsShown() then return end
	for _, b in ipairs(frame.btns) do
		local id = Plain(GetInventoryItemID("player", b.slot))
		b.icon:SetTexture(id and C_Item.GetItemIconByID(id) or "Interface\\PaperDoll\\UI-PaperDoll-Slot-Trinket")
		local start, dur, on = GetInventoryItemCooldown("player", b.slot)
		start, dur = Plain(start) or 0, Plain(dur) or 0
		-- gris sólo si es de uso y está en enfriamiento (los pasivos y los listos, a color)
		b.icon:SetDesaturated(id ~= nil and on ~= 0 and dur > 1.5)
		if on ~= 0 and dur > 1.5 then b.cd:SetCooldown(start, dur) else b.cd:Clear() end
		b.queue:SetShown(queued[b.slot] ~= nil)
	end
end

function T.SetShown(show)
	if InCombatLockdown() then
		T.pendingShow = show
		H.Print(L("La ventana de abalorios se muestra u oculta al salir de combate."))
		return
	end
	T.pendingShow = nil
	frame = frame or Build()
	DB().shown = show and true or false
	frame:SetShown(show)
	T.Update()
end

function T.Toggle() T.SetShown(not (frame and frame:IsShown())) end
function T.IsShown() return DB().shown end

H:On("GH_READY", function()
	if DB().shown and not InCombatLockdown() then T.SetShown(true) end
end)

-- Volver al medio de la pantalla con el tamaño original.
function T.ResetPosition()
	if InCombatLockdown() then H.Print(L("La ventana de abalorios se muestra u oculta al salir de combate.")) return end
	DB().point, DB().size = nil, nil
	if frame then
		frame:ClearAllPoints()
		frame:SetPoint("CENTER")
		frame:SetSize(94, 52)
	end
	T.SetShown(true)
end
