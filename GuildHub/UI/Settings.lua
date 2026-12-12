-- GuildHub :: ajustes (permisos del gremio, interfaz y datos)
local _, H = ...
local L = H.L
local UI = H.UI

local function QualityItems()
	local items = {}
	for q = 2, 5 do
		local c = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
		items[#items + 1] = { value = q, text = (c and c.hex or "") .. (_G["ITEM_QUALITY" .. q .. "_DESC"] or (L("Calidad ") .. q)) .. L("|r o mejor") }
	end
	return items
end
local KEEP = {
	{ value = 30, text = "30 días" }, { value = 90, text = "90 días" }, { value = 180, text = "180 días" },
	{ value = 365, text = "1 año" }, { value = 730, text = "2 años" },
}
local SCALES = {}
for _, s in ipairs({ 0.8, 0.9, 1, 1.1, 1.2 }) do SCALES[#SCALES + 1] = { value = s, text = ("%d%%"):format(math.floor(s * 100 + 0.5)) } end

local function RankItems()
	local names, n = H.RankNames()
	local items = {}
	for i = 1, n - 1 do
		items[#items + 1] = { value = i, text = (L("%s (rango %d) y superiores")):format(names[i] or "?", i) }
	end
	if #items == 0 then items[1] = { value = 1, text = L("Rango 1 y superiores") } end
	return items
end

-- Ventana para elegir qué secciones se usan.
local modsWin
local function OpenModules()
	if not modsWin then
		local w = UI.Window("GuildHubModules", L("Secciones de GuildHub"), 420, 470)
		w.info = UI.Text(w, "GameFontDisableSmall",
			L("Las secciones apagadas desaparecen de la barra lateral. Los datos del gremio se siguen recibiendo para no perderlos; además, sin Subasta no se leen precios y sin Análisis no se comparten tus registros."))
		w.info:SetPoint("TOPLEFT", 14, -40); w.info:SetWidth(392); w.info:SetJustifyH("LEFT")
		w.checks = {}
		local i = 0
		for _, p in ipairs(UI.AllPages()) do
			if not H.FIXED_PAGES[p.key] then
				local key = p.key
				local c = UI.Check(w, ("|T%s:14|t %s"):format(p.icon, L(p.label)), function() return H.ModuleOn(key) end, function(v) H.SetModule(key, v) end)
				c:SetPoint("TOPLEFT", 20 + (i % 2) * 196, -96 - math.floor(i / 2) * 26)
				w.checks[#w.checks + 1] = c
				i = i + 1
			end
		end
		w:SetHeight(120 + math.ceil(i / 2) * 26)
		modsWin = w
	end
	for _, c in ipairs(modsWin.checks) do c:Refresh() end
	modsWin:Show()
end

local function Section(f, text, y)
	local t = UI.Header(f, text)
	t:SetPoint("TOPLEFT", 4, y)
	return t
end

local function Row(f, label, y)
	local t = UI.Text(f, "GameFontNormal", label)
	t:SetPoint("TOPLEFT", 14, y)
	return t
end

local function Build(f)
	local y = -4
	Section(f, L("Permisos del gremio"), y)
	y = y - 30
	Row(f, L("Pueden editar"), y)
	f.rank = UI.Dropdown(f, 280, RankItems, function() return H.EditRank() end, function(v)
		if not H.IsGM() then return end
		H.Sync:Publish("settings", "main", { editRank = v })
		H.Print(L("Ahora pueden editar los rangos 0 a %d."), v)
	end)
	f.rank:SetPoint("TOPLEFT", 200, y + 4)
	f.rankInfo = UI.Text(f, "GameFontDisableSmall")
	f.rankInfo:SetPoint("TOPLEFT", 14, y - 24); f.rankInfo:SetWidth(720)

	y = y - 70
	Section(f, L("Enlaces del gremio"), y)
	y = y - 30
	Row(f, L("Discord del gremio"), y)
	f.discord = UI.Edit(f, 300, 22, { max = 200, onEnter = function(t) H.SetGuildLink("discord", t) end })
	f.discord:SetPoint("TOPLEFT", 200, y + 4)
	f.discordSave = UI.Button(f, L("Guardar"), 80, 22, function() H.SetGuildLink("discord", f.discord:GetText()) end)
	f.discordSave:SetPoint("LEFT", f.discord, "RIGHT", 8, 0)
	f.discordCopy = UI.Button(f, L("Copiar"), 80, 22, H.CopyGuildDiscord)
	f.discordCopy:SetPoint("LEFT", f.discordSave, "RIGHT", 6, 0)
	f.linksAll = UI.Button(f, L("Ver todos los enlaces"), 150, 22, function() UI.ShowLinks() end)
	f.linksAll:SetPoint("LEFT", f.discordCopy, "RIGHT", 6, 0)
	f.linksInfo = UI.Text(f, "GameFontDisableSmall")
	f.linksInfo:SetPoint("TOPLEFT", 14, y - 24); f.linksInfo:SetWidth(720)

	y = y - 60
	Section(f, L("Interfaz"), y)
	y = y - 30
	f.login = UI.Check(f, L("Abrir el tablón al entrar al juego"), function() return H.db.ui.openOnLogin end, function(v) H.db.ui.openOnLogin = v end)
	f.login:SetPoint("TOPLEFT", 14, y)
	f.minimap = UI.Check(f, L("Mostrar el icono en el minimapa"), function() return H.IsMinimapShown() end, function(v) H.SetMinimapShown(v) end)
	f.minimap:SetPoint("TOPLEFT", 380, y)
	y = y - 30
	Row(f, L("Escala de la ventana"), y)
	f.scale = UI.Dropdown(f, 120, function() return SCALES end, function() return H.db.ui.scale or 1 end, function(v)
		H.db.ui.scale = v
		if GuildHubMainFrame then GuildHubMainFrame:SetScale(v) end
	end)
	f.scale:SetPoint("TOPLEFT", 200, y + 4)
	y = y - 30
	Row(f, L("Idioma / Language"), y)
	f.lang = UI.Dropdown(f, 260, function() return H.LANGS end, function() return H.db.lang or "auto" end, H.SetLanguage)
	f.lang:SetPoint("TOPLEFT", 200, y + 4)
	local optBtn = UI.Button(f, L("Opciones del juego"), 150, 22, function() H.OpenOptions() end, L("Abre las opciones de GuildHub en el menú del juego."))
	optBtn:SetPoint("LEFT", f.lang, "RIGHT", 10, 0)
	local tutBtn = UI.Button(f, L("Ver tutorial"), 120, 22, function() H.Welcome.Open(1) end, L("Vuelve a abrir el asistente de bienvenida (especialización, profesiones y recorrido)."))
	tutBtn:SetPoint("LEFT", optBtn, "RIGHT", 8, 0)
	local modsBtn = UI.Button(f, L("Secciones..."), 110, 22, OpenModules, L("Elegí qué secciones de GuildHub usás: las que apagues desaparecen de la barra lateral."))
	modsBtn:SetPoint("LEFT", tutBtn, "RIGHT", 8, 0)

	y = y - 44
	Section(f, L("Registro de bandas y botín"), y)
	y = y - 30
	Row(f, L("Botín a registrar"), y)
	f.quality = UI.Dropdown(f, 200, QualityItems, function() return H.db.lootMinQuality end, function(v) H.db.lootMinQuality = v end)
	f.quality:SetPoint("TOPLEFT", 200, y + 4)
	y = y - 30
	Row(f, L("Conservar historial"), y)
	f.keep = UI.Dropdown(f, 120, function() return KEEP end, function() return H.db.keepDays end, function(v) H.db.keepDays = v end)
	f.keep:SetPoint("TOPLEFT", 200, y + 4)
	f.combatLog = UI.Check(f, L("Activar el registro de combate en bandas"), function() return H.db.autoCombatLog end, function(v)
		H.db.autoCombatLog = v and true or nil
		if H.Logs then H.Logs.UpdateCombatLog() end
	end, L("Enciende /combatlog al entrar a una banda y lo apaga al salir. Hace falta para el análisis detallado con la herramienta GuildHub Logs (tools\\GuildHub-Logs.html)."))
	f.combatLog:SetPoint("TOPLEFT", 440, y)
	f.combatLog:SetShown(H.Logs and H.Logs.ENABLED or false)   -- sólo sirve para el registro externo
	y = y - 26
	local note = UI.Text(f, "GameFontDisableSmall",
		L("Las estadísticas de cada jefe salen del medidor de daño integrado del juego: tiene que estar activado. Los registros de los editores se comparten con todo el gremio; los de los demás quedan sólo en su PC. Análisis y Progreso son sólo de bandas; el botín de mazmorras se guarda y se filtra en Botín."))
	note:SetPoint("TOPLEFT", 14, y); note:SetWidth(720)

	y = y - 50
	Section(f, L("Datos"), y)
	y = y - 32
	local sync = UI.Button(f, L("Sincronizar ahora"), 150, 24, function() H:Fire("GH_FORCE_SYNC") end,
		L("Pide al gremio los datos que te falten (anuncios, eventos, cores, perfiles...)."))
	sync:SetPoint("TOPLEFT", 14, y)
	local purge = UI.Button(f, L("Limpiar antiguos"), 150, 24, function()
		H.Sync.Purge(); H:Fire("GH_DATA_CHANGED"); H.Print(L("Datos antiguos eliminados."))
	end, L("Borra encuentros y botín más viejos que el período elegido, y eventos pasados."))
	purge:SetPoint("LEFT", sync, "RIGHT", 10, 0)
	local reset = UI.Button(f, L("Borrar datos locales"), 170, 24, function()
		UI.Confirm(L("¿Borrar todos los datos de este gremio guardados en tu PC?\n(Se vuelven a descargar de los demás miembros.)"), function()
			local key = H.GuildKey()
			if key then H.db.guilds[key] = nil end
			H:Fire("GH_DATA_CHANGED")
			C_Timer.After(1, function() H:Fire("GH_FORCE_SYNC") end)
		end)
	end, L("No afecta a los demás: sólo tu copia local."))
	reset:SetPoint("LEFT", purge, "RIGHT", 10, 0)

	y = y - 44
	f.about = UI.Text(f, "GameFontDisableSmall")
	f.about:SetPoint("TOPLEFT", 14, y); f.about:SetWidth(720)
end

local function Refresh(f)
	f.rank:Refresh(); f.login:Refresh(); f.minimap:Refresh(); f.scale:Refresh(); f.lang:Refresh(); f.quality:Refresh(); f.keep:Refresh(); f.combatLog:Refresh()
	if H.IsGM() then f.rank:Enable() else f.rank:Disable() end
	local admin = H.IsGM()
	local disc = H.GuildLinks().discord or ""
	if not f.discord.edit:HasFocus() then f.discord:SetText(disc) end
	f.discord.edit:EnableMouse(admin)
	if not admin then f.discord.edit:ClearFocus() end
	f.discordSave:SetShown(admin)
	f.discordCopy:SetEnabled(disc ~= "")
	f.linksInfo:SetText(admin
		and L("Los enlaces de soft reserve y raid planner son de cada evento: se cargan al crear o editar el evento en el Calendario.")
		or L("|cff888888Sólo el Maestro del gremio y los administradores cambian el Discord. Clic en Copiar para llevarte el enlace.|r"))
	local names = H.RankNames()
	local er = H.EditRank()
	local list = {}
	for i = 0, er do list[#list + 1] = names[i] or (L("Rango ") .. i) end
	f.rankInfo:SetText((L("Editores actuales: %s.  %s")):format(table.concat(list, ", "),
		H.IsAdmin() and L("|cff40ff40Sos administrador de GuildHub: podés cambiarlo.|r")
		or H.IsGM() and L("|cff40ff40Sos Maestro del gremio: podés cambiarlo.|r")
		or L("|cff888888Sólo el Maestro del gremio puede cambiar este ajuste.|r")))
	local g = H.G()
	local function Count(coll) local n = 0 for _, it in pairs(g[coll]) do if type(it) == "table" and not it.del then n = n + 1 end end return n end
	f.about:SetText((L("Guardado: %d anuncios · %d eventos · %d cores · %d perfiles · %d encuentros · %d entregas de botín.\nComandos: /gh · /gh cd · /gh buffs · /gh inv · /gh sync · /gh help")):format(
		Count("board"), Count("events"), Count("rosters"), Count("profiles"), Count("raids"), Count("loot")))
end

UI.RegisterPage("settings", "Ajustes", "Interface\\Icons\\Trade_Engineering", Build, Refresh, 90)
H.LT(KEEP)
