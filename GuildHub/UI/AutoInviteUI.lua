-- GuildHub :: configuración de auto-invitar
local _, H = ...
local L = H.L
local UI = H.UI

local WHO = {
	{ value = "guild", text = "Sólo miembros del gremio" },
	{ value = "guildfriends", text = "Gremio y amigos" },
	{ value = "all", text = "Cualquiera" },
}
local SIZES = {
	{ value = 5, text = "Grupo (5)" }, { value = 10, text = "Banda de 10" },
	{ value = 20, text = "Banda de 20" }, { value = 25, text = "Banda de 25" }, { value = 40, text = "Banda de 40" },
}

local function Build(f)
	local cfg = H.db.autoinv
	local hdr = UI.Header(f, L("Auto-invitar"))
	hdr:SetPoint("TOPLEFT", 4, -4)
	local info = UI.Text(f, "GameFontHighlight",
		L("Cuando alguien te susurra una de tus palabras clave, se lo invita al grupo automáticamente (si sos líder o asistente). Si el grupo se llena, puede convertirse en banda sola.\n|cff888888Durante un encuentro el juego oculta el texto de los susurros: esas invitaciones se ignoran.|r"))
	info:SetPoint("TOPLEFT", 4, -32); info:SetWidth(740)

	local y = -90
	f.enabled = UI.Check(f, L("Activado"), function() return cfg.enabled end, function(v) cfg.enabled = v end, L("También con /gh inv"))
	f.enabled:SetPoint("TOPLEFT", 4, y)

	y = y - 34
	local l1 = UI.Text(f, "GameFontNormal", L("Palabras clave")); l1:SetPoint("TOPLEFT", 4, y)
	f.keywords = UI.Edit(f, 320, 22, { max = 200, onChange = function(t) cfg.keywords = t end })
	f.keywords:SetPoint("TOPLEFT", 180, y + 4)
	local l1b = UI.Text(f, "GameFontDisableSmall", L("Separadas por comas. Ej.: inv, 123, invite")); l1b:SetPoint("LEFT", f.keywords, "RIGHT", 10, 0)

	y = y - 34
	f.exact = UI.Check(f, L("Mensaje exacto (si no, alcanza con que el susurro contenga la palabra)"),
		function() return cfg.exact end, function(v) cfg.exact = v end)
	f.exact:SetPoint("TOPLEFT", 4, y)

	y = y - 34
	local l2 = UI.Text(f, "GameFontNormal", L("Aceptar de")); l2:SetPoint("TOPLEFT", 4, y)
	f.who = UI.Dropdown(f, 220, function() return WHO end, function() return cfg.who end, function(v) cfg.who = v end)
	f.who:SetPoint("TOPLEFT", 180, y + 4)

	y = y - 34
	local l3 = UI.Text(f, "GameFontNormal", L("Tamaño máximo")); l3:SetPoint("TOPLEFT", 4, y)
	f.size = UI.Dropdown(f, 220, function() return SIZES end, function() return cfg.maxSize end, function(v) cfg.maxSize = v end)
	f.size:SetPoint("TOPLEFT", 180, y + 4)

	y = y - 34
	f.raid = UI.Check(f, L("Convertir en banda automáticamente al llenarse el grupo"),
		function() return cfg.autoRaid end, function(v) cfg.autoRaid = v end)
	f.raid:SetPoint("TOPLEFT", 4, y)

	y = y - 44
	local test = UI.Text(f, "GameFontNormal", L("Probar un mensaje")); test:SetPoint("TOPLEFT", 4, y)
	f.result = UI.Text(f, "GameFontHighlight")
	f.test = UI.Edit(f, 200, 22, { onChange = function(t)
		local text = H.Trim(t):lower()
		local hit = false
		for word in (cfg.keywords or ""):gmatch("[^,;]+") do
			word = H.Trim(word):lower()
			if word ~= "" and ((cfg.exact and text == word) or (not cfg.exact and text:find(word, 1, true))) then hit = true break end
		end
		f.result:SetText(text == "" and "" or (hit and L("|cff40ff40Invitaría|r") or L("|cffff6060No invitaría|r")))
	end })
	f.test:SetPoint("TOPLEFT", 180, y + 4)
	f.result:SetPoint("LEFT", f.test, "RIGHT", 10, 0)
end

local function Refresh(f)
	local cfg = H.db.autoinv
	f.enabled:Refresh(); f.exact:Refresh(); f.raid:Refresh()
	f.who:Refresh(); f.size:Refresh()
	if not f.keywords.edit:HasFocus() then f.keywords:SetText(cfg.keywords or "") end
end

-- Se muestra como pestaña dentro de "Herramientas" (Trackers.lua)
H.AutoInviteUI = { Build = Build, Refresh = Refresh }
H.LT(WHO); H.LT(SIZES)
