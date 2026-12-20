-- GuildHub :: Registro del gremio (historial, inactividad, lista negra)
local _, H = ...
local L = H.L
local UI = H.UI
local Hist = H.History

local state = { tab = "log", kind = false, search = "", band = false }

local BANDS = {
	{ key = 1, label = "Hoy",          max = 1 },
	{ key = 2, label = "1 a 7 días",   max = 7 },
	{ key = 3, label = "8 a 30 días",  max = 30 },
	{ key = 4, label = "31 a 90 días", max = 90 },
	{ key = 5, label = "Más de 90",    max = math.huge },
}
local BAND_COLOR = { { 0.3, 0.9, 0.3 }, { 0.6, 0.9, 0.3 }, { 0.95, 0.8, 0.2 }, { 1, 0.5, 0.2 }, { 1, 0.25, 0.25 } }

local function KindItems()
	local items = { { value = false, text = L("Todos los tipos") } }
	for k, v in pairs(Hist.KIND) do items[#items + 1] = { value = k, text = "|cff" .. v.color .. v.text .. "|r" } end
	table.sort(items, function(a, b) if a.value == false then return true elseif b.value == false then return false end return a.text < b.text end)
	return items
end

-- Días sin conectarse de una persona (mínimo entre su principal y sus alters)
local function InactivityRows()
	local groups, mainOf = Hist.Groups()
	local now = H.Now()
	local snap = H.G().members
	local rows = {}
	for name, r in pairs(H.roster) do
		local own = r.online and 0 or (r.off or (snap[name] and snap[name].lastOn and (now - snap[name].lastOn) / 86400) or 0)
		local best, bestBy = own, nil
		local gr = groups[mainOf[name]]
		for _, other in ipairs(gr and gr.chars or {}) do
			if other ~= name then
				local o = H.roster[other]
				local d = o and (o.online and 0 or (o.off or 999))
				if d and d < best then best, bestBy = d, other end
			end
		end
		local band = 5
		for _, b in ipairs(BANDS) do if best < b.max then band = b.key break end end
		rows[#rows + 1] = { name = name, r = r, days = own, person = best, by = bestBy, band = band }
	end
	return rows
end

local function Build(f)
	local hdr = UI.Header(f, L("Registro del gremio"))
	hdr:SetPoint("TOPLEFT", 4, -4)
	f.summary = UI.Text(f, "GameFontHighlightSmall")
	f.summary:SetPoint("TOPLEFT", 4, -28); f.summary:SetWidth(760)

	-- pestañas
	f.tabs = {}
	local tabs = { { "log", L("Historial") }, { "inactive", L("Inactividad") }, { "bans", L("Lista negra") } }
	for i, t in ipairs(tabs) do
		local b = UI.Button(f, t[2], 120, 22, function() state.tab = t[1]; UI.RefreshCurrent() end)
		b:SetPoint("TOPLEFT", 4 + (i - 1) * 126, -50)
		b.key = t[1]
		f.tabs[i] = b
	end
	f.search = UI.Edit(f, 160, 22, { search = true, onChange = function(t) state.search = t:lower(); UI.RefreshCurrent() end })
	f.search:SetPoint("TOPRIGHT", -4, -50)
	local sl = UI.Text(f, "GameFontDisableSmall", L("Buscar"), "RIGHT"); sl:SetPoint("RIGHT", f.search, "LEFT", -6, 0)

	---------------------------------------------------------------- historial
	local log = CreateFrame("Frame", nil, f)
	log:SetPoint("TOPLEFT", 0, -80); log:SetPoint("BOTTOMRIGHT")
	f.logPanel = log
	f.kind = UI.Dropdown(log, 170, KindItems, function() return state.kind end, function(v) state.kind = v; UI.RefreshCurrent() end)
	f.kind:SetPoint("TOPLEFT", 4, 0)
	local exp = UI.Button(log, "CSV", 46, 22, function()
		local lines = { L("fecha;tipo;jugador;detalle;autor") }
		for _, e in ipairs(f.logItems or {}) do
			lines[#lines + 1] = table.concat({ H.Date(e.t, "%Y-%m-%d %H:%M"), Hist.KIND[e.k] and Hist.KIND[e.k].text or e.k,
				e.n or "", ((e.x or ""):gsub(";", ",")), e.a or "" }, ";")
		end
		UI.ShowCopy(L("Exportar historial (CSV)"), table.concat(lines, "\n"))
	end)
	exp:SetPoint("TOPRIGHT", -4, 0)
	local lp = UI.Panel(log)
	lp:SetPoint("TOPLEFT", 0, -28); lp:SetPoint("BOTTOMRIGHT")
	f.log = UI.List(lp, 20, function(row)
		row.date = UI.Text(row, "GameFontDisableSmall"); row.date:SetPoint("LEFT", 6, 0); row.date:SetWidth(90)
		row.kind = UI.Text(row, "GameFontHighlightSmall"); row.kind:SetPoint("LEFT", 100, 0); row.kind:SetWidth(90)
		row.name = UI.Text(row, "GameFontHighlightSmall"); row.name:SetPoint("LEFT", 194, 0); row.name:SetWidth(120); row.name:SetWordWrap(false)
		row.text = UI.Text(row, "GameFontHighlightSmall"); row.text:SetPoint("LEFT", 318, 0); row.text:SetPoint("RIGHT", -6, 0); row.text:SetWordWrap(false)
		row:SetScript("OnClick", function(self) if self.item and self.item.n then H.OpenMember(self.item.n) end end)
	end, function(row, e)
		local isNew = H.prevVisit and e.t > H.prevVisit
		row.date:SetText((isNew and "|cffffd100" or "") .. H.Date(e.t, "%d/%m/%y %H:%M") .. (isNew and "|r" or ""))
		local k = Hist.KIND[e.k]
		row.kind:SetText(k and ("|cff" .. k.color .. k.text .. "|r") or e.k)
		row.name:SetText(H.ColorName(e.n or "?", e.c))
		local parts = {}
		if e.x then parts[#parts + 1] = e.x end
		if e.a then parts[#parts + 1] = L("por ") .. H.Short(e.a) end
		if isNew then parts[#parts + 1] = L("|cffffd100nuevo|r") end
		row.text:SetText(table.concat(parts, " · "))
	end)
	f.log:SetPoint("TOPLEFT", 4, -4); f.log:SetPoint("BOTTOMRIGHT", -4, 4)
	f.logEmpty = UI.Text(lp, "GameFontDisable", L("Sin cambios registrados todavía.\nEl historial empieza a llenarse desde que se instala el addon\n(y suma el registro reciente del servidor)."), "CENTER")
	f.logEmpty:SetPoint("CENTER")

	---------------------------------------------------------------- inactividad
	local ina = CreateFrame("Frame", nil, f)
	ina:SetPoint("TOPLEFT", 0, -80); ina:SetPoint("BOTTOMRIGHT")
	f.inaPanel = ina
	local cp = UI.Panel(ina)
	cp:SetPoint("TOPLEFT"); cp:SetSize(300, 170)
	local ct = UI.Text(cp, "GameFontNormal", L("Última conexión (por persona)")); ct:SetPoint("TOPLEFT", 8, -6)
	f.bands = UI.BarChart(cp, 26, function(item)
		state.band = (state.band == item.key) and false or item.key
		UI.RefreshCurrent()
	end)
	f.bands:SetPoint("TOPLEFT", 4, -24); f.bands:SetPoint("BOTTOMRIGHT", -4, 4)
	local note = UI.Text(ina, "GameFontDisableSmall",
		L("Cuenta a cada persona por su personaje más activo: un alter no figura inactivo si su principal (o otro alter) se conecta. Los alters salen del perfil del addon o de notas como \"alt de Nombre\".\n\nClic en una barra para filtrar; clic en un jugador para ver su ficha; clic derecho para más opciones (expulsar, si tu rango puede)."))
	note:SetPoint("TOPLEFT", cp, "TOPRIGHT", 12, -6); note:SetPoint("RIGHT", ina, "RIGHT", -8, 0)
	local lp2 = UI.Panel(ina)
	lp2:SetPoint("TOPLEFT", 0, -178); lp2:SetPoint("BOTTOMRIGHT")
	f.ina = UI.List(lp2, 20, function(row)
		row.name = UI.Text(row, "GameFontHighlightSmall"); row.name:SetPoint("LEFT", 6, 0); row.name:SetWidth(130); row.name:SetWordWrap(false)
		row.rank = UI.Text(row, "GameFontHighlightSmall"); row.rank:SetPoint("LEFT", 140, 0); row.rank:SetWidth(110); row.rank:SetWordWrap(false)
		row.level = UI.Text(row, "GameFontHighlightSmall"); row.level:SetPoint("LEFT", 254, 0)
		row.own = UI.Text(row, "GameFontHighlightSmall"); row.own:SetPoint("LEFT", 290, 0); row.own:SetWidth(120)
		row.alt = UI.Text(row, "GameFontDisableSmall"); row.alt:SetPoint("LEFT", 414, 0); row.alt:SetPoint("RIGHT", -6, 0); row.alt:SetWordWrap(false)
		row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
		row:SetScript("OnClick", function(self, button)
			if not self.item then return end
			if button == "RightButton" and H.MemberMenu then H.MemberMenu(self.item.name) else H.OpenMember(self.item.name) end
		end)
	end, function(row, it)
		row.name:SetText(H.ColorName(it.name, it.r.class))
		row.rank:SetText(it.r.rankName)
		row.level:SetText(it.r.level)
		local c = BAND_COLOR[it.band]
		row.own:SetText(it.r.online and L("|cff40ff40conectado|r") or (L("|cff%02x%02x%02x%d días|r")):format(c[1] * 255, c[2] * 255, c[3] * 255, math.floor(it.days)))
		row.alt:SetText(it.by and (L("activo con %s (%s)")):format(H.Short(it.by), it.person < 1 and L("hoy") or (L("hace %d días")):format(math.floor(it.person))) or "")
	end)
	f.ina:SetPoint("TOPLEFT", 4, -4); f.ina:SetPoint("BOTTOMRIGHT", -4, 4)

	---------------------------------------------------------------- lista negra
	local bans = CreateFrame("Frame", nil, f)
	bans:SetPoint("TOPLEFT", 0, -80); bans:SetPoint("BOTTOMRIGHT")
	f.banPanel = bans
	f.banName = UI.Edit(bans, 150, 22, { max = 48 })
	f.banName:SetPoint("TOPLEFT", 4, -16)
	local bl1 = UI.Text(bans, "GameFontDisableSmall", L("Jugador")); bl1:SetPoint("BOTTOMLEFT", f.banName, "TOPLEFT", 2, 1)
	f.banReason = UI.Edit(bans, 360, 22, { max = 200 })
	f.banReason:SetPoint("LEFT", f.banName, "RIGHT", 8, 0)
	local bl2 = UI.Text(bans, "GameFontDisableSmall", L("Motivo")); bl2:SetPoint("BOTTOMLEFT", f.banReason, "TOPLEFT", 2, 1)
	f.banAdd = UI.Button(bans, L("Agregar"), 90, 22, function()
		local name = H.Trim(f.banName:GetText())
		if name == "" then return end
		name = name:sub(1, 1):upper() .. name:sub(2)
		local full = H.FullName(name)
		H.Sync:Publish("bans", full, { name = full, reason = H.Trim(f.banReason:GetText()), added = H.Now() })
		Hist.Log("ban", full, H.Trim(f.banReason:GetText()), H.Me())
		f.banName:SetText(""); f.banReason:SetText("")
	end)
	f.banAdd:SetPoint("LEFT", f.banReason, "RIGHT", 8, 0)
	f.banWarn = UI.Check(bans, L("Avisarme (grupo, invitaciones, comercio, ingreso al gremio)"), function() return H.db.warnBans end, function(v) H.db.warnBans = v end)
	f.banWarn:SetPoint("TOPLEFT", 4, -46)
	local lp3 = UI.Panel(bans)
	lp3:SetPoint("TOPLEFT", 0, -70); lp3:SetPoint("BOTTOMRIGHT")
	f.bans = UI.List(lp3, 22, function(row)
		row.name = UI.Text(row, "GameFontHighlight"); row.name:SetPoint("LEFT", 6, 0); row.name:SetWidth(150); row.name:SetWordWrap(false)
		row.reason = UI.Text(row, "GameFontHighlightSmall"); row.reason:SetPoint("LEFT", 160, 0); row.reason:SetPoint("RIGHT", -190, 0); row.reason:SetWordWrap(false)
		row.meta = UI.Text(row, "GameFontDisableSmall"); row.meta:SetPoint("RIGHT", -70, 0)
		row.del = UI.Button(row, L("Quitar"), 56, 18, function(self)
			local it = self:GetParent().item
			if it then UI.Confirm((L("¿Quitar a %s de la lista negra?")):format(H.Short(it._key)), function() H.Sync:Delete("bans", it._key) end) end
		end)
		row.del:SetPoint("RIGHT", -6, 0)
	end, function(row, b)
		local inGuild = H.roster[b._key]
		row.name:SetText((inGuild and "|cffff4040" or "|cffff80ff") .. H.Short(b._key) .. "|r")
		row.reason:SetText((b.reason ~= "" and b.reason or L("|cff888888sin motivo|r")) .. (inGuild and L("  |cffff4040¡está en el gremio!|r") or ""))
		row.meta:SetText(("%s · %s"):format(H.Short(b.by), H.Date(b.added or b.ts, "%d/%m/%y")))
		row.del:SetShown(H.CanEdit())
	end)
	f.bans:SetPoint("TOPLEFT", 4, -4); f.bans:SetPoint("BOTTOMRIGHT", -4, 4)
end

local function Refresh(f)
	-- resumen
	local total, max60, sumLv, online = 0, 0, 0, 0
	for _, r in pairs(H.roster) do
		total = total + 1; sumLv = sumLv + (r.level or 0)
		if (r.level or 0) >= 60 then max60 = max60 + 1 end
		if r.online then online = online + 1 end
	end
	local month = Hist.Since(H.Now() - 30 * 86400)
	f.summary:SetText((L("Miembros |cffffffff%d|r · conectados |cffffffff%d|r · nivel 60 |cffffffff%d|r · nivel medio |cffffffff%.1f|r   ·   Últimos 30 días: |cff40ff40%d ingresos|r, |cffff4040%d bajas|r, |cff40c0ff%d ascensos|r, |cffffd100%d subidas de nivel|r")):format(
		total, online, max60, total > 0 and sumLv / total or 0, month.join or 0, (month.leave or 0) + (month.kick or 0), month.promo or 0, month.level or 0))

	for _, b in ipairs(f.tabs) do
		b:SetBackdropColor(b.key == state.tab and 0.3 or 0.14, b.key == state.tab and 0.24 or 0.15, b.key == state.tab and 0.08 or 0.18, 1)
	end
	f.logPanel:SetShown(state.tab == "log")
	f.inaPanel:SetShown(state.tab == "inactive")
	f.banPanel:SetShown(state.tab == "bans")
	local s = state.search

	if state.tab == "log" then
		f.kind:Refresh()
		local items = {}
		local h = H.G().history
		for i = #h, 1, -1 do
			local e = h[i]
			if (not state.kind or e.k == state.kind)
				and (s == "" or (e.n or ""):lower():find(s, 1, true) or (e.x or ""):lower():find(s, 1, true) or (e.a or ""):lower():find(s, 1, true)) then
				items[#items + 1] = e
			end
		end
		f.logItems = items
		f.log:SetItems(items)
		f.logEmpty:SetShown(#items == 0)
	elseif state.tab == "inactive" then
		local rows = InactivityRows()
		local counts, persons = { 0, 0, 0, 0, 0 }, {}
		local _, mainOf = Hist.Groups()
		for _, r in ipairs(rows) do
			local m = mainOf[r.name]
			if not persons[m] or r.band < persons[m] then persons[m] = r.band end
		end
		for _, band in pairs(persons) do counts[band] = counts[band] + 1 end
		local data = {}
		for i, b in ipairs(BANDS) do
			local c = BAND_COLOR[i]
			data[i] = { key = b.key, label = b.label, value = counts[i], r = c[1], g = c[2], b = c[3], text = tostring(counts[i]), selected = state.band == b.key }
		end
		f.bands:SetData(data)
		local list = {}
		for _, r in ipairs(rows) do
			if (not state.band or r.band == state.band) and (s == "" or r.name:lower():find(s, 1, true)) then list[#list + 1] = r end
		end
		table.sort(list, function(a, b) if a.person ~= b.person then return a.person > b.person end return a.name < b.name end)
		f.ina:SetItems(list)
	else
		f.banName.edit:SetEnabled(H.CanEdit()); f.banReason.edit:SetEnabled(H.CanEdit())
		if H.CanEdit() then f.banAdd:Enable() else f.banAdd:Disable() end
		f.banWarn:Refresh()
		local list = {}
		for _, b in ipairs(H.Live("bans")) do
			if s == "" or b._key:lower():find(s, 1, true) or (b.reason or ""):lower():find(s, 1, true) then list[#list + 1] = b end
		end
		table.sort(list, function(a, b) return a._key < b._key end)
		f.bans:SetItems(list)
	end
end

UI.RegisterPage("registry", "Registro", "Interface\\Icons\\INV_Scroll_03", Build, Refresh, 88)
H:On("GH_HISTORY", H.Debounce(1, function() UI.RefreshCurrent() end))
H.LT(BANDS)
