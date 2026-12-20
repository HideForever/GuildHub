-- GuildHub :: ventana principal y navegación
local _, H = ...
local L = H.L
local UI = H.UI

local pages, order = {}, {}
local main, current

-- Registra una página. build(frame) se llama una vez; refresh(frame) cada vez que cambian datos.
function UI.RegisterPage(key, label, icon, build, refresh, sort)
	pages[key] = { key = key, label = label, icon = icon, build = build, refresh = refresh, sort = sort or 50 }
	order[#order + 1] = key
	table.sort(order, function(a, b) return pages[a].sort < pages[b].sort end)
end

-- Páginas en orden (para el recorrido del asistente).
function UI.Pages()
	local out = {}
	for _, key in ipairs(order) do if H.ModuleOn(key) then out[#out + 1] = pages[key] end end
	return out
end

local function StatusText()
	local parts = {}
	if IsInGuild() then
		local gname = H.Plain((GetGuildInfo("player"))) or "?"
		parts[#parts + 1] = H.COLOR .. gname .. "|r"
		parts[#parts + 1] = (L("%d/%d conectados")):format(H.rosterOnline or 0, H.rosterCount or 0)
		parts[#parts + 1] = H.IsAdmin() and L("|cffd4a017Administrador|r") or H.CanEdit() and L("|cff40ff40Editor|r") or L("|cffaaaaaaMiembro|r")
	else
		parts[#parts + 1] = L("|cffff6060Sin gremio|r")
	end
	local q = H.Comm:Pending()
	if q > 0 then parts[#parts + 1] = (L("|cffffd100Enviando %d...|r")):format(q) end
	if H.MessagingLocked() then parts[#parts + 1] = L("|cffff8040Mensajería restringida (encuentro)|r") end
	if H.newerVersion then parts[#parts + 1] = (L("|cffff8040Hay una versión nueva (%s): actualizá en CurseForge|r")):format(H.newerVersion) end
	parts[#parts + 1] = "|cff666666v" .. H.version .. "|r"
	return table.concat(parts, "   ·   ")
end

-- Botones de la barra lateral: sólo las secciones activadas, sin huecos.
local NAV_H = 34
function UI.LayoutNav()
	if not main then return end
	local i = 0
	for _, key in ipairs(order) do
		local b = main.navButtons[key]
		if b then
			local on = H.ModuleOn(key)
			b:SetShown(on)
			if on then
				b:ClearAllPoints(); b:SetPoint("TOPLEFT", 4, -6 - i * NAV_H)
				i = i + 1
			end
		end
	end
	if current and not H.ModuleOn(current.key) then UI.ShowPage("home") end
end

local function Build()
	main = UI.Window("GuildHubMainFrame", "GuildHub", 1120, 720)
	main:SetScale(H.db.ui.scale or 1)
	main.title:SetText("GuildHub  |cff9a8a6a" .. H.version .. "|r")

	local nav = UI.Panel(main, 0.75)
	nav:SetPoint("TOPLEFT", 8, -38); nav:SetPoint("BOTTOMLEFT", 8, 30)
	nav:SetWidth(178)
	main.nav = nav
	main.navButtons = {}
	local navBg = nav:CreateTexture(nil, "BACKGROUND", nil, 2)
	navBg:SetPoint("TOPLEFT", 1, -1); navBg:SetPoint("BOTTOMRIGHT", -1, 1)
	UI.Gradient(navBg, "HORIZONTAL", 0.03, 0.03, 0.04, 0.6, 0.08, 0.07, 0.05, 0.3)

	local content = CreateFrame("Frame", nil, main)
	content:SetPoint("TOPLEFT", nav, "TOPRIGHT", 10, -2)
	content:SetPoint("BOTTOMRIGHT", -10, 32)
	main.content = content

	-- barra de estado inferior
	local foot = main:CreateTexture(nil, "BORDER")
	foot:SetPoint("BOTTOMLEFT", 1, 1); foot:SetPoint("BOTTOMRIGHT", -1, 1); foot:SetHeight(24)
	UI.Gradient(foot, "VERTICAL", 0.02, 0.02, 0.025, 1, 0.07, 0.065, 0.06, 1)
	local footLine = main:CreateTexture(nil, "ARTWORK")
	footLine:SetPoint("BOTTOMLEFT", foot, "TOPLEFT"); footLine:SetPoint("BOTTOMRIGHT", foot, "TOPRIGHT"); footLine:SetHeight(1)
	footLine:SetColorTexture(1, 1, 1, 0.06)
	local status = UI.Text(main, "GameFontDisableSmall")
	status:SetPoint("BOTTOMLEFT", 12, 8)
	main.status = status
	main.tutBtn = UI.Button(main, L("Tutorial"), 90, 20, function() if H.Tutorial then H.Tutorial.Open() end end,
		L("Explica la sección abierta paso a paso. Se puede saltar en cualquier momento."))
	main.tutBtn:SetPoint("BOTTOMRIGHT", -10, 3)

	for _, key in ipairs(order) do
		local p = pages[key]
		local b = CreateFrame("Button", nil, nav)
		b:SetSize(170, NAV_H - 2)
		b.sel = b:CreateTexture(nil, "BACKGROUND")
		b.sel:SetAllPoints()
		UI.Gradient(b.sel, "HORIZONTAL", UI.ACCENT[1], UI.ACCENT[2], UI.ACCENT[3], 0.30, UI.ACCENT[1], UI.ACCENT[2], UI.ACCENT[3], 0.02)
		b.sel:Hide()
		b.bar = b:CreateTexture(nil, "ARTWORK")
		b.bar:SetPoint("TOPLEFT"); b.bar:SetPoint("BOTTOMLEFT"); b.bar:SetWidth(3)
		b.bar:SetColorTexture(UI.ACCENT[1], UI.ACCENT[2], UI.ACCENT[3], 1)
		b.bar:Hide()
		b.iconBorder = b:CreateTexture(nil, "ARTWORK", nil, 1)
		b.iconBorder:SetSize(24, 24); b.iconBorder:SetPoint("LEFT", 9, 0)
		b.iconBorder:SetColorTexture(0, 0, 0, 0.8)
		b.icon = b:CreateTexture(nil, "ARTWORK", nil, 2)
		b.icon:SetSize(22, 22); b.icon:SetPoint("CENTER", b.iconBorder)
		b.icon:SetTexture(p.icon); b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
		b.text = UI.Text(b, "GameFontHighlight", L(p.label))
		b.text:SetPoint("LEFT", b.iconBorder, "RIGHT", 9, 0); b.text:SetPoint("RIGHT", -4, 0)
		b.text:SetWordWrap(false)
		local hl = b:CreateTexture(nil, "HIGHLIGHT")
		hl:SetAllPoints()
		UI.Gradient(hl, "HORIZONTAL", 1, 1, 1, 0.08, 1, 1, 1, 0)
		b:SetScript("OnClick", function() UI.ShowPage(key) end)
		main.navButtons[key] = b
	end
	UI.LayoutNav()

	main:SetScript("OnShow", function()
		H.RequestRoster()
		main.status:SetText(StatusText())
		if H.Welcome then H.Welcome.MaybeShow() end
	end)
	-- estado inferior, sólo mientras la ventana está abierta
	local acc = 0
	main:SetScript("OnUpdate", function(_, e)
		acc = acc + e
		if acc > 1 then acc = 0; main.status:SetText(StatusText()) end
	end)
end

function UI.ShowPage(key)
	if not main then Build() end
	local p = pages[key] or pages[order[1]]
	if not H.ModuleOn(p.key) then
		H.Print(L("La sección «%s» está desactivada (se activa en Ajustes)."), L(p.label))
		p = pages.home or pages[order[1]]
	end
	if not p.frame then
		p.frame = CreateFrame("Frame", nil, main.content)
		p.frame:SetAllPoints()
		p.build(p.frame)
	end
	local prevPage = current
	for k, other in pairs(pages) do
		if other.frame and k ~= p.key then other.frame:Hide() end
		local b = main.navButtons[k]
		if b then
			local on = k == p.key
			b.sel:SetShown(on); b.bar:SetShown(on)
			if on then b.text:SetTextColor(UI.T.sel[1], UI.T.sel[2], UI.T.sel[3]) else b.text:SetTextColor(0.9, 0.9, 0.9) end
		end
	end
	current = p
	H.db.ui.page = p.key
	main:Show()
	p.frame:Show()
	if prevPage ~= p then UI.FadeIn(p.frame, 0.12) end
	if p.refresh then p.refresh(p.frame) end
end

-- ¿Está abierta esa página ahora mismo?
function UI.IsPageShown(key)
	return main ~= nil and main:IsShown() and current ~= nil and current.key == key
end

function UI.PageFrame(key)
	local p = pages[key]
	return p and p.frame
end

function UI.Toggle(key)
	if main and main:IsShown() and (not key or (current and current.key == key)) then
		main:Hide()
	else
		UI.ShowPage(key or (H.db.ui.page or "home"))
	end
end

function UI.RefreshCurrent()
	if main and main:IsShown() and current and current.refresh and current.frame then
		current.refresh(current.frame)
	end
end

local QueueRefresh = H.Debounce(1, UI.RefreshCurrent)
-- Datos que llegan seguido (precios, materiales, registros, banco): sólo redibujan las
-- páginas que los muestran. Antes el Inicio se rehacía con cada uno y trababa.
local ONLY_FOR = {
	logs = { analysis = true, progress = true, fame = true },
	ah = { auction = true, crafters = true },
	mats = { auction = true, crafters = true },
	recipes = { crafters = true, profile = true, members = true },
	bank = { bank = true },
}
H:On("GH_DATA_CHANGED", function(coll)
	local only = coll and ONLY_FOR[coll]
	if only and not (current and only[current.key]) then return end
	QueueRefresh()
end)
H:On("GH_ROSTER_UPDATED", QueueRefresh)
H:On("GROUP_ROSTER_UPDATE", QueueRefresh)

H:On("GH_TOGGLE_MAIN", function(key)
	local alias = { anuncios = "home", inicio = "home", news = "home", member = "members", botin = "loot", ["botín"] = "loot", subasta = "auction", ah = "auction", guias = "guides", ["guías"] = "guides", fame = "fame", salon = "fame", cores = "rosters", herramientas = "raidtools", tools = "raidtools", invite = "raidtools", marks = "raidtools", log = "registry", settings = "settings", options = "settings", crafters = "crafters", bank = "bank", analysis = "analysis", miembros = "members", perfil = "profile", calendario = "calendar",
		roster = "rosters", raid = "raidtools", autoinv = "raidtools", invitar = "raidtools", analisis = "analysis", loot = "loot", ajustes = "settings",
		marcas = "raidtools", registro = "registry", artesanos = "crafters", progreso = "progress", fama = "fame", banco = "bank" }
	if key == "autoinv" or key == "invitar" or key == "invite" then H.toolsTab = "autoinv" end
	if key == "marcas" or key == "marks" then H.toolsTab = "marks" end
	UI.Toggle(key and (alias[key] or key))
end)

-- Siempre recibir con el menú principal al entrar al juego.
H:On("GH_READY", function(isInitialLogin)
	if isInitialLogin and H.db.ui.openOnLogin then
		C_Timer.After(3, function()
			if not InCombatLockdown() then UI.ShowPage("home") end
		end)
	end
end)

H:On("GH_MODULES", function() UI.LayoutNav() end)

-- Todas las páginas, también las desactivadas (para la ventana de secciones).
function UI.AllPages()
	local out = {}
	for _, key in ipairs(order) do out[#out + 1] = pages[key] end
	return out
end
