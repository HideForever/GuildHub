-- GuildHub :: Miembros (gráfico de clases, especializaciones y profesiones) y Mi perfil
local _, H = ...
local L = H.L
local UI = H.UI
local D = H.Data

local state = { onlyMax = false, onlyOnline = false, search = "", class = "ALL", prof = 0, sort = "rank", core = false }

local function ProfIcons(profs)
	if not profs or #profs == 0 then return "" end
	local parts = {}
	for _, pr in ipairs(profs) do
		local def = D.PROF_BY_ID[pr.id]
		if def and not def.secondary then
			parts[#parts + 1] = ("|T%s:14|t%d"):format(def.icon, pr.rank or 0)
		end
	end
	return table.concat(parts, "  ")
end

local function SpecText(class, key)
	local s = D.Spec(class, key)
	if not s then return "|cff666666—|r" end
	return ("|T%s:14|t %s"):format(s.icon, s.name)
end

-------------------------------------------------------------------------------
-- Menú de clic derecho sobre un miembro
-------------------------------------------------------------------------------
-- Agrega o quita a un jugador de un core (sólo editores) y lo comparte con el gremio.
local function ToggleCore(r, name)
	if not H.CanEdit() then return end
	r.members = r.members or {}
	if r.members[name] then
		r.members[name] = nil
		H.Print(L("%s salió del core '%s'."), H.Short(name), r.name or "?")
	else
		r.members[name] = {}
		H.Print(L("%s agregado al core '%s'."), H.Short(name), r.name or "?")
	end
	local copy = H.CopyTable(r)
	copy._key = nil
	H.Sync:Publish("rosters", r.id, copy)
	UI.RefreshCurrent()
end

local function CoreItems(name)
	local list = H.Live("rosters")
	table.sort(list, function(a, b) return (a.name or "") < (b.name or "") end)
	local items = {}
	for _, r in ipairs(list) do
		local inIt = r.members and r.members[name] ~= nil
		items[#items + 1] = { text = r.name or "?", checked = inIt, fn = function() ToggleCore(r, name) end }
	end
	if #items == 0 then items[1] = { text = L("No hay cores creados"), disabled = true } end
	items[#items + 1] = { text = L("Clic en un core marcado con |TInterface\\Buttons\\UI-StopButton:12|t lo quita"), title = true }
	return items
end

local function MemberMenu(name)
	local r = H.roster[name] or {}
	local editor = H.CanEdit()
	local kick = H.CanKick and H.CanKick(name)
	UI.ContextMenu({
		{ text = H.ColorName(name, r.class), title = true },
		{ text = L("Ver ficha completa"), fn = function() H.OpenMember(name) end },
		{ text = L("Susurrar"), fn = function() H.OpenWhisper(name) end },
		{ text = L("Invitar al grupo"), disabled = not r.online, fn = function() C_PartyInfo.InviteUnit(name) end },
		{ text = editor and L("Agregar a un core") or L("Agregar a un core (sólo editores)"), disabled = not editor,
			sub = function() return CoreItems(name) end },
		{ text = L("Ver su desempeño en Análisis"), disabled = not H.ShowInAnalysis, fn = function() H.ShowInAnalysis(name) end },
		{ text = L("Copiar nombre"), fn = function() UI.ShowCopy(L("Nombre del personaje"), H.Short(name)) end },
		{ text = kick and L("|cffff6060Expulsar del gremio|r") or L("Expulsar del gremio (tu rango no puede)"), disabled = not kick,
			fn = function() H.Kick(name) end },
	})
end
H.MemberMenu = MemberMenu

local function Build(f)
	local hdr = UI.Header(f, L("Composición del gremio"))
	hdr:SetPoint("TOPLEFT", 4, -4)

	local chartPanel = UI.Panel(f)
	chartPanel:SetPoint("TOPLEFT", 0, -28); chartPanel:SetPoint("TOPRIGHT", 0, -28); chartPanel:SetHeight(190)
	f.chart = UI.ColumnChart(chartPanel)
	f.chart:SetPoint("TOPLEFT", 10, -26); f.chart:SetPoint("BOTTOMRIGHT", -200, 6)
	f.total = UI.Text(chartPanel, "GameFontHighlightSmall")
	f.total:SetPoint("TOPLEFT", 10, -8)
	local c1 = UI.Check(chartPanel, L("Sólo nivel 60"), function() return state.onlyMax end, function(v) state.onlyMax = v; UI.RefreshCurrent() end)
	c1:SetPoint("TOPRIGHT", -170, -10)
	local c2 = UI.Check(chartPanel, L("Sólo conectados"), function() return state.onlyOnline end, function(v) state.onlyOnline = v; UI.RefreshCurrent() end)
	c2:SetPoint("TOPRIGHT", -170, -32)
	f.roles = UI.Text(chartPanel, "GameFontHighlightSmall")
	f.roles:SetPoint("TOPRIGHT", -10, -60); f.roles:SetWidth(180)

	-- filtros de la lista
	local search = UI.Edit(f, 160, 22, { search = true, onChange = function(t) state.search = t:lower(); UI.RefreshCurrent() end })
	search:SetPoint("TOPLEFT", 0, -226)
	local sl = UI.Text(search, "GameFontDisableSmall", L("Buscar"))
	sl:SetPoint("LEFT", 8, 0)
	search.edit:HookScript("OnTextChanged", function(self) sl:SetShown(self:GetText() == "") end)
	search.edit:HookScript("OnEditFocusGained", function() sl:Hide() end)
	search.edit:HookScript("OnEditFocusLost", function(self) sl:SetShown(self:GetText() == "") end)

	local classItems = function()
		local t = { { value = "ALL", text = L("Todas las clases") } }
		for _, c in ipairs(D.CLASSES) do t[#t + 1] = { value = c, text = "|c" .. H.ClassHex(c) .. D.CLASS_NAME[c] .. "|r" } end
		return t
	end
	local cd = UI.Dropdown(f, 150, classItems, function() return state.class end, function(v) state.class = v; UI.RefreshCurrent() end)
	cd:SetPoint("LEFT", search, "RIGHT", 8, 0)

	local profItems = function()
		local t = { { value = 0, text = L("Cualquier profesión") } }
		for _, p in ipairs(D.PROFESSIONS) do t[#t + 1] = { value = p.id, text = ("|T%s:14|t %s"):format(p.icon, p.name) } end
		return t
	end
	local pd = UI.Dropdown(f, 170, profItems, function() return state.prof end, function(v) state.prof = v; UI.RefreshCurrent() end)
	pd:SetPoint("LEFT", cd, "RIGHT", 8, 0)

	local sortItems = function()
		return { { value = "rank", text = L("Ordenar: rango") }, { value = "name", text = L("Ordenar: nombre") },
			{ value = "class", text = L("Ordenar: clase") }, { value = "level", text = L("Ordenar: nivel") }, { value = "prof", text = L("Ordenar: profesión") } }
	end
	local sd = UI.Dropdown(f, 150, sortItems, function() return state.sort end, function(v) state.sort = v; UI.RefreshCurrent() end)
	sd:SetPoint("LEFT", pd, "RIGHT", 8, 0)

	local coreItems = function()
		local t = { { value = false, text = L("Todos los cores") }, { value = "none", text = L("Sin core") } }
		local list = H.Live("rosters")
		table.sort(list, function(a, b) return (a.name or "") < (b.name or "") end)
		for _, r in ipairs(list) do t[#t + 1] = { value = r.id, text = r.name or "?" } end
		return t
	end
	local crd = UI.Dropdown(f, 150, coreItems, function() return state.core end, function(v) state.core = v; UI.RefreshCurrent() end)
	-- orden: buscar, core, clase, profesión y, al final, ordenar
	crd:SetPoint("LEFT", search, "RIGHT", 8, 0)
	cd:ClearAllPoints(); cd:SetPoint("LEFT", crd, "RIGHT", 8, 0)
	f.count = UI.Text(f, "GameFontDisableSmall", nil, "RIGHT")
	f.count:SetPoint("TOPRIGHT", -4, -232)

	-- cabecera de columnas
	local cols = { { L("Nombre"), 6 }, { L("Nv"), 150 }, { L("Rango"), 180 }, { L("Principal"), 290 }, { L("Secundaria"), 420 }, { L("Profesiones"), 550 }, { L("Zona / estado"), 680 } }
	for _, c in ipairs(cols) do
		local t = UI.Text(f, "GameFontNormalSmall", c[1])
		t:SetPoint("TOPLEFT", c[2], -256)
	end

	local calcNote = UI.Text(f, "GameFontDisableSmall", L("* según talentos"))
	calcNote:SetPoint("TOPLEFT", 345, -257)

	local listPanel = UI.Panel(f)
	listPanel:SetPoint("TOPLEFT", 0, -270); listPanel:SetPoint("BOTTOMRIGHT", 0, 0)
	f.list = UI.List(listPanel, 20, function(row)
		row.name = UI.Text(row, "GameFontHighlightSmall"); row.name:SetPoint("LEFT", 6, 0); row.name:SetWidth(140); row.name:SetWordWrap(false)
		row.level = UI.Text(row, "GameFontHighlightSmall"); row.level:SetPoint("LEFT", 150, 0)
		row.rank = UI.Text(row, "GameFontHighlightSmall"); row.rank:SetPoint("LEFT", 180, 0); row.rank:SetWidth(104); row.rank:SetWordWrap(false)
		row.main = UI.Text(row, "GameFontHighlightSmall"); row.main:SetPoint("LEFT", 290, 0); row.main:SetWidth(126); row.main:SetWordWrap(false)
		row.off = UI.Text(row, "GameFontHighlightSmall"); row.off:SetPoint("LEFT", 420, 0); row.off:SetWidth(126); row.off:SetWordWrap(false)
		row.prof = UI.Text(row, "GameFontHighlightSmall"); row.prof:SetPoint("LEFT", 550, 0); row.prof:SetWidth(126); row.prof:SetWordWrap(false)
		row.zone = UI.Text(row, "GameFontHighlightSmall"); row.zone:SetPoint("LEFT", 680, 0); row.zone:SetPoint("RIGHT", -6, 0); row.zone:SetWordWrap(false)
		row:SetScript("OnEnter", function(self)
			local it = self.item
			if not it then return end
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetText(H.ColorName(it.name, it.r.class))
			local p = H.G().profiles[it.name]
			if p then
				if p.alt and p.alt ~= "" then GameTooltip:AddLine(L("Alter de: ") .. p.alt, 0.8, 0.8, 0.8) end
				for _, pr in ipairs(p.profs or {}) do
					local def = D.PROF_BY_ID[pr.id]
					if def then GameTooltip:AddDoubleLine(("|T%s:14|t %s"):format(def.icon, def.name), ("%d/%d"):format(pr.rank or 0, pr.max or 0), 1, 1, 1, 1, 1, 1) end
				end
				if p.note and p.note ~= "" then GameTooltip:AddLine(p.note, 1, 0.82, 0, true) end
				if p.il then GameTooltip:AddLine((L("Nivel de objeto: %.1f")):format(p.il), 1, 1, 1) end
				GameTooltip:AddLine((L("Perfil actualizado: %s · addon %s")):format(H.Date(p.ts or 0), p.ver or "?"), 0.5, 0.5, 0.5)
			else
				GameTooltip:AddLine(L("Sin datos del addon."), 0.6, 0.6, 0.6)
			end
			if it.r.note and it.r.note ~= "" then GameTooltip:AddLine(L("Nota: ") .. it.r.note, 0.7, 0.7, 0.7, true) end
			if it.r.onote and it.r.onote ~= "" then GameTooltip:AddLine(L("Nota de oficial: ") .. it.r.onote, 1, 0.6, 0.3, true) end
			local bd, bm = H.Birthday.Of(it.name)
			if bd then GameTooltip:AddLine((L("Cumpleaños: %02d/%02d")):format(bd, bm), 0.8, 0.8, 1) end
			local aw = H.Away.At(it.name, H.Now())
			if aw then GameTooltip:AddLine((L("Ausente hasta el %s%s")):format(date("%d/%m", aw.to), aw.why and (": " .. aw.why) or ""), 1, 0.5, 0.5, true) end
			H.Locks.AddToTooltip(GameTooltip, it.name)
			local main = H.MainOf(it.name)
			if main then GameTooltip:AddLine(L("Alter de ") .. H.Short(main), 0.8, 0.8, 0.8) end
			if H.IsBanned(it.name) then GameTooltip:AddLine(L("En lista negra"), 1, 0.25, 1) end
			GameTooltip:AddLine(L("Clic: ver ficha completa · clic derecho: más opciones"), 0.5, 0.8, 1)
			GameTooltip:Show()
		end)
		row:SetScript("OnLeave", function() GameTooltip:Hide() end)
		row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
		row:SetScript("OnClick", function(self, button)
			if not self.item then return end
			if button == "RightButton" then GameTooltip:Hide(); MemberMenu(self.item.name) else H.OpenMember(self.item.name) end
		end)
	end, function(row, it)
		local r = it.r
		local p = H.G().profiles[it.name]
		row.name:SetText(H.ColorName(it.name, r.class))
		row.level:SetText(r.level)
		row.rank:SetText(r.rankName)
		local ms, offs, calc = H.SpecOf(it.name, r.class)
		local mark = calc and "|cff888888*|r" or ""
		row.main:SetText(ms and (SpecText(r.class, ms) .. mark) or "|cff666666—|r")
		row.off:SetText(offs and (SpecText(r.class, offs) .. (calc and not (p and p.off) and mark or "")) or "|cff666666—|r")
		row.prof:SetText(p and ProfIcons(p.profs) or "")
		local lastOn = H.G().members[it.name] and H.G().members[it.name].lastOn
		row.zone:SetText(r.online and ("|TInterface\\FriendsFrame\\StatusIcon-Online:12|t " .. (r.zone or "")) or ("|cff666666" .. (lastOn and H.Ago(lastOn) or "desconectado") .. "|r"))
	end)
	f.list:SetPoint("TOPLEFT", 2, -2); f.list:SetPoint("BOTTOMRIGHT", -2, 2)
	f.items = {}
end

local function ProfRank(name, profID)
	local p = H.G().profiles[name]
	if not p or not p.profs then return nil end
	for _, pr in ipairs(p.profs) do if pr.id == profID then return pr.rank or 0 end end
end

local function Refresh(f)
	-- gráfico de clases
	local counts, total = H.ClassCounts(state.onlyMax, state.onlyOnline)
	local data = {}
	for _, c in ipairs(D.CLASSES) do
		local r, g, b = H.ClassColor(c)
		data[#data + 1] = { label = D.CLASS_NAME[c], tip = D.CLASS_NAME[c], short = D.CLASS_NAME[c]:sub(1, 4), value = counts[c] or 0, r = r, g = g, b = b,
			icon = "Interface\\Icons\\ClassIcon_" .. c:sub(1, 1) .. c:sub(2):lower() }
	end
	f.chart:SetData(data)
	f.total:SetText((L("Miembros contados: |cffffffff%d|r")):format(total))

	-- roles (según la especialización principal declarada)
	local roles, declared = { TANK = 0, HEALER = 0, MELEE = 0, RANGED = 0 }, 0
	for name, r in pairs(H.roster) do
		if (not state.onlyMax or r.level >= 60) and (not state.onlyOnline or r.online) then
			local role, spec = H.RoleOf(name, r.class)
			roles[role] = roles[role] + 1
			if spec then declared = declared + 1 end
		end
	end
	f.roles:SetText((L("Roles (por spec principal):\n|T%s:14|t Tanques: %d\n|T%s:14|t Sanadores: %d\n|T%s:14|t Cuerpo a cuerpo: %d\n|T%s:14|t Distancia: %d\n\n|cff888888%d con spec declarada|r")):format(
		D.ROLE_ICON.TANK, roles.TANK, D.ROLE_ICON.HEALER, roles.HEALER, D.ROLE_ICON.MELEE, roles.MELEE, D.ROLE_ICON.RANGED, roles.RANGED, declared))

	-- lista
	local items = f.items
	wipe(items)
	local s = state.search
	-- filtro por core: integrantes de ese core, o quienes no están en ninguno
	local inCore, anyCore
	if state.core then
		inCore, anyCore = {}, {}
		for _, ro in ipairs(H.Live("rosters")) do
			for n in pairs(ro.members or {}) do
				anyCore[n] = true
				if ro.id == state.core then inCore[n] = true end
			end
		end
	end
	for name, r in pairs(H.roster) do
		if (not state.core or (state.core == "none" and not anyCore[name]) or inCore[name])
			and (state.class == "ALL" or r.class == state.class)
			and (not state.onlyMax or r.level >= 60) and (not state.onlyOnline or r.online)
			and (s == "" or name:lower():find(s, 1, true))
			and (state.prof == 0 or ProfRank(name, state.prof)) then
			items[#items + 1] = { name = name, r = r }
		end
	end
	local sort = state.sort
	table.sort(items, function(a, b)
		if sort == "name" then return a.name < b.name end
		if sort == "level" and a.r.level ~= b.r.level then return a.r.level > b.r.level end
		if sort == "class" and a.r.class ~= b.r.class then return (a.r.class or "") < (b.r.class or "") end
		if sort == "prof" and state.prof ~= 0 then
			local ra, rb = ProfRank(a.name, state.prof) or 0, ProfRank(b.name, state.prof) or 0
			if ra ~= rb then return ra > rb end
		end
		if a.r.online ~= b.r.online then return a.r.online end
		if a.r.rank ~= b.r.rank then return a.r.rank < b.r.rank end
		return a.name < b.name
	end)
	f.list:SetItems(items)
	f.count:SetText((L("%d miembros")):format(#items))
end

UI.RegisterPage("members", "Miembros", "Interface\\Icons\\INV_Misc_GroupNeedMore", Build, Refresh, 20)

-------------------------------------------------------------------------------
-- Mi perfil
-------------------------------------------------------------------------------
local function BuildProfile(f)
	local hdr = UI.Header(f, L("Mi perfil"))
	hdr:SetPoint("TOPLEFT", 4, -4)
	local info = UI.Text(f, "GameFontHighlightSmall",
		L("Indicá tu especialización principal y secundaria. Se comparte con el gremio y la usan el organizador de banda, el gráfico de roles y los oficiales para armar el roster."))
	info:SetPoint("TOPLEFT", 4, -30); info:SetWidth(740)

	local panel = UI.Panel(f)
	panel:SetPoint("TOPLEFT", 0, -64); panel:SetSize(380, 336)
	local class = select(2, UnitClass("player"))
	local function specItems()
		local t = { { value = false, text = L("— Ninguna —") } }
		for _, s in ipairs(D.SPECS[class] or {}) do
			t[#t + 1] = { value = s.key, text = ("|T%s:14|t %s (%s)"):format(s.icon, s.name, D.ROLE_NAME[s.role]) }
		end
		return t
	end
	local l1 = UI.Text(panel, "GameFontNormal", L("Especialización principal (MS)"))
	l1:SetPoint("TOPLEFT", 12, -12)
	f.main = UI.Dropdown(panel, 300, specItems, function() local p = H.MyProfile() return p and p.main or false end,
		function(v) H.UpdateMyProfile({ main = v }); if H.Char and H.Char.Publish then H.Char.Publish() end end)
	f.main:SetPoint("TOPLEFT", 12, -32)
	local l2 = UI.Text(panel, "GameFontNormal", L("Especialización secundaria (OS)"))
	l2:SetPoint("TOPLEFT", 12, -66)
	f.off = UI.Dropdown(panel, 300, specItems, function() local p = H.MyProfile() return p and p.off or false end,
		function(v) H.UpdateMyProfile({ off = v }) end)
	f.off:SetPoint("TOPLEFT", 12, -86)

	local l3 = UI.Text(panel, "GameFontNormal", L("Si es un alter: personaje principal"))
	l3:SetPoint("TOPLEFT", 12, -120)
	f.alt = UI.Edit(panel, 200, 22, { max = 48, onEnter = function(t) H.UpdateMyProfile({ alt = H.Trim(t) }) end })
	f.alt:SetPoint("TOPLEFT", 12, -140)
	local mine = UI.Button(panel, L("Mis personajes"), 120, 22, function()
		local items = { { text = L("¿Cuál es tu principal?"), title = true } }
		local main = H.Alts.Main()
		for _, c in ipairs(H.Alts.Mine()) do
			local n = c.name
			items[#items + 1] = { text = H.ColorName(n, c.class) .. (" |cff888888(%d)|r"):format(c.level or 0), checked = main == n, fn = function() H.Alts.SetMain(n); UI.RefreshCurrent() end }
		end
		items[#items + 1] = { text = L("Los personajes de esta cuenta se anotan solos al entrar con cada uno."), title = true }
		UI.ContextMenu(items)
	end, L("Elegí tu personaje principal entre los de esta cuenta: los demás quedan como sus alters solos (asistencia, botín y fichas por persona)."))
	mine:SetPoint("LEFT", f.alt, "RIGHT", 6, 0)
	local l4 = UI.Text(panel, "GameFontNormal", L("Nota pública (disponibilidad, horarios...)"))
	l4:SetPoint("TOPLEFT", 12, -174)
	f.note = UI.Edit(panel, 354, 40, { multi = true, max = 300 })
	f.note:SetPoint("TOPLEFT", 12, -194)
	local save = UI.Button(panel, L("Guardar y compartir"), 160, 24, function()
		H.UpdateMyProfile({ alt = H.Trim(f.alt:GetText()), note = H.Trim(f.note:GetText()) }, true)
		H.Print(L("Perfil guardado y compartido con el gremio."))
	end)
	save:SetPoint("BOTTOMRIGHT", -12, 10)
	-- cumpleaños: uno por cuenta, lo comparten todos tus personajes
	local l7 = UI.Text(panel, "GameFontNormal", L("Cumpleaños (para todos tus personajes)"))
	l7:SetPoint("TOPLEFT", 12, -246)
	local function DayItems()
		local t = { { value = false, text = L("Día") } }
		for d = 1, 31 do t[#t + 1] = { value = d, text = tostring(d) } end
		return t
	end
	local function MonthItems()
		local t = { { value = false, text = L("Mes") } }
		for m = 1, 12 do t[#t + 1] = { value = m, text = H.MONTH_NAMES and H.MONTH_NAMES[m] or tostring(m) } end
		return t
	end
	local function SetB(d, m)
		if d and m then H.Birthday.Set(d, m) elseif not d and not m then H.Birthday.Set(nil) end
	end
	f.bDay = UI.Dropdown(panel, 70, DayItems, function() return f.pendD or (H.Birthday.Mine()) or false end,
		function(v) f.pendD = v; SetB(v or nil, f.pendM or select(2, H.Birthday.Mine())) end)
	f.bDay:SetPoint("TOPLEFT", 12, -266)
	f.bMonth = UI.Dropdown(panel, 130, MonthItems, function() return f.pendM or select(2, H.Birthday.Mine()) or false end,
		function(v) f.pendM = v; SetB(f.pendD or (H.Birthday.Mine()), v or nil) end)
	f.bMonth:SetPoint("LEFT", f.bDay, "RIGHT", 6, 0)
	local bclr = UI.Button(panel, L("Quitar"), 60, 22, function() f.pendD, f.pendM = nil, nil; H.Birthday.Set(nil); f.bDay:Refresh(); f.bMonth:Refresh() end)
	bclr:SetPoint("LEFT", f.bMonth, "RIGHT", 6, 0)

	-- Mi ficha (lo que ve el gremio): profesiones y resumen arriba, árbol de talentos abajo.
	-- Las profesiones se leen solas al entrar y cada vez que sube una habilidad.
	local pp = UI.Panel(f)
	pp:SetPoint("BOTTOMLEFT", panel, "BOTTOMRIGHT", 10, 0); pp:SetPoint("TOPRIGHT", f, "TOPRIGHT", -4, -64)
	local l5 = UI.Text(pp, "GameFontNormal", L("Mi ficha (lo que ve el gremio)"))
	l5:SetPoint("TOPLEFT", 12, -12)
	local open = UI.Button(f, L("Abrir mi ficha completa"), 170, 22, function() H.OpenMember(H.Me()) end)
	open:SetPoint("TOPRIGHT", -4, -4)
	local sims = UI.Button(f, L("Exportar a WowSims"), 150, 22, function() if H.Sims then H.Sims.Show() end end,
		L("Arma el texto con tu equipo, encantamientos y talentos para pegarlo en el simulador WowSims (Import → Addon)."))
	sims:SetPoint("RIGHT", open, "LEFT", -6, 0)
	f.profText = UI.Text(pp, "GameFontHighlightSmall")
	f.profText:SetPoint("TOPLEFT", 12, -38); f.profText:SetPoint("RIGHT", -12, 0); f.profText:SetJustifyH("LEFT")
	f.summary = UI.ScrollText(pp)
	f.summary:SetPoint("TOPLEFT", 12, -64); f.summary:SetPoint("BOTTOMRIGHT", -12, 10)

	local mp = UI.Panel(f)
	mp:SetPoint("TOPLEFT", panel, "BOTTOMLEFT", 0, -10); mp:SetPoint("BOTTOMRIGHT", -4, 4)
	local l6 = UI.Text(mp, "GameFontNormal", L("Talentos"))
	l6:SetPoint("TOPLEFT", 12, -12)
	f.tree = H.TalentTree(mp)
	f.tree:SetPoint("TOPLEFT", 12, -36); f.tree:SetPoint("BOTTOMRIGHT", -12, 10)
	f.noTree = UI.Text(mp, "GameFontDisableSmall", L("Tu árbol de talentos aparece unos segundos después de cargar (o al cambiar talentos)."))
	f.noTree:SetPoint("TOPLEFT", 12, -40); f.noTree:SetWidth(460)
end

local function RefreshProfile(f)
	local p = H.MyProfile()
	f.main:Refresh(); f.off:Refresh(); f.bDay:Refresh(); f.bMonth:Refresh()
	-- profesiones al día cada vez que se abre la página (se comparten sólo si cambiaron)
	if p then
		local list = H.ReadMyProfessions()
		local function Sig(l) local s = {} for i, pr in ipairs(l or {}) do s[i] = pr.id .. ":" .. (pr.rank or 0) .. ":" .. (pr.max or 0) end return table.concat(s, ",") end
		if #list > 0 and Sig(list) ~= Sig(p.profs) then p.profs = list; H.UpdateMyProfile({}, true) end
	end
	if p then
		if not f.alt.edit:HasFocus() then f.alt:SetText(p.alt or "") end
		if not f.note.edit:HasFocus() then f.note:SetText(p.note or "") end
		local lines = {}
		for _, pr in ipairs(p.profs or {}) do
			local def = D.PROF_BY_ID[pr.id]
			if def then lines[#lines + 1] = ("|T%s:16|t %s |cffffd100%d|r"):format(def.icon, def.name, pr.rank or 0) end
		end
		f.profText:SetText(#lines > 0 and table.concat(lines, "    ") or L("|cff888888No se detectaron profesiones.|r"))
	end
	local me = H.Me()
	if me and H.Char then
		local _, _, tal, _, _, _, tt = H.Char.GearOf(me)
		local has = f.tree:SetTree(tt, tal)
		f.tree:SetShown(has); f.noTree:SetShown(not has)
		f.summary:SetText(H.MemberSummary(me))
	end
end

UI.RegisterPage("profile", "Mi perfil", "Interface\\Icons\\INV_Misc_Book_09", BuildProfile, RefreshProfile, 25)
