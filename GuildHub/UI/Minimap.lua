-- GuildHub :: icono en el minimapa (clic: abrir/cerrar, clic derecho: ajustes, arrastrar: mover)
local _, H = ...
local L = H.L
local UI = H.UI

local btn

local function Cfg()
	H.db.ui.minimap = H.db.ui.minimap or { hide = false, angle = 220 }
	return H.db.ui.minimap
end

local function UpdatePos()
	if not btn then return end
	local a = math.rad(Cfg().angle or 220)
	local r = (Minimap:GetWidth() / 2) + 10
	btn:ClearAllPoints()
	btn:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * r, math.sin(a) * r)
end

local function OnDragUpdate()
	local mx, my = Minimap:GetCenter()
	local cx, cy = GetCursorPosition()
	local s = Minimap:GetEffectiveScale()
	cx, cy = cx / s, cy / s
	Cfg().angle = math.deg(math.atan2(cy - my, cx - mx)) % 360
	UpdatePos()
end

local function Create()
	btn = CreateFrame("Button", "GuildHubMinimapButton", Minimap)
	btn:SetSize(31, 31)
	btn:SetFrameStrata("MEDIUM")
	btn:SetFrameLevel(8)
	btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	btn:RegisterForDrag("LeftButton")
	btn:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
	local bg = btn:CreateTexture(nil, "BACKGROUND")
	bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
	bg:SetSize(20, 20); bg:SetPoint("TOPLEFT", 7, -5)
	local icon = btn:CreateTexture(nil, "ARTWORK")
	icon:SetTexture("Interface\\Icons\\INV_Misc_Note_01")
	icon:SetSize(17, 17); icon:SetPoint("TOPLEFT", 7, -6)
	icon:SetTexCoord(0.05, 0.95, 0.05, 0.95)
	local border = btn:CreateTexture(nil, "OVERLAY")
	border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
	border:SetSize(53, 53); border:SetPoint("TOPLEFT")

	btn:SetScript("OnClick", function(_, button)
		if button == "RightButton" then UI.ShowPage("settings") else UI.Toggle() end
	end)
	btn:SetScript("OnDragStart", function(self)
		GameTooltip:Hide()
		self:SetScript("OnUpdate", OnDragUpdate)
	end)
	btn:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
	btn:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_LEFT")
		GameTooltip:AddLine("GuildHub", 1, 0.82, 0)
		GameTooltip:AddLine(L("Clic: abrir / cerrar"), 1, 1, 1)
		GameTooltip:AddLine(L("Clic derecho: ajustes"), 1, 1, 1)
		GameTooltip:AddLine(L("Arrastrar: mover el icono"), 0.7, 0.7, 0.7)
		GameTooltip:Show()
	end)
	btn:SetScript("OnLeave", function() GameTooltip:Hide() end)
	UpdatePos()
end

function H.IsMinimapShown() return not Cfg().hide end

function H.SetMinimapShown(show)
	Cfg().hide = not show
	if show then
		if not btn then Create() end
		UpdatePos()
		btn:Show()
	elseif btn then
		btn:Hide()
	end
end

H:On("GH_DB_READY", function()
	if Minimap then H.SetMinimapShown(not Cfg().hide) end
end)
