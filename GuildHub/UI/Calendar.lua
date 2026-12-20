-- GuildHub :: Calendario del gremio (eventos, inscripciones y recordatorios)
local _, H = ...
local L = H.L
local UI = H.UI
local D = H.Data

local KINDS = {
	{ value = "raid", text = "Banda", icon = "Interface\\Icons\\INV_Misc_Head_Dragon_01" },
	{ value = "dungeon", text = "Mazmorra", icon = "Interface\\Icons\\INV_Misc_Key_10" },
	{ value = "pvp", text = "JcJ", icon = "Interface\\Icons\\INV_BannerPVP_02" },
	{ value = "xmog", text = "Transmog", icon = "Interface\\Icons\\INV_Chest_Cloth_17" },
	{ value = "meeting", text = "Reunión", icon = "Interface\\Icons\\INV_Misc_Note_02" },
	{ value = "other", text = "Personalizado", icon = "Interface\\Icons\\INV_Misc_QuestionMark" },
}
local KIND_BY = {}
for _, k in ipairs(KINDS) do KIND_BY[k.value] = k end

local STATUS = {
	{ key = "yes", text = "Asisto" }, { key = "late", text = "Tarde" },
	{ key = "maybe", text = "Tentativo" }, { key = "no", text = "No voy" },
}

local view = { year = tonumber(date("%Y")), month = tonumber(date("%m")), day = tonumber(date("%d")), event = nil }

local function DayStart(y, m, d) return time({ year = y, month = m, day = d, hour = 0, min = 0, sec = 0 }) end

