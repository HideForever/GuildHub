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

-------------------------------------------------------------------------------
-- Página: categorías a la izquierda; cada opción con su explicación a la vista.
-------------------------------------------------------------------------------
local CATS = {
	{ key = "general", text = "General", icon = "Interface\\Icons\\INV_Misc_Gear_01" },
	{ key = "alerts", text = "Avisos y anuncios", icon = "Interface\\Icons\\INV_Misc_Horn_01" },
	{ key = "tips", text = "Carteles de objetos", icon = "Interface\\Icons\\INV_Misc_Note_02" },
	{ key = "raid", text = "Banda y botín", icon = "Interface\\Icons\\INV_Misc_Bag_10_Blue" },
	{ key = "council", text = "Consejo de botín", icon = "Interface\\Icons\\INV_Misc_Coin_17" },
	{ key = "guild", text = "Gremio", icon = "Interface\\Icons\\INV_Shirt_GuildTabard_01" },
	{ key = "data", text = "Datos", icon = "Interface\\Icons\\INV_Misc_Book_09" },
}
H.LT(CATS)

-- Casilla con su explicación debajo. Devuelve la casilla y la próxima altura libre.
local function Opt(pane, list, y, label, desc, get, set)
	local c = UI.Check(pane, label, get, set)
	c:SetPoint("TOPLEFT", 14, y)
	list[#list + 1] = c
	local d = UI.Text(pane, "GameFontDisableSmall", desc)
	d:SetPoint("TOPLEFT", 42, y - 22); d:SetWidth(560); d:SetJustifyH("LEFT")
	return c, y - 26 - math.max(14, d:GetStringHeight()) - 10
end

local function Title(pane, text, y)
	local t = UI.Text(pane, "GameFontNormal", text)
	t:SetPoint("TOPLEFT", 14, y)
	local line = pane:CreateTexture(nil, "ARTWORK")
	line:SetColorTexture(1, 0.82, 0.2, 0.25); line:SetHeight(1)
	line:SetPoint("TOPLEFT", 14, y - 16); line:SetPoint("RIGHT", pane, "RIGHT", -14, 0)
	return y - 28
end

local function Build(f)
	local hdr = UI.Header(f, L("Ajustes"))
	hdr:SetPoint("TOPLEFT", 4, -4)
	f.checks, f.drops = {}, {}
	-- categorías
	local nav = UI.Panel(f)
	nav:SetPoint("TOPLEFT", 0, -30); nav:SetPoint("BOTTOMLEFT", 0, 0); nav:SetWidth(180)
	f.catBtns, f.panes = {}, {}
	for i, c in ipairs(CATS) do
		local b = CreateFrame("Button", nil, nav)
		b:SetSize(172, 30)
		b:SetPoint("TOPLEFT", 4, -6 - (i - 1) * 32)
		b.sel = b:CreateTexture(nil, "BACKGROUND"); b.sel:SetAllPoints(); b.sel:SetColorTexture(UI.ACCENT[1], UI.ACCENT[2], UI.ACCENT[3], 0.2)
		b.hl = b:CreateTexture(nil, "HIGHLIGHT"); b.hl:SetAllPoints(); b.hl:SetColorTexture(1, 1, 1, 0.06)
		b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetSize(20, 20); b.icon:SetPoint("LEFT", 6, 0); b.icon:SetTexture(c.icon)
		b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
		b.text = UI.Text(b, "GameFontHighlight", c.text); b.text:SetPoint("LEFT", 32, 0); b.text:SetPoint("RIGHT", -4, 0); b.text:SetJustifyH("LEFT"); b.text:SetWordWrap(false)
		b:SetScript("OnClick", function() f.cat = c.key; UI.RefreshCurrent() end)
		b.key = c.key
		f.catBtns[#f.catBtns + 1] = b
		local pane = UI.Panel(f, 0.25)
		pane:SetPoint("TOPLEFT", nav, "TOPRIGHT", 8, 0); pane:SetPoint("BOTTOMRIGHT")
		f.panes[c.key] = pane
	end

	-- General
	local p, y = f.panes.general, -12
	y = Title(p, L("Ventana"), y)
	local t = UI.Text(p, "GameFontHighlight", L("Idioma / Language")); t:SetPoint("TOPLEFT", 14, y - 4)
	f.lang = UI.Dropdown(p, 240, function() return H.LANGS end, function() return H.db.lang or "auto" end, H.SetLanguage)
	f.lang:SetPoint("TOPLEFT", 200, y)
	y = y - 32
	t = UI.Text(p, "GameFontHighlight", L("Escala de la ventana")); t:SetPoint("TOPLEFT", 14, y - 4)
	f.scale = UI.Dropdown(p, 120, function() return SCALES end, function() return H.db.ui.scale or 1 end, function(v)
		H.db.ui.scale = v
		if GuildHubMainFrame then GuildHubMainFrame:SetScale(v) end
	end)
	f.scale:SetPoint("TOPLEFT", 200, y)
	y = y - 32
	t = UI.Text(p, "GameFontHighlight", L("Tema")); t:SetPoint("TOPLEFT", 14, y - 4)
	f.theme = UI.Dropdown(p, 240, function()
		local items = {}
		for _, k in ipairs(UI.THEME_ORDER) do items[#items + 1] = { value = k, text = L(UI.THEMES[k].name) } end
		return items
	end, function() return H.db.ui.theme or "classic" end, function(v)
		if (H.db.ui.theme or "classic") == v then return end
		H.db.ui.theme = v
		UI.Toast(L("Tema cambiado. Se aplica al recargar la interfaz (/reload)."))
	end)
	f.theme:SetPoint("TOPLEFT", 200, y)
	local rl = UI.Button(p, L("Recargar"), 90, 22, function() ReloadUI() end, L("Recarga la interfaz para aplicar el tema."))
	rl:SetPoint("LEFT", f.theme, "RIGHT", 8, 0)
	f.drops[#f.drops + 1] = f.theme
	f.drops[#f.drops + 1] = f.lang; f.drops[#f.drops + 1] = f.scale
	y = y - 40
	local _
	_, y = Opt(p, f.checks, y, L("Abrir el tablón al entrar al juego"), L("Al conectarte se abre GuildHub en el Inicio, con lo nuevo desde tu última visita."),
		function() return H.db.ui.openOnLogin end, function(v) H.db.ui.openOnLogin = v end)
	_, y = Opt(p, f.checks, y, L("Mostrar el icono en el minimapa"), L("Clic: abrir GuildHub. También se abre con /gh o desde el menú de addons del juego."),
		function() return H.IsMinimapShown() end, function(v) H.SetMinimapShown(v) end)
	_, y = Opt(p, f.checks, y, L("Animaciones suaves"), L("Las ventanas y las páginas aparecen con un fundido corto."),
		function() return H.db.ui.anim ~= false end, function(v) H.db.ui.anim = v and true or false end)
	y = Title(p, L("Ayuda y secciones"), y - 4)
	local tut = UI.Button(p, L("Ver tutorial"), 150, 24, function() H.Welcome.Open(1) end, L("Vuelve a abrir el asistente de bienvenida (especialización, profesiones y recorrido)."))
	tut:SetPoint("TOPLEFT", 14, y)
	local mods = UI.Button(p, L("Secciones..."), 150, 24, OpenModules, L("Elegí qué secciones de GuildHub usás: las que apagues desaparecen de la barra lateral."))
	mods:SetPoint("LEFT", tut, "RIGHT", 8, 0)
	local opt = UI.Button(p, L("Opciones del juego"), 150, 24, function() H.OpenOptions() end, L("Abre las opciones de GuildHub en el menú del juego."))
	opt:SetPoint("LEFT", mods, "RIGHT", 8, 0)
	local wn = UI.Button(p, L("Qué hay de nuevo"), 150, 24, function() if H.WhatsNew then H.WhatsNew.Show() end end, L("Lo nuevo de esta versión. También con /gh novedades."))
	wn:SetPoint("LEFT", opt, "RIGHT", 8, 0)

	-- Avisos y anuncios
	p, y = f.panes.alerts, -12
	y = Title(p, L("En la banda"), y)
	_, y = Opt(p, f.checks, y, L("Muertes en pantalla"), L("En banda o grupo, avisa en el centro de la pantalla cada vez que muere alguien. Las muertes seguidas van juntas."),
		function() return H.db.deathLocal ~= false end, function(v) H.db.deathLocal = v and true or false end)
	_, y = Opt(p, f.checks, y, L("Muertes en el chat de banda"), L("Las anuncia uno solo de los que tienen GuildHub (el líder primero), sin repetir."),
		function() return H.db.deathRaid ~= false end, function(v) H.db.deathRaid = v and true or false end)
	_, y = Opt(p, f.checks, y, L("Anunciar botín y reservas"), L("Como maestro despojador (o líder), al abrir un cadáver anuncia qué soltó y quién reservó cada objeto. Una vez por cadáver."),
		function() return H.Council and H.Council.Cfg().announceSR end, function(v) if H.Council then H.Council.Cfg().announceSR = v and true or false end end)
	_, y = Opt(p, f.checks, y, L("Abrir las tiradas con /rw"), L("La ventana de tiradas se abre sola cuando el líder, un asistente o el maestro despojador anuncia un objeto con aviso de banda."),
		function() return H.db.rollAuto ~= false end, function(v) H.db.rollAuto = v and true or false end)
	_, y = Opt(p, f.checks, y, L("Control de beneficios en cada chequeo de listos"), L("Muestra a quién le falta cada beneficio, frasco o comida cuando alguien lanza el chequeo de listos."),
		function() return H.db.trackers.readyCheck end, function(v) H.db.trackers.readyCheck = v end)
	y = Title(p, L("Jefes"), y - 4)
	_, y = Opt(p, f.checks, y, L("Ofrecer la guía del jefe"), L("Al entrar a una banda o al marcar a un jefe aparece un aviso para abrir su guía."),
		function() return H.db.guideAuto ~= false end, function(v) H.db.guideAuto = v and true or false end)

	-- Carteles de objetos
	p, y = f.panes.tips, -12
	y = Title(p, L("Qué agregar al cartel de cada objeto"), y)
	_, y = Opt(p, f.checks, y, L("Quién lo fabrica"), L("Los artesanos del gremio que saben hacerlo (conectados con color, desconectados en gris)."),
		function() return H.db.tipCraft ~= false end, function(v) H.db.tipCraft = v and true or false end)
	_, y = Opt(p, f.checks, y, L("Quién lo reservó"), L("Con la lista de reservas activa: quién lo reservó, cuántas veces, su especialización y su nota."),
		function() return H.db.tipRes ~= false end, function(v) H.db.tipRes = v and true or false end)
	_, y = Opt(p, f.checks, y, L("Quién lo tiene en su lista BiS"), L("Los del gremio que lo marcaron como BiS o como mejora (los que ya lo recibieron, en gris)."),
		function() return H.db.tipBis ~= false end, function(v) H.db.tipBis = v and true or false end)

	-- Banda y botín
	p, y = f.panes.raid, -12
	y = Title(p, L("Interfaz del juego"), y)
	_, y = Opt(p, f.checks, y, L("Ocultar la barra lateral de banda del juego"), L("La pestañita gris del borde izquierdo con las opciones de los marcos de banda. Se oculta en grupo y en banda, dentro y fuera de combate; los marcos de banda siguen igual."),
		function() return H.db.hideRaidBar end, function(v) H.db.hideRaidBar = v and true or nil; if H.ApplyRaidBar then H.ApplyRaidBar() end end)
	_, y = Opt(p, f.checks, y, L("Ocultar el seguimiento de misiones en bandas y mazmorras"), L("La lista de misiones y profesiones del costado de la pantalla. Vuelve sola al salir. Si entrás en combate, se esconde apenas termina."),
		function() return H.db.hideQuestTracker end, function(v) H.db.hideQuestTracker = v and true or nil; if H.ApplyQuestTracker then H.ApplyQuestTracker() end end)
	y = y - 6
	y = Title(p, L("Registro"), y)
	t = UI.Text(p, "GameFontHighlight", L("Botín a registrar")); t:SetPoint("TOPLEFT", 14, y - 4)
	f.quality = UI.Dropdown(p, 200, QualityItems, function() return H.db.lootMinQuality end, function(v) H.db.lootMinQuality = v end)
	f.quality:SetPoint("TOPLEFT", 200, y)
	y = y - 32
	t = UI.Text(p, "GameFontHighlight", L("Conservar historial")); t:SetPoint("TOPLEFT", 14, y - 4)
	f.keep = UI.Dropdown(p, 120, function() return KEEP end, function() return H.db.keepDays end, function(v) H.db.keepDays = v end)
	f.keep:SetPoint("TOPLEFT", 200, y)
	f.drops[#f.drops + 1] = f.quality; f.drops[#f.drops + 1] = f.keep
	y = y - 40
	_, y = Opt(p, f.checks, y, L("Inspeccionar a los del grupo sin GuildHub"), L("Fuera de combate y de a uno, lee equipo y talentos de los miembros del gremio de tu banda que no comparten sus datos, y los comparte con el gremio."),
		function() return H.db.autoInspect ~= false end, function(v) H.db.autoInspect = v and true or false end)
	if H.Logs and H.Logs.ENABLED then
		_, y = Opt(p, f.checks, y, L("Activar el registro de combate en bandas"), L("Enciende /combatlog al entrar a una banda y lo apaga al salir."),
			function() return H.db.autoCombatLog end, function(v) H.db.autoCombatLog = v and true or nil; if H.Logs then H.Logs.UpdateCombatLog() end end)
	end
	local note = UI.Text(p, "GameFontDisableSmall",
		L("Las estadísticas de cada jefe salen del medidor de daño integrado del juego: tiene que estar activado. Los registros de los editores se comparten con todo el gremio; los de los demás quedan sólo en su PC. Análisis y Progreso son sólo de bandas; el botín de mazmorras se guarda y se filtra en Botín."))
	note:SetPoint("TOPLEFT", 14, y - 4); note:SetWidth(580); note:SetJustifyH("LEFT")

	-- Consejo de botín (sus opciones de siempre, ahora acá)
	if H.CouncilUI and H.CouncilUI.BuildOptions then
		local cp = CreateFrame("Frame", nil, f.panes.council)
		cp:SetPoint("TOPLEFT", 6, -6); cp:SetPoint("BOTTOMRIGHT", -6, 6)
		f.councilPane = cp
		H.CouncilUI.BuildOptions(cp)
	end

	-- Gremio
	p, y = f.panes.guild, -12
	y = Title(p, L("Permisos del gremio"), y)
	t = UI.Text(p, "GameFontHighlight", L("Pueden editar")); t:SetPoint("TOPLEFT", 14, y - 4)
	f.rank = UI.Dropdown(p, 280, RankItems, function() return H.EditRank() end, function(v)
		if not H.IsGM() then return end
		H.Sync:Publish("settings", "main", { editRank = v })
		H.Print(L("Ahora pueden editar los rangos 0 a %d."), v)
	end)
	f.rank:SetPoint("TOPLEFT", 200, y)
	f.rankInfo = UI.Text(p, "GameFontDisableSmall")
	f.rankInfo:SetPoint("TOPLEFT", 14, y - 30); f.rankInfo:SetWidth(580); f.rankInfo:SetJustifyH("LEFT")
	y = y - 70
	y = Title(p, L("Enlaces del gremio"), y)
	t = UI.Text(p, "GameFontHighlight", L("Discord del gremio")); t:SetPoint("TOPLEFT", 14, y - 4)
	f.discord = UI.Edit(p, 260, 22, { max = 200, onEnter = function(v) H.SetGuildLink("discord", v) end })
	f.discord:SetPoint("TOPLEFT", 200, y)
	f.discordSave = UI.Button(p, L("Guardar"), 80, 22, function() H.SetGuildLink("discord", f.discord:GetText()) end)
	f.discordSave:SetPoint("LEFT", f.discord, "RIGHT", 8, 0)
	f.discordCopy = UI.Button(p, L("Copiar"), 80, 22, H.CopyGuildDiscord)
	f.discordCopy:SetPoint("LEFT", f.discordSave, "RIGHT", 6, 0)
	f.linksAll = UI.Button(p, L("Ver todos los enlaces"), 160, 22, function() UI.ShowLinks() end)
	f.linksAll:SetPoint("TOPLEFT", 200, y - 30)
	f.linksInfo = UI.Text(p, "GameFontDisableSmall")
	f.linksInfo:SetPoint("TOPLEFT", 14, y - 62); f.linksInfo:SetWidth(580); f.linksInfo:SetJustifyH("LEFT")

	-- Datos
	p, y = f.panes.data, -12
	y = Title(p, L("Sincronización"), y)
	local sync = UI.Button(p, L("Sincronizar ahora"), 170, 24, function() H:Fire("GH_FORCE_SYNC") end,
		L("Pide al gremio los datos que te falten (anuncios, eventos, cores, perfiles...)."))
	sync:SetPoint("TOPLEFT", 14, y)
	local st = UI.Text(p, "GameFontDisableSmall", L("Pide al gremio lo que te falte. Se hace solo al entrar; usalo si ves algo desactualizado."))
	st:SetPoint("LEFT", sync, "RIGHT", 10, 0); st:SetWidth(390); st:SetJustifyH("LEFT")
	y = y - 40
	y = Title(p, L("Limpieza"), y)
	local purge = UI.Button(p, L("Limpiar antiguos"), 170, 24, function()
		H.Sync.Purge(); H:Fire("GH_DATA_CHANGED"); H.Print(L("Datos antiguos eliminados."))
	end, L("Borra encuentros y botín más viejos que el período elegido, y eventos pasados."))
	purge:SetPoint("TOPLEFT", 14, y)
	local pt = UI.Text(p, "GameFontDisableSmall", L("Borra encuentros y botín más viejos que lo elegido en «Banda y botín», y eventos pasados."))
	pt:SetPoint("LEFT", purge, "RIGHT", 10, 0); pt:SetWidth(390); pt:SetJustifyH("LEFT")
	y = y - 34
	local reset = UI.Button(p, L("Borrar datos locales"), 170, 24, function()
		UI.Confirm(L("¿Borrar todos los datos de este gremio guardados en tu PC?\n(Se vuelven a descargar de los demás miembros.)"), function()
			local key = H.GuildKey()
			if key then H.db.guilds[key] = nil end
			H:Fire("GH_DATA_CHANGED")
			C_Timer.After(1, function() H:Fire("GH_FORCE_SYNC") end)
		end)
	end, L("No afecta a los demás: sólo tu copia local."))
	reset:SetPoint("TOPLEFT", 14, y)
	local rt = UI.Text(p, "GameFontDisableSmall", L("Sólo tu copia: se vuelve a descargar de los demás miembros. Pide confirmación."))
	rt:SetPoint("LEFT", reset, "RIGHT", 10, 0); rt:SetWidth(390); rt:SetJustifyH("LEFT")
	y = y - 44
	y = Title(p, L("Resumen"), y)
	f.about = UI.Text(p, "GameFontHighlightSmall")
	f.about:SetPoint("TOPLEFT", 14, y); f.about:SetWidth(580); f.about:SetJustifyH("LEFT"); f.about:SetSpacing(3)
end

local function Refresh(f)
	if H.settingsCat then f.cat = H.settingsCat; H.settingsCat = nil end
	f.cat = f.cat or "general"
	for _, b in ipairs(f.catBtns) do
		local on = b.key == f.cat
		b.sel:SetShown(on)
		if on then b.text:SetTextColor(1, 0.85, 0.4) else b.text:SetTextColor(0.9, 0.9, 0.9) end
	end
	for key, pane in pairs(f.panes) do pane:SetShown(key == f.cat) end
	for _, c in ipairs(f.checks) do c:Refresh() end
	for _, d in ipairs(f.drops) do d:Refresh() end
	if f.cat == "council" and f.councilPane and H.CouncilUI.RefreshOptions then H.CouncilUI.RefreshOptions(f.councilPane) end
	f.rank:Refresh()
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
	if f.cat == "data" then
		local g = H.G()
		local function Count(coll) local n = 0 for _, it in pairs(g[coll] or {}) do if type(it) == "table" and not it.del then n = n + 1 end end return n end
		f.about:SetText((L("Guardado: %d anuncios · %d eventos · %d cores · %d perfiles · %d encuentros · %d entregas de botín · %d listas BiS.\nComandos: /gh · /gh cd · /gh buffs · /gh inv · /gh guia · /gh sync · /gh help")):format(
			Count("board"), Count("events"), Count("rosters"), Count("profiles"), Count("raids"), Count("loot"), Count("bis")))
	end
end

UI.RegisterPage("settings", "Ajustes", "Interface\\Icons\\Trade_Engineering", Build, Refresh, 90)
H.LT(KEEP)

-------------------------------------------------------------------------------
-- Barra lateral de banda del juego (el administrador de marcos de banda): oculta en
-- grupo y en banda, dentro y fuera de combate. Se hace transparente (no se esconde el
-- marco en sí, así los marcos de banda siguen funcionando). Si el juego la vuelve a
-- mostrar, se la vuelve a dejar transparente al instante. El mouse se le quita fuera
-- de combate (en combate el juego no deja cambiarlo).
-------------------------------------------------------------------------------
local raidBarHidden, raidBarGuard, raidBarHooked, raidBarPending

local function RaidBarWanted()
	return H.db and H.db.hideRaidBar and (IsInGroup() or IsInRaid()) and true or false
end

local function RaidBarAlpha(m)
	raidBarGuard = true
	pcall(m.SetAlpha, m, raidBarHidden and 0 or 1)
	raidBarGuard = nil
end

function H.ApplyRaidBar()
	local m = CompactRaidFrameManager
	if not m then return end
	raidBarHidden = RaidBarWanted()
	if not raidBarHooked then
		raidBarHooked = true
		hooksecurefunc(m, "SetAlpha", function(self) if raidBarHidden and not raidBarGuard then RaidBarAlpha(self) end end)
		hooksecurefunc(m, "Show", function(self) if raidBarHidden then RaidBarAlpha(self) end end)
	end
	RaidBarAlpha(m)
	local c = CompactRaidFrameContainer
	if c and c.SetIgnoreParentAlpha then pcall(c.SetIgnoreParentAlpha, c, raidBarHidden) end
	if InCombatLockdown() then raidBarPending = true return end
	raidBarPending = nil
	if raidBarHidden and m.collapsed == false and CompactRaidFrameManager_Collapse then pcall(CompactRaidFrameManager_Collapse, m) end
	pcall(m.EnableMouse, m, not raidBarHidden)
	if m.toggleButton then pcall(m.toggleButton.EnableMouse, m.toggleButton, not raidBarHidden) end
end
for _, ev in ipairs({ "GROUP_ROSTER_UPDATE", "PLAYER_ENTERING_WORLD", "GROUP_LEFT", "GROUP_JOINED" }) do
	H:On(ev, function() C_Timer.After(0.5, H.ApplyRaidBar) end)
end
H:On("PLAYER_REGEN_ENABLED", function() if raidBarPending then H.ApplyRaidBar() end end)

-------------------------------------------------------------------------------
-- Seguimiento de misiones y profesiones del juego: oculto dentro de bandas y mazmorras.
-- Fuera de combate se esconde del todo; en combate (el juego no deja esconderlo) queda
-- transparente hasta salir.
-------------------------------------------------------------------------------
local questHidden, questHooked, questGuard, questPending

local function QuestTracker()
	return ObjectiveTrackerFrame or QuestWatchFrame or WatchFrame
end

local function QuestWanted()
	if not (H.db and H.db.hideQuestTracker) then return false end
	local inInst, itype = IsInInstance()
	return inInst and (itype == "raid" or itype == "party") or false
end

function H.ApplyQuestTracker()
	local t = QuestTracker()
	if not t then return end
	questHidden = QuestWanted()
	if not questHooked then
		questHooked = true
		hooksecurefunc(t, "Show", function(self)
			if not questHidden or questGuard then return end
			questGuard = true
			if InCombatLockdown() then pcall(self.SetAlpha, self, 0); questPending = true else pcall(self.Hide, self) end
			questGuard = nil
		end)
	end
	if InCombatLockdown() then
		if questHidden then pcall(t.SetAlpha, t, 0) end
		questPending = true
		return
	end
	questPending = nil
	questGuard = true
	if questHidden then
		pcall(t.Hide, t)
	else
		pcall(t.SetAlpha, t, 1)
		if t.wasHiddenByGH then pcall(t.Show, t) end
	end
	t.wasHiddenByGH = questHidden or nil
	questGuard = nil
end
for _, ev in ipairs({ "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA" }) do
	H:On(ev, function() C_Timer.After(1, H.ApplyQuestTracker) end)
end
H:On("PLAYER_REGEN_ENABLED", function() if questPending then H.ApplyQuestTracker() end end)
