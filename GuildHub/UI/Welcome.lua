-- GuildHub :: asistente de bienvenida (una vez por personaje, se puede omitir)
-- Pasos: idioma · especialización · profesiones · recorrido · configuración.
-- Todo lo que se elige acá se puede cambiar después (Mi perfil / Ajustes).
local _, H = ...
local L = H.L
local UI, D = H.UI, H.Data

local W = {}
H.Welcome = W

local win, steps, cur
local STEP_TITLES = {}

-- Clave del personaje: el GUID no cambia aunque cambie el formato del nombre.
local function CharKey()
	return H.Plain(UnitGUID("player")) or H.Me() or "?"
end

function W.IsDone()
	return H.db and H.db.welcome and H.db.welcome[CharKey()] == true
end

local function MarkDone()
	H.db.welcome = H.db.welcome or {}
	H.db.welcome[CharKey()] = true
end

-- Descripción corta de cada página para el recorrido.
local PAGE_INFO = {
	home = "Anuncios del gremio, próximos eventos y novedades desde tu última visita.",
	members = "Lista del gremio con clases, especializaciones, profesiones y filtros.",
	registry = "Historial de ingresos, bajas y ascensos; inactividad y lista negra.",
	profile = "Tu especialización, tu personaje principal y tus profesiones.",
	crafters = "Quién del gremio fabrica cada objeto; buscador de recetas.",
	calendar = "Eventos del gremio con inscripción (asisto, tarde, tentativo, no voy).",
	rosters = "Cores de banda: composición, grupos, invitaciones y avisos.",
	raidtools = "Cooldowns de banda, control de beneficios y auto-invitar por susurro.",
	analysis = "Estadísticas de cada jefe: DPS, sanación, muertes y comparaciones.",
	progress = "Progreso por jefe: intentos, victorias, tiempos y causas de muerte.",
	loot = "Historial de botín, asignaciones y listas de reservas.",
	bank = "Movimientos y oro del banco del gremio a lo largo del tiempo.",
	fame = "Rankings del gremio: nivel de objeto, botín, asistencia y más.",
	discord = "Mensajes que llegan desde Discord y publicación con un clic.",
	settings = "Permisos, idioma, escala, registro de bandas y datos.",
}
H.LT(PAGE_INFO)

-------------------------------------------------------------------------------
-- Pasos
-------------------------------------------------------------------------------
local function StepWelcome(f)
	local t = UI.Text(f, "GameFontHighlight",
		L("¡Bienvenido a GuildHub! En un minuto dejamos tu personaje listo para el gremio: tu especialización, tus profesiones y un repaso rápido de lo que podés hacer.") ..
		"\n\n" .. L("Podés omitir este asistente cuando quieras y volver a abrirlo con /gh tutorial o desde Ajustes."))
	t:SetPoint("TOPLEFT", 0, 0); t:SetPoint("RIGHT", 0, 0)
	local l = UI.Text(f, "GameFontNormal", L("Idioma / Language"))
	l:SetPoint("TOPLEFT", 0, -110)
	f.lang = UI.Dropdown(f, 280, function() return H.LANGS end, function() return H.db.lang or "auto" end, H.SetLanguage)
	f.lang:SetPoint("TOPLEFT", 0, -130)
	local who = UI.Text(f, "GameFontDisableSmall")
	who:SetPoint("TOPLEFT", 0, -172); who:SetPoint("RIGHT", 0, 0)
	f.who = who
	f.refresh = function()
		f.lang:Refresh()
		local _, class = UnitClass("player")
		who:SetText((L("Personaje: %s · %s")):format(H.ColorName(H.Me() or "?", class), D.CLASS_NAME[class] or "?"))
	end
end

