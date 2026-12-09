-- GuildHub :: idioma y panel en Opciones › AddOns del juego
local _, H = ...
local L = H.L
local UI = H.UI

-- Cambia el idioma preferido; si cambia el idioma efectivo, ofrece recargar.
function H.SetLanguage(v)
	H.db.lang = v
	if H.ResolveLang(v) ~= H.lang then
		UI.Confirm(L("El idioma se aplica al recargar la interfaz. ¿Recargar ahora?"), function() ReloadUI() end)
	end
	if H.optionsPanel and H.optionsPanel.lang then H.optionsPanel.lang:Refresh() end
	UI.RefreshCurrent()
end

local category
local panel = CreateFrame("Frame")
panel:Hide()
H.optionsPanel = panel

local function BuildPanel()
	if panel.built then return end
	panel.built = true
	local icon = panel:CreateTexture(nil, "ARTWORK")
	icon:SetSize(40, 40); icon:SetPoint("TOPLEFT", 16, -16)
	icon:SetTexture("Interface\\Icons\\INV_Misc_Note_01"); icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	local title = UI.Header(panel, "GuildHub")
	title:SetPoint("TOPLEFT", icon, "TOPRIGHT", 10, -2)
	local ver = UI.Text(panel, "GameFontDisableSmall", "v" .. H.version)
	ver:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
	local desc = UI.Text(panel, "GameFontHighlightSmall",
		L("GuildHub se maneja desde su propia ventana: /gh. Acá podés elegir el idioma y abrirla."))
	desc:SetPoint("TOPLEFT", 16, -70); desc:SetPoint("RIGHT", -16, 0)

	local l1 = UI.Text(panel, "GameFontNormal", L("Idioma / Language"))
	l1:SetPoint("TOPLEFT", 16, -110)
	panel.lang = UI.Dropdown(panel, 260, function() return H.LANGS end, function() return H.db and H.db.lang or "auto" end, H.SetLanguage)
	panel.lang:SetPoint("TOPLEFT", 16, -130)

	panel.login = UI.Check(panel, L("Abrir el tablón al entrar al juego"),
		function() return H.db and H.db.ui.openOnLogin end, function(v) H.db.ui.openOnLogin = v end)
	panel.login:SetPoint("TOPLEFT", 16, -172)
	panel.minimap = UI.Check(panel, L("Mostrar el icono en el minimapa"),
		function() return H.db and H.IsMinimapShown() end, function(v) H.SetMinimapShown(v) end)
	panel.minimap:SetPoint("TOPLEFT", 320, -172)

	local open = UI.Button(panel, L("Abrir GuildHub"), 160, 26, function()
		if SettingsPanel and SettingsPanel:IsShown() and HideUIPanel then HideUIPanel(SettingsPanel) end
		UI.ShowPage((H.db and H.db.ui.page) or "home")
	end)
	open:SetPoint("TOPLEFT", 16, -206)
	local settings = UI.Button(panel, L("Ajustes"), 120, 26, function()
		if SettingsPanel and SettingsPanel:IsShown() and HideUIPanel then HideUIPanel(SettingsPanel) end
		UI.ShowPage("settings")
	end)
	settings:SetPoint("LEFT", open, "RIGHT", 8, 0)
	local tut = UI.Button(panel, L("Ver tutorial"), 120, 26, function()
		if SettingsPanel and SettingsPanel:IsShown() and HideUIPanel then HideUIPanel(SettingsPanel) end
		H.Welcome.Open(1)
	end)
	tut:SetPoint("LEFT", settings, "RIGHT", 8, 0)

	local cmds = UI.Text(panel, "GameFontDisableSmall", "/gh  ·  /gh config  ·  /gh cd  ·  /gh buffs  ·  /gh inv  ·  /gh links  ·  /gh sync  ·  /gh help")
	cmds:SetPoint("TOPLEFT", 16, -248)
end

panel:SetScript("OnShow", function()
	BuildPanel()
	panel.lang:Refresh(); panel.login:Refresh(); panel.minimap:Refresh()
end)

H:On("GH_DB_READY", function()
	if category then return end
	if Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory then
		local ok, cat = pcall(Settings.RegisterCanvasLayoutCategory, panel, "GuildHub")
		if ok and cat then
			category = cat
			pcall(Settings.RegisterAddOnCategory, cat)
		end
	elseif InterfaceOptions_AddCategory then
		panel.name = "GuildHub"
		InterfaceOptions_AddCategory(panel)
		category = panel
	end
end)

function H.OpenOptions()
	if category and Settings and Settings.OpenToCategory and category.GetID then
		Settings.OpenToCategory(category:GetID())
	elseif InterfaceOptionsFrame_OpenToCategory then
		InterfaceOptionsFrame_OpenToCategory(panel)
	else
		UI.ShowPage("settings")
	end
end