local function EventsOnDay(y, m, d)
	local a = DayStart(y, m, d)
	local b = a + 86400
	local out = {}
	for _, e in ipairs(H.Live("events")) do
		if e.when and e.when >= a and e.when < b then out[#out + 1] = e end
	end
	table.sort(out, function(x, y2) return x.when < y2.when end)
	return out
end

local function RosterName(id)
	local r = id and H.G().rosters[id]
	return r and not r.del and r.name or nil
end

local function SignupsFor(ev)
	local out = {}
	for key, s in pairs(H.G().signups) do
		if type(s) == "table" and not s.del then
			local eid, who = key:match("^(.-)|(.+)$")
			if eid == ev.id then out[who] = s end
		end
	end
	return out
end

-------------------------------------------------------------------------------
-- Anuncio del evento en el tablón (un anuncio por evento: si se vuelve a anunciar, se actualiza)
-------------------------------------------------------------------------------
local function AnnounceEvent(ev, isNew)
	local kind = KIND_BY[ev.kind] or KIND_BY.other
	local lines = {}
	lines[#lines + 1] = ("%s %s · %dh · %s"):format(H.DayName(ev.when), date("%d/%m %H:%M", ev.when), ev.dur or 3,
		ev.raidName and (kind.text .. ": " .. ev.raidName) or kind.text)
	local core = RosterName(ev.core)
	if core then lines[#lines + 1] = L("Core: ") .. core end
	if ev.desc and H.Trim(ev.desc) ~= "" then lines[#lines + 1] = "\n" .. H.Trim(ev.desc) end
	local links = {}
	for _, k in ipairs(H.EVENT_LINKS) do
		if (ev[k.key] or "") ~= "" then links[#links + 1] = L(k.title) .. ": " .. ev[k.key] end
	end
	if #links > 0 then lines[#lines + 1] = "\n" .. table.concat(links, "\n") end
	lines[#lines + 1] = "\n" .. L("Anotate desde GuildHub › Calendario.")
	local id = "ev-" .. ev.id
	local prev = H.G().board[id]
	H.Sync:Publish("board", id, {
		id = id, ev = ev.id,
		title = (isNew and L("Nuevo evento: %s") or L("Evento actualizado: %s")):format(ev.title or "?"),
		body = table.concat(lines, "\n"),
		author = H.Me(), created = (prev and not prev.del and prev.created) or H.Now(),
	})
end

-------------------------------------------------------------------------------
-- Editor de eventos (oficiales)
-------------------------------------------------------------------------------
local editor
local function OpenEditor(ev)
	if not editor then
		editor = UI.Window("GuildHubEventEditor", L("Evento"), 460, 548)
		editor:SetFrameStrata("DIALOG")
		local y = -36
		local function Label(text) local t = UI.Text(editor, "GameFontNormalSmall", text); t:SetPoint("TOPLEFT", 12, y); y = y - 16; return t end
		Label(L("Título"))
		editor.titleE = UI.Edit(editor, 436, 22, { max = 80 }); editor.titleE:SetPoint("TOPLEFT", 12, y); y = y - 32
		Label(L("Fecha (dd/mm/aaaa)          Hora (hh:mm)          Duración (horas)"))
		editor.dateE = UI.Edit(editor, 120, 22, { max = 10 }); editor.dateE:SetPoint("TOPLEFT", 12, y)
		editor.timeE = UI.Edit(editor, 80, 22, { max = 5 }); editor.timeE:SetPoint("TOPLEFT", 168, y)
		editor.durE = UI.Edit(editor, 60, 22, { max = 4 }); editor.durE:SetPoint("TOPLEFT", 300, y); y = y - 32
		Label(L("Tipo                                         Core / roster"))
		editor.kind = "raid"
		editor.kindD = UI.Dropdown(editor, 170, function() return KINDS end, function() return editor.kind end, function(v) editor.kind = v; editor:SyncRaid() end)
		editor.kindD:SetPoint("TOPLEFT", 12, y)
		editor.core = false
		editor.coreD = UI.Dropdown(editor, 200, function()
			local t = { { value = false, text = L("— Ninguno —") } }
			for _, r in ipairs(H.Live("rosters")) do t[#t + 1] = { value = r.id, text = r.name } end
			return t
		end, function() return editor.core end, function(v) editor.core = v end)
		editor.coreD:SetPoint("TOPLEFT", 196, y); y = y - 32
		editor.raidLabel = Label(L("Banda (sólo eventos de banda)          Imagen del banner"))
		editor.raid = false
		editor.raidD = UI.Dropdown(editor, 210, H.RaidItems, function() return editor.raid end, function(v)
			editor.raid = v
			-- con título vacío (o el de otra banda), se usa el nombre de la banda
			local cur = H.Trim(editor.titleE:GetText())
			if v and (cur == "" or cur == editor.autoTitle) then
				editor.autoTitle = H.RaidName(v)
				editor.titleE:SetText(editor.autoTitle)
			end
			editor:SyncRaid()
		end)
		editor.raidD:SetPoint("TOPLEFT", 12, y)
		editor.banner = false
		editor.bannerD = UI.Dropdown(editor, 224, H.BannerItems, function() return editor.banner end, function(v) editor.banner = v; editor:SyncRaid() end)
		editor.bannerD:SetPoint("TOPLEFT", 224, y); y = y - 30
		editor.preview = editor:CreateTexture(nil, "ARTWORK")
		editor.preview:SetPoint("TOPLEFT", 12, y); editor.preview:SetSize(96, 56)
		editor.previewNone = UI.Text(editor, "GameFontDisableSmall", L("Sin imagen: agregá banners propios con tools\\ConvertBanners.ps1 (ver LEEME)."), "CENTER")
		editor.previewNone:SetPoint("TOPLEFT", 12, y - 20); editor.previewNone:SetWidth(436); editor.previewNone:SetJustifyH("LEFT")
		y = y - 64
		function editor:SyncRaid()
			local isRaid = self.kind == "raid"
			if isRaid then self.raidD:Enable() else self.raidD:Disable() end
			local p, w, h = H.EventBanner({ kind = self.kind, raid = isRaid and self.raid or nil, banner = self.banner or nil })
			self.previewNone:SetShown(not H.SetBanner(self.preview, p, w, h))
		end
		Label(L("Enlace del raid planner                                   Enlace del soft reserve"))
		editor.links = {}
		for i, kind in ipairs(H.EVENT_LINKS) do
			local e = UI.Edit(editor, 212, 22, { max = 200 })
			e:SetPoint("TOPLEFT", 12 + (i - 1) * 224, y)
			editor.links[kind.key] = e
		end
		y = y - 32
		Label(L("Descripción"))
		editor.desc = UI.Edit(editor, 436, 110, { multi = true, max = 1500 }); editor.desc:SetPoint("TOPLEFT", 12, y)
		editor.save = UI.Button(editor, L("Guardar"), 100, 24, function()
			local title = H.Trim(editor.titleE:GetText())
			local d, mo, yr = editor.dateE:GetText():match("^(%d+)/(%d+)/(%d+)$")
			local hh, mm = editor.timeE:GetText():match("^(%d+):(%d+)$")
			if title == "" or not d or not hh then H.Print(L("Completá título, fecha (dd/mm/aaaa) y hora (hh:mm).")) return end
			yr = tonumber(yr); if yr < 100 then yr = yr + 2000 end
			local when = time({ year = yr, month = tonumber(mo), day = tonumber(d), hour = tonumber(hh), min = tonumber(mm), sec = 0 })
			local id = editor.ev and editor.ev.id or H.NewID()
			local item = {
				id = id, title = title, when = when, dur = tonumber(editor.durE:GetText()) or 3,
				kind = editor.kind, core = editor.core or nil, desc = editor.desc:GetText(),
				raid = (editor.kind == "raid" and editor.raid) or nil,
				raidName = (editor.kind == "raid" and editor.raid) and H.RaidName(editor.raid) or nil,
				banner = editor.banner or nil,
				author = editor.ev and editor.ev.author or H.Me(),
			}
			for _, kind in ipairs(H.EVENT_LINKS) do
				local u = H.CleanURL(editor.links[kind.key]:GetText())
				item[kind.key] = u ~= "" and u or nil
			end
			H.Sync:Publish("events", id, item)
			if editor.announceValue then
				AnnounceEvent(item, editor.ev == nil)
				H.Print(L("Evento anunciado en el tablón del gremio."))
			end
			editor:Hide()
		end)
		editor.save:SetPoint("BOTTOMRIGHT", -12, 10)
		editor.announce = UI.Check(editor, L("Anunciar en el tablón del gremio"),
			function() return editor.announceValue end, function(v) editor.announceValue = v end,
			L("Publica (o actualiza) un anuncio con fecha, hora, banda, core, descripción y enlaces."))
		editor.announce:SetPoint("BOTTOMLEFT", 10, 10)
		editor.del = UI.Button(editor, L("Borrar"), 90, 24, function()
			if not editor.ev then return end
			UI.Confirm(L("¿Borrar el evento para todo el gremio?"), function()
				local post = H.G().board["ev-" .. editor.ev.id]
				if post and not post.del then H.Sync:Delete("board", "ev-" .. editor.ev.id) end
				H.Sync:Delete("events", editor.ev.id); view.event = nil; editor:Hide()
			end)
		end)
		editor.del:SetPoint("RIGHT", editor.save, "LEFT", -8, 0)
	end
	editor.ev = ev
	editor.titleE:SetText(ev and ev.title or "")
	local when = ev and ev.when or (DayStart(view.year, view.month, view.day) + 21 * 3600)
	editor.dateE:SetText(date("%d/%m/%Y", when))
	editor.timeE:SetText(date("%H:%M", when))
	editor.durE:SetText(tostring(ev and ev.dur or 3))
	editor.kind = ev and ev.kind or "raid"
	editor.core = ev and ev.core or false
	editor.raid = ev and ev.raid or false
	editor.banner = ev and ev.banner or false
	editor.autoTitle = ev and ev.raidName or nil
	editor.desc:SetText(ev and ev.desc or "")
	for _, kind in ipairs(H.EVENT_LINKS) do editor.links[kind.key]:SetText(ev and ev[kind.key] or "") end
	editor.del:SetShown(ev ~= nil)
	editor.announceValue = ev == nil      -- al crear: anunciar por defecto; al editar: a elección
	editor.announce:Refresh()
	editor.title:SetText(ev and L("Editar evento") or L("Nuevo evento"))
	editor:Show()
	editor.kindD:Refresh(); editor.coreD:Refresh(); editor.raidD:Refresh(); editor.bannerD:Refresh()
	editor:SyncRaid()
end

-------------------------------------------------------------------------------
-- Página
-------------------------------------------------------------------------------
-------------------------------------------------------------------------------
-- Ausencias avisadas: cualquiera carga las suyas; se ven en el calendario y en las
-- inscripciones de los eventos de esos días.
-------------------------------------------------------------------------------
local awayWin
local function OpenAway()
	if not awayWin then
		local w = UI.Window("GuildHubAway", L("Mis ausencias"), 460, 380)
		local info = UI.Text(w, "GameFontDisableSmall",
			L("Avisá los días que no vas a estar. Lo ve todo el gremio: en el calendario y en las inscripciones de los eventos de esos días. Vale para todos tus personajes."))
		info:SetPoint("TOPLEFT", 14, -40); info:SetWidth(432); info:SetJustifyH("LEFT")
		local l1 = UI.Text(w, "GameFontNormalSmall", L("Desde (dd/mm)")); l1:SetPoint("TOPLEFT", 14, -82)
		w.from = UI.Edit(w, 90, 22, { max = 10 }); w.from:SetPoint("TOPLEFT", 14, -98)
		local l2 = UI.Text(w, "GameFontNormalSmall", L("Hasta (dd/mm)")); l2:SetPoint("TOPLEFT", 114, -82)
		w.to = UI.Edit(w, 90, 22, { max = 10 }); w.to:SetPoint("TOPLEFT", 114, -98)
		local l3 = UI.Text(w, "GameFontNormalSmall", L("Motivo (opcional)")); l3:SetPoint("TOPLEFT", 214, -82)
		w.why = UI.Edit(w, 232, 22, { max = 80 }); w.why:SetPoint("TOPLEFT", 214, -98)
		w.add = UI.Button(w, L("Avisar ausencia"), 140, 24, function()
			local from = H.Away.ParseDate(w.from:GetText())
			local to = H.Away.ParseDate(w.to:GetText() ~= "" and w.to:GetText() or w.from:GetText())
			if not from or not to then H.Print(L("Fecha inválida: usá día/mes, por ejemplo 24/12.")) return end
			if to < from then
				-- "28/12 al 03/01": el hasta es del año siguiente
				local t = date("*t", to)
				to = time({ year = t.year + 1, month = t.month, day = t.day, hour = 0 })
			end
			H.Away.Add(from, to, H.Trim(w.why:GetText()))
			w.from:SetText(""); w.to:SetText(""); w.why:SetText("")
		end)
		w.add:SetPoint("TOPLEFT", 14, -130)
		local lp = UI.Panel(w)
		lp:SetPoint("TOPLEFT", 10, -164); lp:SetPoint("BOTTOMRIGHT", -10, 10)
		w.list = UI.List(lp, 22, function(row)
			row.text = UI.Text(row, "GameFontHighlightSmall"); row.text:SetPoint("LEFT", 6, 0); row.text:SetPoint("RIGHT", -70, 0); row.text:SetWordWrap(false)
			row.del = UI.Button(row, L("Quitar"), 56, 18, function(self)
				local it = self:GetParent().item
				if it then H.Away.Remove(it.key) end
			end)
			row.del:SetPoint("RIGHT", -4, 0)
		end, function(row, a)
			row.text:SetText(("%s - %s  |cffaaaaaa%s|r"):format(date("%d/%m/%Y", a.from), date("%d/%m/%Y", a.to), a.why or ""))
		end)
		w.list:SetPoint("TOPLEFT", 4, -4); w.list:SetPoint("BOTTOMRIGHT", -4, 4)
		w.empty = UI.Text(lp, "GameFontDisable", L("No avisaste ausencias."), "CENTER"); w.empty:SetPoint("CENTER")
		function w:Update()
			local mine = H.Away.Mine()
			self.list:SetItems(mine)
			self.empty:SetShown(#mine == 0)
		end
		w:SetScript("OnShow", w.Update)
		H:On("GH_DATA_CHANGED", H.Debounce(0.5, function() if w:IsShown() then w:Update() end end))
		awayWin = w
	end
	awayWin:Show()
	awayWin:Update()
end
H.OpenAway = OpenAway

local function Build(f)
	local hdr = UI.Header(f, L("Calendario"))
	hdr:SetPoint("TOPLEFT", 4, -4)

	local grid = UI.Panel(f)
	grid:SetPoint("TOPLEFT", 0, -30); grid:SetSize(552, 420)
	f.monthLabel = UI.Text(grid, "GameFontNormalLarge", nil, "CENTER")
	f.monthLabel:SetPoint("TOP", 0, -8)
	local prev = UI.Button(grid, "<", 26, 22, function()
		view.month = view.month - 1; if view.month < 1 then view.month = 12; view.year = view.year - 1 end; UI.RefreshCurrent()
	end)
	prev:SetPoint("TOPLEFT", 8, -6)
	local nextB = UI.Button(grid, ">", 26, 22, function()
		view.month = view.month + 1; if view.month > 12 then view.month = 1; view.year = view.year + 1 end; UI.RefreshCurrent()
	end)
	nextB:SetPoint("TOPRIGHT", -8, -6)
	local today = UI.Button(grid, L("Hoy"), 46, 22, function()
		view.year, view.month, view.day = tonumber(date("%Y")), tonumber(date("%m")), tonumber(date("%d")); UI.RefreshCurrent()
	end)
	today:SetPoint("RIGHT", nextB, "LEFT", -4, 0)

	local names = { L("Lun"), L("Mar"), L("Mié"), L("Jue"), L("Vie"), L("Sáb"), L("Dom") }
	local cw, ch = 76, 60
	for i, n in ipairs(names) do
		local t = UI.Text(grid, "GameFontDisableSmall", n, "CENTER")
		t:SetPoint("TOPLEFT", 10 + (i - 1) * cw, -36); t:SetWidth(cw)
	end
	f.cells = {}
	for i = 1, 42 do
		local c = CreateFrame("Button", nil, grid, "BackdropTemplate")
		c:SetSize(cw - 2, ch - 2)
		c:SetPoint("TOPLEFT", 10 + ((i - 1) % 7) * cw, -52 - math.floor((i - 1) / 7) * ch)
		UI.Backdrop(c, 0.5, 0.12)
		c.num = UI.Text(c, "GameFontHighlightSmall"); c.num:SetPoint("TOPLEFT", 4, -3)
		c.away = UI.Text(c, "GameFontDisableSmall", nil, "RIGHT"); c.away:SetPoint("TOPRIGHT", -3, -3)
		-- hasta 3 líneas chicas: títulos de los eventos (y el core si hay uno solo)
		c.lines = {}
		local font = GameFontNormalSmall:GetFont()
		for j = 1, 3 do
			local fs = c:CreateFontString(nil, "OVERLAY")
			fs:SetFont(font, 10, "")
			fs:SetShadowColor(0, 0, 0, 1); fs:SetShadowOffset(1, -1)
			fs:SetPoint("TOPLEFT", 4, -16 - (j - 1) * 12); fs:SetWidth(cw - 7)
			fs:SetJustifyH("LEFT"); fs:SetWordWrap(false)
			c.lines[j] = fs
		end
		c:SetScript("OnEnter", function(self)
			local hasEv, hasAway = self.evs and #self.evs > 0, self.awayList and #self.awayList > 0
			if not hasEv and not hasAway then return end
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			for _, e in ipairs(self.evs or {}) do
				local core = RosterName(e.core)
				GameTooltip:AddLine(("|T%s:14|t %s  %s"):format((KIND_BY[e.kind] or KIND_BY.other).icon, date("%H:%M", e.when), e.title or "?"), 1, 0.82, 0)
				if core then GameTooltip:AddLine("    " .. L("Core: ") .. core, 0.8, 0.8, 0.8) end
			end
			if hasAway then
				GameTooltip:AddLine(L("Ausentes (avisaron):"), 1, 0.5, 0.5)
				for _, a in ipairs(self.awayList) do
					GameTooltip:AddLine("    " .. H.ColorName(a.who, H.roster[a.who] and H.roster[a.who].class) .. (a.why and ("  |cffaaaaaa" .. a.why .. "|r") or ""))
				end
			end
			GameTooltip:Show()
		end)
		c:SetScript("OnLeave", function() GameTooltip:Hide() end)
		c:SetScript("OnClick", function(self)
			if self.d then view.year, view.month, view.day = self.y, self.m, self.d; view.event = nil; UI.RefreshCurrent() end
		end)
		f.cells[i] = c
	end
	f.newEv = UI.Button(f, L("+ Nuevo evento"), 130, 22, function() OpenEditor(nil) end)
	f.newEv:SetPoint("TOPLEFT", grid, "BOTTOMLEFT", 0, -8)
	f.awayBtn = UI.Button(f, L("Avisar ausencia"), 130, 22, OpenAway, L("Cargá los días que no vas a estar: lo ve todo el gremio."))
	f.awayBtn:SetPoint("TOPRIGHT", grid, "BOTTOMRIGHT", 0, -8)

	-- Lista del día
	local dayPanel = UI.Panel(f)
	dayPanel:SetPoint("TOPLEFT", grid, "TOPRIGHT", 8, 0); dayPanel:SetPoint("TOPRIGHT", 0, -30); dayPanel:SetHeight(124)
	f.dayLabel = UI.Text(dayPanel, "GameFontNormal")
	f.dayLabel:SetPoint("TOPLEFT", 10, -8)
	f.dayList = UI.List(dayPanel, 22, function(row)
		row.icon = row:CreateTexture(nil, "ARTWORK"); row.icon:SetSize(18, 18); row.icon:SetPoint("LEFT", 4, 0)
		row.text = UI.Text(row, "GameFontHighlightSmall"); row.text:SetPoint("LEFT", 26, 0); row.text:SetPoint("RIGHT", -4, 0)
		row.text:SetWordWrap(false)
		row:SetScript("OnClick", function(self) view.event = self.item and self.item.id; UI.RefreshCurrent() end)
	end, function(row, e)
		row.icon:SetTexture((KIND_BY[e.kind] or KIND_BY.other).icon)
		local sel = view.event == e.id and "|cffffd100" or ""
		row.text:SetText(("%s%s  %s|r"):format(sel, date("%H:%M", e.when), e.title or "?"))
	end)
	f.dayList:SetPoint("TOPLEFT", 4, -28); f.dayList:SetPoint("BOTTOMRIGHT", -4, 4)

	-- Detalle del evento
	local det = UI.Panel(f)
	det:SetPoint("TOPLEFT", dayPanel, "BOTTOMLEFT", 0, -8); det:SetPoint("BOTTOMRIGHT", 0, 0)
	f.det = det
	-- foto del evento (enmarcada, a la derecha)
	f.picFrame = CreateFrame("Frame", nil, det, "BackdropTemplate")
	f.picFrame:SetSize(288, 162); f.picFrame:SetPoint("TOP", det, "TOP", 0, -98)
	UI.Backdrop(f.picFrame, 1, 0.45)
	f.banner = f.picFrame:CreateTexture(nil, "ARTWORK")
	f.banner:SetPoint("TOPLEFT", 1, -1); f.banner:SetPoint("BOTTOMRIGHT", -1, 1)
	f.evTitle = UI.Text(det, "GameFontNormalLarge"); f.evTitle:SetPoint("TOPLEFT", 10, -10); f.evTitle:SetPoint("RIGHT", -96, 0)
	f.evTitle:SetWordWrap(false)
	-- cuenta regresiva (se actualiza cada segundo mientras se ve)
	f.evTimer = UI.Text(det, "GameFontHighlight")
	f.evTimer:SetPoint("TOPLEFT", 10, -32); f.evTimer:SetPoint("RIGHT", -10, 0)
	local acc = 0
	det:SetScript("OnUpdate", function(_, e)
		acc = acc + e
		if acc < 1 then return end
		acc = 0
		if f.curEv then f.evTimer:SetText(H.EventCountdown(f.curEv)) end
	end)
	f.evEdit = UI.Button(det, L("Editar"), 80, 22, function() if f.curEv then OpenEditor(f.curEv) end end)
	f.evEdit:SetPoint("TOPRIGHT", -8, -8)
	f.evMeta = UI.Text(det, "GameFontHighlightSmall"); f.evMeta:SetPoint("TOPLEFT", 10, -50); f.evMeta:SetPoint("RIGHT", -10, 0)
	f.evDesc = UI.Text(det, "GameFontHighlightSmall"); f.evDesc:SetPoint("TOPLEFT", 10, -68); f.evDesc:SetPoint("RIGHT", -10, 0)
	f.evDesc:SetHeight(26); f.evDesc:SetJustifyV("TOP")
	f.signBtns = {}
	for i, s in ipairs(STATUS) do
		local b = UI.Button(det, s.text, 80, 22, function()
			if not f.curEv then return end
			local key = f.curEv.id .. "|" .. H.Me()
			H.Sync:Publish("signups", key, { status = s.key })
		end)
		b:SetPoint("TOPLEFT", 10 + (i - 1) * 84, -122)
		f.signBtns[i] = b
	end
	-- enlaces del evento (raid planner / soft reserve) y ficha del core
	f.evLinks = {}
	local prevLink
	for i, kind in ipairs(H.EVENT_LINKS) do
		local b = UI.Button(det, L(kind.label), 96, 22, function()
			if f.curEv then H.CopyEventLink(f.curEv, kind) end
		end, L("Clic para copiar el enlace."))
		if prevLink then b:SetPoint("LEFT", prevLink, "RIGHT", 6, 0) else b:SetPoint("TOPLEFT", 10, -96) end
		prevLink = b
		f.evLinks[i] = b
	end
	f.evCard = UI.Button(det, L("Ficha del core"), 110, 22, function()
		if f.curEv and f.curEv.core then H.ShowCore(f.curEv.core) end
	end)
	f.evCard:SetPoint("LEFT", prevLink, "RIGHT", 6, 0)
	f.signSummary = UI.Text(det, "GameFontHighlightSmall"); f.signSummary:SetPoint("TOPLEFT", 10, -152); f.signSummary:SetPoint("RIGHT", -10, 0)
	f.signList = UI.List(det, 16, function(row)
		row.a = UI.Text(row, "GameFontHighlightSmall"); row.a:SetPoint("LEFT", 6, 0); row.a:SetWidth(150); row.a:SetWordWrap(false)
		row.b = UI.Text(row, "GameFontHighlightSmall"); row.b:SetPoint("LEFT", 160, 0); row.b:SetPoint("RIGHT", -4, 0); row.b:SetWordWrap(false)
	end, function(row, it)
		row.a:SetText(H.ColorName(it.name, it.class))
		row.b:SetText(it.status)
	end)
	f.signList:SetPoint("TOPLEFT", 6, -172); f.signList:SetPoint("BOTTOMRIGHT", -6, 6)
	f.noEv = UI.Text(det, "GameFontDisable", L("Elegí un evento."), "CENTER")
	f.noEv:SetPoint("CENTER")
end

local MONTHS = { "Enero", "Febrero", "Marzo", "Abril", "Mayo", "Junio", "Julio", "Agosto", "Septiembre", "Octubre", "Noviembre", "Diciembre" }

local function Refresh(f)
	f.newEv:SetShown(H.CanEdit())
	f.monthLabel:SetText(MONTHS[view.month] .. " " .. view.year)
	local first = DayStart(view.year, view.month, 1)
	local wday = tonumber(date("%w", first))           -- 0 = domingo
	local offset = (wday + 6) % 7                      -- semana desde el lunes
	local daysInMonth = tonumber(date("%d", DayStart(view.month == 12 and view.year + 1 or view.year, view.month == 12 and 1 or view.month + 1, 1) - 3600))
	local todayY, todayM, todayD = tonumber(date("%Y")), tonumber(date("%m")), tonumber(date("%d"))
	-- contar eventos por día del mes visible
	local perDay = {}
	local monthEnd = first + daysInMonth * 86400 + 3600
	for _, e in ipairs(H.Live("events")) do
		if e.when and e.when >= first and e.when < monthEnd then
			local d = tonumber(date("%d", e.when))
			perDay[d] = perDay[d] or {}
			table.insert(perDay[d], e)
		end
	end
	for i, c in ipairs(f.cells) do
		local d = i - offset
		if d >= 1 and d <= daysInMonth then
			c.y, c.m, c.d = view.year, view.month, d
			c.num:SetText(d)
			c.awayList = H.Away.OnDay(DayStart(view.year, view.month, d))
			c.away:SetText(#c.awayList > 0 and ("|cffff8080" .. (L("%d aus.")):format(#c.awayList) .. "|r") or "")
			local evs = perDay[d]
			if evs then table.sort(evs, function(a, b) return a.when < b.when end) end
			c.evs = evs
			local lines = {}
			if evs and #evs == 1 then
				local e = evs[1]
				lines[1] = "|cffffd100" .. (e.title or "?") .. "|r"
				lines[2] = "|cffdddddd" .. date("%H:%M", e.when) .. "|r"
				local core = RosterName(e.core)
				if core then lines[3] = "|cff9999ff" .. core .. "|r" end
			elseif evs then
				for j, e in ipairs(evs) do
					if j == 3 and #evs > 3 then lines[3] = ("|cffaaaaaa+%d|r"):format(#evs - 2) break end
					lines[j] = "|cffffd100" .. (e.title or "?") .. "|r"
				end
			end
			for j = 1, 3 do c.lines[j]:SetText(lines[j] or "") end
			local isToday = view.year == todayY and view.month == todayM and d == todayD
			local isSel = d == view.day
			if isSel then c:SetBackdropBorderColor(UI.ACCENT[1], UI.ACCENT[2], UI.ACCENT[3], 1)
			elseif isToday then c:SetBackdropBorderColor(0.3, 0.7, 1, 1)
			else c:SetBackdropBorderColor(0.14, 0.14, 0.16, 1) end
			c:SetBackdropColor(evs and 0.12 or 0.06, evs and 0.1 or 0.065, 0.08, 0.6)
			c:Show()
		else
			c.d = nil
			c:Hide()
		end
	end
	if view.day > daysInMonth then view.day = daysInMonth end

	local dayEvents = EventsOnDay(view.year, view.month, view.day)
	f.dayLabel:SetText(("%s %d de %s"):format(H.DayName(DayStart(view.year, view.month, view.day)), view.day, MONTHS[view.month]))
	f.dayList:SetItems(dayEvents)
	if not view.event and dayEvents[1] then view.event = dayEvents[1].id end

	local ev = view.event and H.G().events[view.event]
	if ev and ev.del then ev = nil end
	f.curEv = ev
	local show = ev ~= nil
	for _, r in ipairs({ f.evTitle, f.evTimer, f.evMeta, f.evDesc, f.signSummary, f.signList }) do r:SetShown(show) end
	for _, b in ipairs(f.signBtns) do b:SetShown(show and IsInGuild()) end
	f.evEdit:SetShown(show and H.CanEdit())
	local evCore = show and ev.core and H.G().rosters[ev.core]
	if evCore and evCore.del then evCore = nil end
	-- con foto: va grande y centrada debajo de la descripción; lo demás baja
	f.picFrame:Show()
	local hasBanner = (show and H.SetBanner(f.banner, H.EventBanner(ev))) and true or false
	f.picFrame:SetShown(hasBanner)
	local yOff = hasBanner and 168 or 0
	for i, b in ipairs(f.signBtns) do
		b:ClearAllPoints(); b:SetPoint("TOPLEFT", 10 + (i - 1) * 84, -122 - yOff)
	end
	f.signSummary:SetPoint("TOPLEFT", 10, -152 - yOff)
	f.signList:SetPoint("TOPLEFT", 6, -172 - yOff)
	local chain = {}
	for i, b in ipairs(f.evLinks) do
		local url = show and ev[H.EVENT_LINKS[i].key]
		b:SetShown(url ~= nil and url ~= "")
		if b:IsShown() then chain[#chain + 1] = b end
	end
	f.evCard:SetShown(evCore ~= nil)
	if evCore then chain[#chain + 1] = f.evCard end
	for i, b in ipairs(chain) do
		b:ClearAllPoints()
		if i == 1 then b:SetPoint("TOPLEFT", 10, -96 - yOff) else b:SetPoint("LEFT", chain[i - 1], "RIGHT", 6, 0) end
	end
	f.noEv:SetShown(not show)
	if not show then return end

	ev.id = ev.id or view.event
	local kind = KIND_BY[ev.kind] or KIND_BY.other
	f.evTitle:SetText(("|T%s:18|t %s"):format(kind.icon, ev.title or "?"))
	f.evTimer:SetText(H.EventCountdown(ev))
	local core = RosterName(ev.core)
	f.evMeta:SetText((L("%s %s · %dh · %s%s · por %s")):format(H.DayName(ev.when), date("%d/%m %H:%M", ev.when), ev.dur or 3,
		(ev.raidName and ev.raidName ~= ev.title) and (kind.text .. ": " .. ev.raidName) or kind.text, core and (L(" · Core: ") .. core) or "", H.Short(ev.author or ev.by)))
	f.evDesc:SetText(ev.desc or "")

	-- inscripciones
	local signs = SignupsFor(ev)
	local counts = { yes = 0, late = 0, maybe = 0, no = 0 }
	local items = {}
	local roles = { TANK = 0, HEALER = 0, MELEE = 0, RANGED = 0 }
	for who, s in pairs(signs) do
		counts[s.status] = (counts[s.status] or 0) + 1
		local class = H.roster[who] and H.roster[who].class or (H.G().profiles[who] and H.G().profiles[who].class)
		if s.status == "yes" or s.status == "late" then
			local role = H.RoleOf(who, class); roles[role] = roles[role] + 1
		end
		items[#items + 1] = { name = who, class = class, status = (H.SIGN_TEXT and H.SIGN_TEXT[s.status] or s.status), order = s.status }
	end
	-- miembros del core sin responder
	local rr = ev.core and H.G().rosters[ev.core]
	if rr and not rr.del and rr.members then
		for who in pairs(rr.members) do
			if not signs[who] then
				local aw = H.Away.At(who, ev.when)
				items[#items + 1] = { name = who, class = H.roster[who] and H.roster[who].class, order = aw and "no" or "zz",
					status = aw and (L("|cffff8080Ausente (avisó)|r") .. (aw.why and (" · " .. aw.why) or "")) or L("|cff888888Sin responder (core)|r") }
			end
		end
	end
	local ord = { yes = 1, late = 2, maybe = 3, no = 4, zz = 5 }
	table.sort(items, function(a, b)
		if a.order ~= b.order then return (ord[a.order] or 9) < (ord[b.order] or 9) end
		return a.name < b.name
	end)
	f.signSummary:SetText((L("|cff40ff40%d asisten|r · |cffffd100%d tarde|r · |cffffa040%d tentativos|r · |cffff4040%d no|r      T %d · S %d · CaC %d · Dist %d")):format(
		counts.yes, counts.late, counts.maybe, counts.no, roles.TANK, roles.HEALER, roles.MELEE, roles.RANGED))
	f.signList:SetItems(items)
end

UI.RegisterPage("calendar", "Calendario", "Interface\\Icons\\INV_Misc_PocketWatch_01", Build, Refresh, 30)

function H.OpenEvent(ev)
	view.year, view.month, view.day = tonumber(date("%Y", ev.when)), tonumber(date("%m", ev.when)), tonumber(date("%d", ev.when))
	view.event = ev.id
	UI.ShowPage("calendar")
end

-------------------------------------------------------------------------------
-- Recordatorios
-------------------------------------------------------------------------------
local reminded = {}
local function CheckReminders()
	if not IsInGuild() then return end
	local now = H.Now()
	local me = H.Me()
	for _, e in ipairs(H.Live("events")) do
		if e.when and e.when > now and e.when - now <= 15 * 60 and not reminded[e.id] then
			local s = H.G().signups[e.id .. "|" .. (me or "")]
			if not s or s.del or s.status ~= "no" then
				reminded[e.id] = true
				local msg = (L("%s empieza en %d min")):format(e.title or L("Evento"), math.ceil((e.when - now) / 60))
				if RaidNotice_AddMessage and RaidWarningFrame then
					RaidNotice_AddMessage(RaidWarningFrame, msg, ChatTypeInfo and ChatTypeInfo.RAID_WARNING or { r = 1, g = 0.8, b = 0 })
				end
				H.Print(msg)
				PlaySound(SOUNDKIT and SOUNDKIT.RAID_WARNING or 8959, "Master")
			end
		end
	end
end

H:On("GH_READY", function(isInitialLogin)
	if not isInitialLogin then return end
	C_Timer.After(12, function()
		if not IsInGuild() then return end
		local now = H.Now()
		local soon = {}
		for _, e in ipairs(H.Live("events")) do
			if e.when and e.when > now and e.when - now < 48 * 3600 then soon[#soon + 1] = e end
		end
		table.sort(soon, function(a, b) return a.when < b.when end)
		for _, e in ipairs(soon) do
			local s = H.G().signups[e.id .. "|" .. (H.Me() or "")]
			H.Print(L("Próximo: |cffffffff%s|r — %s %s%s"), e.title or "?", H.DayName(e.when), date("%d/%m %H:%M", e.when),
				(not s or s.del) and L(" |cffff8040(sin responder)|r") or "")
		end
	end)
end)
H.Ticker(60, CheckReminders)
H.LT(KINDS); H.LT(STATUS); H.LT(MONTHS)
H.MONTH_NAMES = MONTHS