local function StepSpec(f)
	local _, class = UnitClass("player")
	local t = UI.Text(f, "GameFontHighlight",
		L("¿Qué jugás con este personaje? Los oficiales lo usan para armar cores y el gráfico de roles. Se comparte con el gremio."))
	t:SetPoint("TOPLEFT"); t:SetPoint("RIGHT")
	local function specItems()
		local list = { { value = false, text = L("— Ninguna —") } }
		for _, s in ipairs(D.SPECS[class] or {}) do
			list[#list + 1] = { value = s.key, text = ("|T%s:14|t %s (%s)"):format(s.icon, s.name, D.ROLE_NAME[s.role]) }
		end
		return list
	end
	local l1 = UI.Text(f, "GameFontNormal", L("Especialización principal (MS)")); l1:SetPoint("TOPLEFT", 0, -50)
	f.main = UI.Dropdown(f, 300, specItems, function() local p = H.MyProfile() return p and p.main or false end,
		function(v) H.UpdateMyProfile({ main = v }) end)
	f.main:SetPoint("TOPLEFT", 0, -70)
	local l2 = UI.Text(f, "GameFontNormal", L("Especialización secundaria (OS)")); l2:SetPoint("TOPLEFT", 0, -104)
	f.off = UI.Dropdown(f, 300, specItems, function() local p = H.MyProfile() return p and p.off or false end,
		function(v) H.UpdateMyProfile({ off = v }) end)
	f.off:SetPoint("TOPLEFT", 0, -124)
	local l3 = UI.Text(f, "GameFontNormal", L("Si es un alter: personaje principal")); l3:SetPoint("TOPLEFT", 0, -158)
	f.alt = UI.Edit(f, 300, 22, { max = 48, onChange = function(t2) f.altText = H.Trim(t2) end })
	f.alt:SetPoint("TOPLEFT", 0, -178)
	local hint = UI.Text(f, "GameFontDisableSmall", L("Opcional. Escribí el nombre de tu personaje principal y Enter (o seguí con Siguiente)."))
	hint:SetPoint("TOPLEFT", 0, -206); hint:SetPoint("RIGHT")
	f.refresh = function()
		f.main:Refresh(); f.off:Refresh()
		local p = H.MyProfile()
		if p and not f.alt.edit:HasFocus() then f.alt:SetText(p.alt or "") end
	end
	f.leave = function()
		local p = H.MyProfile()
		if p and f.altText and f.altText ~= (p.alt or "") then H.UpdateMyProfile({ alt = f.altText }) end
	end
end

local function StepProfs(f)
	local t = UI.Text(f, "GameFontHighlight",
		L("Abrí una vez la ventana de cada una de tus profesiones (desde el libro de hechizos o la pestaña de profesiones). GuildHub lee tu nivel y tus recetas y las comparte con el gremio. Esta lista se actualiza sola."))
	t:SetPoint("TOPLEFT"); t:SetPoint("RIGHT")
	f.rows = {}
	for i, p in ipairs(D.PROFESSIONS) do
		local row = CreateFrame("Frame", nil, f)
		row:SetSize(560, 18)
		local col = (i - 1) % 2
		local line = math.floor((i - 1) / 2)
		row:SetPoint("TOPLEFT", col * 290, -66 - line * 22)
		row.icon = row:CreateTexture(nil, "ARTWORK"); row.icon:SetSize(16, 16); row.icon:SetPoint("LEFT")
		row.icon:SetTexture(p.icon); row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
		row.text = UI.Text(row, "GameFontHighlightSmall"); row.text:SetPoint("LEFT", 22, 0); row.text:SetWidth(260); row.text:SetWordWrap(false)
		row.prof = p
		f.rows[i] = row
	end
	local scan = UI.Button(f, L("Volver a leer"), 130, 22, function()
		if H.RefreshProfessions then H.RefreshProfessions() end
		local p = H.MyProfile()
		local list = H.ReadMyProfessions()
		if p and #list > 0 then
			local byId = {}
			for _, pr in ipairs(p.profs or {}) do byId[pr.id] = pr end
			for _, pr in ipairs(list) do byId[pr.id] = pr end
			local merged = {}
			for _, pr in pairs(byId) do merged[#merged + 1] = pr end
			p.profs = merged
			H.UpdateMyProfile({}, true)
		end
		if f.refresh then f.refresh() end
	end)
	scan:SetPoint("TOPLEFT", 0, -206)
	f.summary = UI.Text(f, "GameFontDisableSmall"); f.summary:SetPoint("LEFT", scan, "RIGHT", 10, 0); f.summary:SetPoint("RIGHT", f, "RIGHT")
	f.refresh = function()
		local p = H.MyProfile()
		local ranks = {}
		for _, pr in ipairs(p and p.profs or {}) do ranks[pr.id] = pr end
		local rec = H.G().recipes[H.Me()]
		local have, done = 0, 0
		for _, row in ipairs(f.rows) do
			local id = row.prof.id
			local pr = ranks[id]
			local str = rec and not rec.del and type(rec.p) == "table" and rec.p[id]
			local n = 0
			if type(str) == "string" then for _ in str:gmatch("[^,]+") do n = n + 1 end end
			if pr or n > 0 then
				have = have + 1
				local lvl = pr and pr.rank and pr.rank > 0 and ("|cffffffff%d|r/%d"):format(pr.rank, pr.max or 0) or "|cff888888?|r"
				if n > 0 then
					done = done + 1
					row.text:SetText(("|TInterface\\RaidFrame\\ReadyCheck-Ready:12|t %s  %s  |cff888888· %s|r"):format(row.prof.name, lvl, (L("%d recetas")):format(n)))
				else
					row.text:SetText(("|TInterface\\RaidFrame\\ReadyCheck-Waiting:12|t %s  %s  |cffffa040%s|r"):format(row.prof.name, lvl, L("abrí su ventana")))
				end
				row:SetAlpha(1)
			else
				row.text:SetText("|cff666666" .. row.prof.name .. "|r")
				row:SetAlpha(0.6)
			end
		end
		f.summary:SetText(have == 0 and L("Todavía no se detectó ninguna profesión: abrí sus ventanas.")
			or (L("%d de %d profesiones con recetas compartidas.")):format(done, have))
	end
end

local function StepTour(f)
	local t = UI.Text(f, "GameFontHighlight", L("Esto es lo que hay en GuildHub. Clic en una sección para ir directo."))
	t:SetPoint("TOPLEFT"); t:SetPoint("RIGHT")
	f.btns = {}
	local list = UI.Pages()
	for i, p in ipairs(list) do
		local b = CreateFrame("Button", nil, f)
		b:SetSize(282, 30)
		local col = (i - 1) % 2
		local line = math.floor((i - 1) / 2)
		b:SetPoint("TOPLEFT", col * 290, -26 - line * 31)
		local icon = b:CreateTexture(nil, "ARTWORK"); icon:SetSize(22, 22); icon:SetPoint("LEFT", 2, 0)
		icon:SetTexture(p.icon); icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
		local name = UI.Text(b, "GameFontNormalSmall", L(p.label)); name:SetPoint("TOPLEFT", 30, -1)
		local desc = UI.Text(b, "GameFontDisableSmall", PAGE_INFO[p.key] or ""); desc:SetPoint("TOPLEFT", 30, -13); desc:SetPoint("RIGHT", -2, 0)
		desc:SetWordWrap(false)
		local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints()
		UI.Gradient(hl, "HORIZONTAL", UI.ACCENT[1], UI.ACCENT[2], UI.ACCENT[3], 0.18, UI.ACCENT[1], UI.ACCENT[2], UI.ACCENT[3], 0)
		b:SetScript("OnEnter", function(self)
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:SetText(L(p.label), 1, 0.82, 0.4)
			GameTooltip:AddLine(PAGE_INFO[p.key] or "", 1, 1, 1, true); GameTooltip:Show()
		end)
		b:SetScript("OnLeave", function() GameTooltip:Hide() end)
		b:SetScript("OnClick", function() UI.ShowPage(p.key) end)
		f.btns[i] = b
	end
end

local function StepConfig(f)
	local t = UI.Text(f, "GameFontHighlight", L("Últimos ajustes. Todo se puede cambiar después en Ajustes o en Opciones › AddOns del juego."))
	t:SetPoint("TOPLEFT"); t:SetPoint("RIGHT")
	local y = -40
	local checks = {
		{ L("Abrir el tablón al entrar al juego"), function() return H.db.ui.openOnLogin end, function(v) H.db.ui.openOnLogin = v end },
		{ L("Abrir el control de beneficios en cada chequeo de listos"), function() return H.db.trackers.readyCheck end, function(v) H.db.trackers.readyCheck = v end },
		{ L("Avisarme (grupo, invitaciones, comercio, ingreso al gremio)"), function() return H.db.warnBans end, function(v) H.db.warnBans = v end },
		{ L("Auto-invitar por susurro (palabras: inv, 123)"), function() return H.db.autoinv.enabled end, function(v) H.db.autoinv.enabled = v end },
	}
	f.checks = {}
	for _, c in ipairs(checks) do
		local cb = UI.Check(f, c[1], c[2], c[3])
		cb:SetPoint("TOPLEFT", 2, y)
		f.checks[#f.checks + 1] = cb
		y = y - 26
	end
	y = y - 8
	local l = UI.Text(f, "GameFontNormal", L("Escala de la ventana")); l:SetPoint("TOPLEFT", 0, y)
	local scales = {}
	for _, s in ipairs({ 0.8, 0.9, 1, 1.1, 1.2 }) do scales[#scales + 1] = { value = s, text = ("%d%%"):format(math.floor(s * 100 + 0.5)) } end
	f.scale = UI.Dropdown(f, 120, function() return scales end, function() return H.db.ui.scale or 1 end, function(v)
		H.db.ui.scale = v
		if GuildHubMainFrame then GuildHubMainFrame:SetScale(v) end
	end)
	f.scale:SetPoint("TOPLEFT", 180, y + 4)
	y = y - 40
	local cmds = UI.Text(f, "GameFontDisableSmall",
		L("Comandos útiles: /gh (abrir) · /gh cd (cooldowns) · /gh buffs (beneficios) · /gh inv (auto-invitar) · /gh config (opciones) · /gh tutorial (este asistente)"))
	cmds:SetPoint("TOPLEFT", 0, y); cmds:SetPoint("RIGHT")
	f.refresh = function()
		for _, cb in ipairs(f.checks) do cb:Refresh() end
		f.scale:Refresh()
	end
end

-------------------------------------------------------------------------------
-- Ventana
-------------------------------------------------------------------------------
local BUILDERS = { StepWelcome, StepSpec, StepProfs, StepTour, StepConfig }
STEP_TITLES = { "Bienvenida", "Tu especialización", "Tus profesiones", "Recorrido", "Configuración" }
H.LT(STEP_TITLES)

local function Show(i)
	if steps[cur] and steps[cur].leave then steps[cur].leave() end
	cur = i
	for k, s in ipairs(steps) do s:SetShown(k == i) end
	local s = steps[i]
	if s.refresh then s.refresh() end
	win.stepTitle:SetText(STEP_TITLES[i])
	win.counter:SetText(("%d / %d"):format(i, #steps))
	for k, dot in ipairs(win.dots) do
		if k == i then dot:SetColorTexture(UI.ACCENT[1], UI.ACCENT[2], UI.ACCENT[3], 1)
		elseif k < i then dot:SetColorTexture(UI.ACCENT[1] * 0.6, UI.ACCENT[2] * 0.6, UI.ACCENT[3] * 0.6, 1)
		else dot:SetColorTexture(0.3, 0.3, 0.33, 1) end
	end
	win.back:SetShown(i > 1)
	win.next:SetText(i == #steps and L("¡Listo!") or L("Siguiente"))
end

local function Build()
	win = UI.Window("GuildHubWelcomeFrame", L("Bienvenida a GuildHub"), 640, 440)
	win:SetFrameStrata("DIALOG")
	win.stepTitle = UI.Header(win, "")
	win.stepTitle:SetPoint("TOPLEFT", 24, -44)
	win.counter = UI.Text(win, "GameFontDisableSmall", nil, "RIGHT")
	win.counter:SetPoint("TOPRIGHT", -20, -48)
	local body = CreateFrame("Frame", nil, win)
	body:SetPoint("TOPLEFT", 20, -76); body:SetPoint("BOTTOMRIGHT", -20, 52)
	steps = {}
	for i, b in ipairs(BUILDERS) do
		local f = CreateFrame("Frame", nil, body)
		f:SetAllPoints()
		f:Hide()
		b(f)
		steps[i] = f
	end
	-- puntos de progreso
	win.dots = {}
	for i = 1, #steps do
		local d = win:CreateTexture(nil, "ARTWORK")
		d:SetSize(22, 4)
		d:SetPoint("BOTTOM", win, "BOTTOM", (i - (#steps + 1) / 2) * 28, 40)
		win.dots[i] = d
	end
	win.skip = UI.Button(win, L("Omitir"), 100, 24, function()
		MarkDone(); win:Hide()
		H.Print(L("Asistente omitido. Abrilo cuando quieras con /gh tutorial."))
	end, L("No se vuelve a mostrar en este personaje. Podés abrirlo con /gh tutorial."))
	win.skip:SetPoint("BOTTOMLEFT", 16, 10)
	win.next = UI.Button(win, L("Siguiente"), 120, 24, function()
		if cur < #steps then Show(cur + 1) else
			if steps[cur].leave then steps[cur].leave() end
			MarkDone(); win:Hide()
			H.Print(L("¡Listo! Todo esto se puede cambiar después en Mi perfil y Ajustes."))
			UI.ShowPage("home")
		end
	end)
	win.next:SetPoint("BOTTOMRIGHT", -16, 10)
	win.back = UI.Button(win, L("Atrás"), 100, 24, function() if cur > 1 then Show(cur - 1) end end)
	win.back:SetPoint("RIGHT", win.next, "LEFT", -8, 0)
	-- cerrar con la X también cuenta como omitir
	win:HookScript("OnHide", function() if not W.IsDone() then MarkDone() end end)
end

function W.Open(step)
	if not H.db then return end
	if not win then Build() end
	win:Show()
	win:Raise()
	Show(step or 1)
end

-- Actualizar la lista de profesiones/recetas mientras está abierto.
H:On("GH_DATA_CHANGED", H.Debounce(0.5, function()
	if win and win:IsShown() and steps[cur] and steps[cur].refresh then steps[cur].refresh() end
end))

-- Primera vez que este personaje abre GuildHub.
function W.MaybeShow()
	if W.IsDone() or InCombatLockdown() then return end
	C_Timer.After(0.3, function() if not W.IsDone() and not (win and win:IsShown()) then W.Open(1) end end)
end
