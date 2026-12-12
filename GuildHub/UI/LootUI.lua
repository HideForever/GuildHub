-- GuildHub :: historial de botín
local _, H = ...
local L = H.L
local UI = H.UI
local Loot = H.Loot

local state = { search = "", core = false, quality = false, days = 30, scope = false }

local ASSIGN = {
	{ value = false, text = "Sin clasificar" },
	{ value = "ms", text = "Principal (MS)" },
	{ value = "os", text = "Secundaria (OS)" },
	{ value = "alt", text = "Alter" },
	{ value = "de", text = "Desencantado" },
	{ value = "bank", text = "Banco del gremio" },
}
local ASSIGN_NAME = {}
for _, a in ipairs(ASSIGN) do if a.value then ASSIGN_NAME[a.value] = a.text end end

local DAY_ITEMS = {
	{ value = 7, text = "Últimos 7 días" }, { value = 30, text = "Últimos 30 días" },
	{ value = 90, text = "Últimos 90 días" }, { value = false, text = "Todo" },
}

local function QualityItems()
	local items = { { value = false, text = L("Toda calidad") } }
	for q = 2, 5 do
		local c = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
		local name = _G["ITEM_QUALITY" .. q .. "_DESC"] or (L("Calidad ") .. q)
		items[#items + 1] = { value = q, text = (c and c.hex or "") .. name .. L("|r o mejor") }
	end
	return items
end

local function CoreItems()
	local items = { { value = false, text = L("Todos los cores") } }
	for id, r in pairs(H.G().rosters) do
		if type(r) == "table" and not r.del then items[#items + 1] = { value = id, text = r.name or id } end
	end
	return items
end

local function ScopeItems()
	local recs = {}
	for _, r in ipairs(Loot.List()) do recs[#recs + 1] = { kind = Loot.Kind(r), zone = r.zone } end
	return H.RaidLog.ScopeItems(recs, true)
end

local function Filtered()
	local search = state.search:lower()
	local minAt = state.days and (H.Now() - state.days * 86400) or 0
	return Loot.List(function(r)
		if (r.at or 0) < minAt then return false end
		if state.core and r.core ~= state.core then return false end
		if not H.RaidLog.ScopeMatch(state.scope, Loot.Kind(r), r.zone) then return false end
		if state.quality and (r.q or 0) < state.quality then return false end
		if search ~= "" then
			local hay = ((r.w or "") .. " " .. ((r.item or ""):match("%[(.-)%]") or "") .. " " .. (r.boss or "") .. " " .. (r.note or "")):lower()
			if not hay:find(search, 1, true) then return false end
		end
		return true
	end)
end

-- Editor de una entrega (oficiales)
local editor
local function OpenEditor(r)
	if not editor then
		editor = UI.Window("GuildHubLootEditor", L("Entrega de botín"), 380, 190)
		editor:SetFrameStrata("DIALOG")
		editor.item = UI.Text(editor, "GameFontHighlight"); editor.item:SetPoint("TOPLEFT", 10, -34); editor.item:SetWidth(360)
		local l1 = UI.Text(editor, "GameFontNormalSmall", L("Asignación")); l1:SetPoint("TOPLEFT", 10, -62)
		editor.assign = UI.Dropdown(editor, 180, function() return ASSIGN end, function() return editor.cur end, function(v) editor.cur = v end)
		editor.assign:SetPoint("TOPLEFT", 90, -58)
		local l2 = UI.Text(editor, "GameFontNormalSmall", L("Nota")); l2:SetPoint("TOPLEFT", 10, -94)
		editor.note = UI.Edit(editor, 270, 22, { max = 120 })
		editor.note:SetPoint("TOPLEFT", 90, -90)
		editor.save = UI.Button(editor, L("Guardar"), 90, 22, function()
			Loot.Edit(editor.key, { a = editor.cur or false, note = H.Trim(editor.note:GetText()) })
			editor:Hide()
		end)
		editor.save:SetPoint("BOTTOMRIGHT", -10, 10)
		editor.del = UI.Button(editor, L("Borrar"), 80, 22, function()
			local key = editor.key
			UI.Confirm(L("¿Borrar esta entrega del historial para todo el gremio?"), function()
				if H.CanEdit() then H.Sync:Delete("loot", key) else H.G().loot[key] = nil; H:Fire("GH_DATA_CHANGED", "loot") end
				editor:Hide()
			end)
		end)
		editor.del:SetPoint("RIGHT", editor.save, "LEFT", -8, 0)
	end
	editor.key = r.id
	editor.cur = r.a or false
	editor.item:SetText(("%s  »  %s"):format(r.item or "?", H.ColorName(r.w or "?", r.c)))
	editor.note:SetText(r.note or "")
	editor:Show()
	editor.assign:Refresh()
end

-- Reservas de botín (listas "jugador: objeto"; una lista activa a la vez), dentro de su pestaña
-- Importar la planilla CSV de softres.it
local importWin
local function ImportCSV(onDone)
	if not importWin then
		local w = UI.Window("GuildHubSRImport", L("Importar reservas de softres.it"), 560, 390)
		w:SetFrameStrata("DIALOG")
		local t = UI.Text(w, "GameFontDisableSmall", L("En softres.it exportá la planilla en CSV, copiala entera (con la primera fila) y pegala acá."))
		t:SetPoint("TOPLEFT", 12, -40); t:SetPoint("RIGHT", -12, 0); t:SetJustifyH("LEFT")
		w.text = UI.Edit(w, 536, 260, { multi = true, max = 60000 })
		w.text:SetPoint("TOPLEFT", 12, -62)
		w.info = UI.Text(w, "GameFontHighlightSmall"); w.info:SetPoint("BOTTOMLEFT", 14, 18); w.info:SetPoint("RIGHT", -140, 0); w.info:SetJustifyH("LEFT")
		w.ok = UI.Button(w, L("Importar"), 120, 24, function()
			local text, n, meta = H.SR.FromCSV(w.text:GetText())
			if not text or n == 0 then
				w.info:SetText(L("|cffff6060No se reconoció la planilla: tiene que empezar con «Item Name,Item ID,...».|r"))
				return
			end
			w:Hide()
			w.cb(text, n, meta)
		end)
		w.ok:SetPoint("BOTTOMRIGHT", -12, 10)
		importWin = w
	end
	importWin.cb = onDone
	importWin.text:SetText(""); importWin.info:SetText("")
	importWin:Show()
	importWin.text.edit:SetFocus()
end

-- Nombre completo de un jugador escrito a medias (del grupo o del gremio).
local function FullName(typed)
	typed = H.Trim(typed or "")
	if typed == "" then return nil end
	local low, found = typed:lower(), nil
	local function Try(n)
		if not n then return end
		local l = n:lower()
		if l == low then found = n return true end
		if l:sub(1, #low) == low then
			if found == nil then found = n elseif found ~= n then found = false end
		end
	end
	for i = 1, GetNumGroupMembers() do
		local n = GetRaidRosterInfo(i)
		if n and Try(n) then return found end
	end
	for n in pairs(H.roster or {}) do if Try(n) then return found end end
	return found or typed
end

local function ResKey(e) return e.id and ("i" .. e.id) or ("n" .. (e.n or "?")) end

local function ResInfo(e)
	local get = (C_Item and C_Item.GetItemInfo) or GetItemInfo
	local name, link, _, _, _, _, _, _, _, tex = get(e.id or e.n or "")
	name, link, tex = H.Plain(name), H.Plain(link), H.Plain(tex)
	if not name and e.id and C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, e.id) end
	return link or name or (e.id and ("#" .. e.id)) or e.n or "?", tex or (e.id and H.Char.ItemIcon(e.id)) or "Interface\\Icons\\INV_Misc_QuestionMark", link
end

local function BuildReserves(p)
	local function Lists()
		local items = { { value = "_new", text = L("+ Nueva lista") } }
		for _, l in ipairs(H.Live("sr")) do
			items[#items + 1] = { value = l._key, text = (l.active and "|TInterface\\FriendsFrame\\StatusIcon-Online:12|t " or "") .. (l.name or l._key) }
		end
		return items
	end
	local info = UI.InfoCard(p, L("Reservas de botín"),
		L("Cada jugador reserva uno o más objetos. La lista activa se ve en las descripciones de los objetos, en la ventana de tiradas, en el consejo de botín y en el historial.\nImportá la planilla CSV de softres.it, agregá reservas a mano o escribilas: una por línea, |cffffffffJugador: objeto|r (nombre, número de objeto o enlace)."))
	local box = UI.Card(p, L("Lista"), info, 10)
	box:SetPoint("BOTTOM", p, "BOTTOM", 0, 6)
	p.pick = UI.Dropdown(box, 220, Lists, function() return p.key or "_new" end, function(v)
		p.key = (v ~= "_new") and v or nil
		p:Load()
	end)
	p.pick:SetPoint("TOPLEFT", 12, -32)
	p.name = UI.Edit(box, 200, 22, { max = 60 })
	p.name:SetPoint("LEFT", p.pick, "RIGHT", 10, 0)
	local nh = UI.Text(p.name, "GameFontDisableSmall", L("Nombre de la lista")); nh:SetPoint("LEFT", 8, 0)
	p.name.edit:HookScript("OnTextChanged", function(self) nh:SetShown(self:GetText() == "") end)
	p.active = UI.Check(box, L("Activa"), function() return p.act end, function(v) p.act = v end,
		L("La lista activa se muestra en las descripciones de los objetos y en el historial de botín."))
	p.active:SetPoint("LEFT", p.name, "RIGHT", 14, 0)
	p.import = UI.Button(box, L("Importar CSV de softres.it"), 190, 24, function()
		ImportCSV(function(text, n, meta)
			if #text > 3900 then H.Print(L("La planilla es muy larga: entran unas 150 reservas por lista. Dividila en dos listas.")) end
			p.text:SetText(text)
			p.meta = meta
			if H.Trim(p.name:GetText()) == "" then p.name:SetText(H.Date(H.Now(), L("softres %d/%m"))) end
			if not p.key then p.act = true end
			p:Save()
			H.Print(L("Se importaron %d reservas de softres.it."), n)
		end)
	end, L("Pegá la planilla exportada de softres.it. Reemplaza el texto de la lista elegida (o crea una nueva)."))
	p.import:SetPoint("TOPRIGHT", -12, -30)

	-- izquierda: el texto de la lista
	p.text = UI.Edit(box, 330, 200, { multi = true, max = 3900, onChange = function() if p.ShowList then p.relist() end end })
	p.text:SetPoint("TOPLEFT", 12, -64)
	p.text:SetPoint("BOTTOMLEFT", 12, 44)
	p.parsed = UI.Text(box, "GameFontDisableSmall")
	p.parsed:SetPoint("BOTTOMLEFT", 14, 18)

	-- derecha: las reservas con ícono y nombre
	p.listTitle = UI.Text(box, "GameFontNormalSmall"); p.listTitle:SetPoint("TOPLEFT", p.text, "TOPRIGHT", 12, 0)
	p.list = UI.List(box, 28, function(row)
		row.icon = row:CreateTexture(nil, "ARTWORK"); row.icon:SetSize(22, 22); row.icon:SetPoint("LEFT", 4, 0)
		row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
		row.name = UI.Text(row, "GameFontHighlightSmall"); row.name:SetPoint("LEFT", 32, 0); row.name:SetWidth(210); row.name:SetWordWrap(false)
		row.who = UI.Text(row, "GameFontHighlightSmall"); row.who:SetPoint("LEFT", 248, 0); row.who:SetPoint("RIGHT", -6, 0); row.who:SetWordWrap(false)
		row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
		row:SetScript("OnEnter", function(self)
			local g = self.item
			if not g then return end
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			if g.link then pcall(GameTooltip.SetHyperlink, GameTooltip, g.link)
			elseif g.id then pcall(GameTooltip.SetItemByID, GameTooltip, g.id)
			else GameTooltip:SetText(g.label) end
			GameTooltip:AddLine(" ")
			GameTooltip:AddLine(L("|cffff80ffReservado por:|r ") .. g.whoText, 1, 1, 1, true)
			-- especialización y nota de la planilla
			for _, n in ipairs(g.players) do
				local _, spec, note = H.SR.Info(p, n, g.id or g.n)
				if spec or note then
					GameTooltip:AddLine("|cffffffff" .. H.Short(n) .. "|r" .. (spec and (" |cffaaaaaa(" .. spec .. ")|r") or "") .. (note and (": |cffffd100" .. note .. "|r") or ""), 0.8, 0.8, 0.8, true)
				end
			end
			if H.CanEdit() then GameTooltip:AddLine(L("Clic derecho: quitar una reserva"), 0.5, 0.8, 1) end
			GameTooltip:Show()
		end)
		row:SetScript("OnLeave", function() GameTooltip:Hide() end)
		row:SetScript("OnClick", function(self, button)
			local g = self.item
			if not g then return end
			if button == "LeftButton" and IsModifiedClick("CHATLINK") and g.link then ChatEdit_InsertLink(g.link) return end
			if button ~= "RightButton" or not H.CanEdit() then return end
			local items = { { text = L("Quitar la reserva de..."), title = true } }
			for _, n in ipairs(g.players) do
				items[#items + 1] = { text = n, fn = function() p:Remove(n, g.key) end }
			end
			UI.ContextMenu(items)
		end)
	end, function(row, g)
		row.icon:SetTexture(g.icon)
		row.name:SetText(g.label)
		row.who:SetText(g.whoText)
	end)
	p.list:SetPoint("TOPLEFT", p.text, "TOPRIGHT", 8, -18)
	p.list:SetPoint("BOTTOMRIGHT", -12, 76)
	p.empty = UI.Text(box, "GameFontDisable", L("Sin reservas en esta lista."), "CENTER")
	p.empty:SetPoint("CENTER", p.list, "CENTER")

	-- agregar a mano
	p.addWho = UI.Edit(box, 150, 22, { max = 40 })
	p.addWho:SetPoint("BOTTOMLEFT", p.text, "BOTTOMRIGHT", 12, 0)
	local wh = UI.Text(p.addWho, "GameFontDisableSmall", L("Jugador")); wh:SetPoint("LEFT", 8, 0)
	p.addWho.edit:HookScript("OnTextChanged", function(self) wh:SetShown(self:GetText() == "") end)
	p.addItem = UI.Edit(box, 220, 22, { max = 200 })
	p.addItem:SetPoint("LEFT", p.addWho, "RIGHT", 6, 0)
	local ih = UI.Text(p.addItem, "GameFontDisableSmall", L("Objeto: número, nombre o Shift+clic")); ih:SetPoint("LEFT", 8, 0)
	p.addItem.edit:HookScript("OnTextChanged", function(self) ih:SetShown(self:GetText() == "") end)
	p.addBtn = UI.Button(box, L("Agregar reserva"), 130, 22, function()
		local who = FullName(p.addWho:GetText())
		local item = H.Trim(p.addItem:GetText())
		if not who or item == "" then H.Print(L("Escribí el jugador y el objeto.")) return end
		local id = item:match("item:(%d+)")
		item = id or item:match("%[(.-)%]") or item
		local text = p.text:GetText()
		p.text:SetText(text .. ((text ~= "" and not text:match("\n$")) and "\n" or "") .. who .. ": " .. item)
		p.addItem:SetText("")
		p:Save()
	end)
	p.addBtn:SetPoint("LEFT", p.addItem, "RIGHT", 6, 0)
	-- Shift+clic en un objeto con el campo «Objeto» activo: poner el enlace (según la versión
	-- del juego pasa por una función u otra)
	local function PutLink(link)
		if type(link) == "string" and p.addItem.edit:HasFocus() and link:find("|Hitem:") then p.addItem.edit:SetText(link) end
	end
	if hooksecurefunc then
		if ChatEdit_InsertLink then hooksecurefunc("ChatEdit_InsertLink", PutLink) end
		if ChatFrameUtil and ChatFrameUtil.InsertLink then hooksecurefunc(ChatFrameUtil, "InsertLink", PutLink) end
		if HandleModifiedItemClick then
			hooksecurefunc("HandleModifiedItemClick", function(link) if IsModifiedClick("CHATLINK") then PutLink(link) end end)
		end
	end

	p.save = UI.Button(box, L("Guardar"), 120, 26, function() p:Save() end)
	p.save:SetPoint("BOTTOMRIGHT", -12, 10)
	p.del = UI.Button(box, L("Borrar"), 100, 26, function()
		if not p.key then return end
		UI.Confirm(L("¿Borrar esta lista de reservas para todo el gremio?"), function()
			H.Sync:Delete("sr", p.key); p.key = nil; p:Load()
		end)
	end)
	p.del:SetPoint("RIGHT", p.save, "LEFT", -10, 0)

	function p:Save()
		if not H.CanEdit() then return end
		local key = self.key or H.NewID()
		if self.act then
			for _, l in ipairs(H.Live("sr")) do
				if l._key ~= key and l.active then
					local copy = H.CopyTable(l); copy._key = nil; copy.active = nil; copy.ts = H.Now()
					H.Sync:Publish("sr", l._key, copy)
				end
			end
		end
		local name = H.Trim(self.name:GetText())
		H.Sync:Publish("sr", key, { name = name ~= "" and name or H.Date(H.Now(), L("Reservas %d/%m")), text = self.text:GetText(), active = self.act or nil, meta = self.meta })
		self.key = key
		self:Load()
	end

	-- quita una reserva (la primera de ese jugador en ese objeto) y reescribe la lista
	function p:Remove(player, key)
		local lines, done = {}, false
		for _, e in ipairs(H.SR.Parse(self.text:GetText())) do
			if not done and e.p == player and ResKey(e) == key then done = true
			else lines[#lines + 1] = e.p .. ": " .. (e.id and tostring(e.id) or e.n or "") end
		end
		self.text:SetText(table.concat(lines, "\n"))
		self:Save()
	end

	function p:ShowList()
		local groups, order = {}, {}
		local entries = H.SR.Parse(self.text:GetText())
		for _, e in ipairs(entries) do
			local k = ResKey(e)
			local g = groups[k]
			if not g then
				local label, icon, link = ResInfo(e)
				g = { key = k, id = e.id, n = e.n, label = label, icon = icon, link = link, count = {}, players = {} }
				groups[k] = g; order[#order + 1] = g
			end
			if not g.count[e.p] then g.players[#g.players + 1] = e.p end
			g.count[e.p] = (g.count[e.p] or 0) + 1
		end
		for _, g in ipairs(order) do
			local parts = {}
			for _, n in ipairs(g.players) do
				local r = H.roster and H.roster[n]
				local c = g.count[n]
				local class, _, note = H.SR.Info(self, n, g.id or g.n)
				class = (r and r.class) or (class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class] and class)
				parts[#parts + 1] = (class and H.ColorName(n, class) or n) .. (c > 1 and (" |cffff80ff(" .. c .. ")|r") or "") .. (note and " |TInterface\\Buttons\\UI-GuildButton-PublicNote-Up:12|t" or "")
			end
			g.whoText = table.concat(parts, ", ")
			g.sort = (g.label or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|H.-|h", ""):gsub("|[hr]", ""):lower()
		end
		table.sort(order, function(a, b) return a.sort < b.sort end)
		self.list:SetItems(order)
		self.empty:SetShown(#order == 0)
		self.listTitle:SetText((L("Reservas: %d en %d objetos")):format(#entries, #order))
	end
	p.relist = H.Debounce(0.5, function() p:ShowList() end)
	H:On("GET_ITEM_INFO_RECEIVED", function() if p:IsVisible() then p.relist() end end)

	function p:Load()
		local l = self.key and H.G().sr[self.key]
		if l and l.del then l, self.key = nil, nil end
		self.name:SetText(l and l.name or "")
		self.text:SetText(l and l.text or "")
		self.act = l and l.active or false
		self.meta = l and l.meta or nil
		self.active:Refresh(); self.pick:Refresh()
		local n = l and #H.SR.Parse(l.text) or 0
		self.parsed:SetText(l and (L("%d reservas reconocidas")):format(n) or L("Lista nueva"))
		local can = H.CanEdit()
		self.save:SetShown(can); self.del:SetShown(can and l ~= nil)
		self.import:SetShown(can); self.addWho:SetShown(can); self.addItem:SetShown(can); self.addBtn:SetShown(can)
		self.text.edit:SetEnabled(can); self.name.edit:SetEnabled(can)
		self:ShowList()
	end
end

local TABS = {
	{ key = "hist", text = "Historial" },
	{ key = "players", text = "Por jugador" },
	{ key = "master", text = "Tiradas y reparto" },
	{ key = "res", text = "Reservas" },
	{ key = "council", text = "Consejo de botín" },
}

local function Build(f)
	local hdr = UI.Header(f, L("Botín"))
	hdr:SetPoint("TOPLEFT", 4, -4)
	local function Changed() UI.RefreshCurrent() end

	-- pestañas
	f.panes, f.tabs = {}, {}
	local x = 4
	for _, t in ipairs(TABS) do
		local w = 150
		local b = UI.Button(f, L(t.text), w, 24, function() f.tab = t.key; Changed() end)
		b:SetPoint("TOPLEFT", x, -32)
		x = x + w + 6
		b.key = t.key
		f.tabs[#f.tabs + 1] = b
		local pane = CreateFrame("Frame", nil, f)
		pane:SetPoint("TOPLEFT", 0, -64); pane:SetPoint("BOTTOMRIGHT", 0, 0)
		f.panes[t.key] = pane
	end

	-- filtros (los comparten Historial y Por jugador)
	local bar = CreateFrame("Frame", nil, f)
	bar:SetPoint("TOPLEFT", 0, -64); bar:SetPoint("RIGHT", f, "RIGHT", 0, 0); bar:SetHeight(28)
	f.bar = bar
	f.search = UI.Edit(bar, 190, 22, { onChange = function(t) state.search = t; Changed() end })
	f.search:SetPoint("TOPLEFT", 4, -2)
	local sh = UI.Text(f.search, "GameFontDisableSmall", L("Buscar jugador u objeto")); sh:SetPoint("LEFT", 8, 0)
	f.search.edit:HookScript("OnTextChanged", function(self) sh:SetShown(self:GetText() == "") end)
	f.dCore = UI.Dropdown(bar, 140, CoreItems, function() return state.core end, function(v) state.core = v; Changed() end)
	f.dCore:SetPoint("LEFT", f.search, "RIGHT", 8, 0)
	f.dQ = UI.Dropdown(bar, 140, QualityItems, function() return state.quality end, function(v) state.quality = v; Changed() end)
	f.dQ:SetPoint("LEFT", f.dCore, "RIGHT", 8, 0)
	f.dDays = UI.Dropdown(bar, 130, function() return DAY_ITEMS end, function() return state.days end, function(v) state.days = v; Changed() end)
	f.dDays:SetPoint("LEFT", f.dQ, "RIGHT", 8, 0)
	f.dScope = UI.Dropdown(bar, 170, ScopeItems, function() return state.scope end, function(v) state.scope = v; Changed() end)
	f.dScope:SetPoint("LEFT", f.dDays, "RIGHT", 8, 0)
	f.export = UI.Button(bar, L("Exportar CSV"), 110, 22, function()
		local lines = { L("fecha;jugador;clase;objeto;id;jefe;zona;asignacion;nota") }
		for _, r in ipairs(Filtered()) do
			lines[#lines + 1] = table.concat({ H.Date(r.at, "%Y-%m-%d %H:%M"), r.w or "", r.c or "",
				(r.item or ""):match("%[(.-)%]") or "", r.iid or "", r.boss or "", r.zone or "",
				r.a and ASSIGN_NAME[r.a] or "", ((r.note or ""):gsub(";", ",")) }, ";")
		end
		UI.ShowCopy(L("Exportar botín (CSV)"), table.concat(lines, "\n"))
	end, L("Exporta el historial filtrado."))
	f.export:SetPoint("TOPRIGHT", -4, -2)

	-- Historial
	local hp = f.panes.hist
	hp:SetPoint("TOPLEFT", 0, -98)
	local p1 = UI.Panel(hp)
	p1:SetAllPoints()
	f.count = UI.Text(p1, "GameFontNormal"); f.count:SetPoint("TOPLEFT", 8, -6)
	local hh = UI.Text(p1, "GameFontDisableSmall", L("Pasá el mouse por un objeto para ver el detalle · Shift+clic: enlazarlo · Clic (oficiales): clasificar o anotar"), "RIGHT")
	hh:SetPoint("TOPRIGHT", -10, -8)
	f.list = UI.List(p1, 22, function(row)
		row.date = UI.Text(row, "GameFontDisableSmall"); row.date:SetPoint("LEFT", 4, 0); row.date:SetWidth(72)
		row.icon = row:CreateTexture(nil, "ARTWORK"); row.icon:SetSize(18, 18); row.icon:SetPoint("LEFT", 78, 0)
		row.itemText = UI.Text(row, "GameFontHighlightSmall"); row.itemText:SetPoint("LEFT", 100, 0); row.itemText:SetWidth(270); row.itemText:SetWordWrap(false)
		row.who = UI.Text(row, "GameFontHighlightSmall"); row.who:SetPoint("LEFT", 378, 0); row.who:SetWidth(140); row.who:SetWordWrap(false)
		row.extra = UI.Text(row, "GameFontDisableSmall"); row.extra:SetPoint("LEFT", 526, 0); row.extra:SetPoint("RIGHT", -4, 0); row.extra:SetWordWrap(false)
		row:SetScript("OnEnter", function(self)
			if not self.item then return end
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			pcall(GameTooltip.SetHyperlink, GameTooltip, self.item.item)
			local r = self.item
			GameTooltip:AddLine(" ")
			GameTooltip:AddLine((L("Ganador: %s")):format(H.ColorName(r.w or "?", r.c)))
			if r.boss then GameTooltip:AddLine(L("Jefe: ") .. r.boss, 0.8, 0.8, 0.8) end
			if r.zone then GameTooltip:AddLine(L("Zona: ") .. r.zone, 0.8, 0.8, 0.8) end
			if r.st and Loot.STATE_NAME[r.st] then GameTooltip:AddLine((L("Tirada: %s %s")):format(Loot.STATE_NAME[r.st], r.roll or ""), 0.8, 0.8, 0.8) end
			if r.note and r.note ~= "" then GameTooltip:AddLine(L("Nota: ") .. r.note, 1, 0.82, 0, true) end
			if H.CanEdit() then GameTooltip:AddLine(L("Clic: editar asignación / nota"), 0.5, 0.8, 1) end
			GameTooltip:Show()
		end)
		row:SetScript("OnLeave", function() GameTooltip:Hide() end)
		row:SetScript("OnClick", function(self)
			if not self.item then return end
			if IsModifiedClick("CHATLINK") and self.item.item then ChatEdit_InsertLink(self.item.item) return end
			if H.CanEdit() then OpenEditor(self.item) end
		end)
	end, function(row, r)
		row.date:SetText(H.Date(r.at, "%d/%m %H:%M"))
		local icon = r.iid and ((C_Item.GetItemIconByID and C_Item.GetItemIconByID(r.iid)) or (C_Item.GetItemInfoInstant and select(5, C_Item.GetItemInfoInstant(r.iid))))
		row.icon:SetTexture(icon or "Interface\\Icons\\INV_Misc_QuestionMark")
		row.itemText:SetText(r.item or "?")
		row.who:SetText(H.ColorName(r.w or "?", r.c))
		local parts = {}
		if r.a and ASSIGN_NAME[r.a] then parts[#parts + 1] = "|cffffd100" .. ASSIGN_NAME[r.a] .. "|r" end
		if r.boss then parts[#parts + 1] = r.boss end
		local reservers = r.iid and H.SR.Reservers(r.iid)
		if reservers then parts[#parts + 1] = L("|cffff80ffRes: ") .. table.concat(reservers, ", ") .. "|r" end
		if r.note and r.note ~= "" then parts[#parts + 1] = r.note end
		row.extra:SetText(table.concat(parts, " · "))
	end)
	f.list:SetPoint("TOPLEFT", 4, -26); f.list:SetPoint("BOTTOMRIGHT", -4, 4)
	f.empty = UI.Text(p1, "GameFontDisable",
		L("Sin entregas registradas.\nSe anotan solas en las bandas (y en mazmorras si lo activás en Ajustes).\nLa calidad mínima también se configura en Ajustes."), "CENTER")
	f.empty:SetPoint("CENTER")

	-- Por jugador
	local pp = f.panes.players
	pp:SetPoint("TOPLEFT", 0, -98)
	local p2 = UI.Panel(pp)
	p2:SetAllPoints()
	local t2 = UI.Text(p2, "GameFontNormal", L("Objetos por jugador")); t2:SetPoint("TOPLEFT", 8, -6)
	local t2b = UI.Text(p2, "GameFontDisableSmall", L("Con los mismos filtros de arriba · Clic en un jugador: ver sus objetos en el historial"), "RIGHT")
	t2b:SetPoint("TOPRIGHT", -10, -8)
	f.perPlayer = UI.BarChart(p2, 20, function(item)
		state.search = H.Short(item.name)
		f.search:SetText(state.search)
		f.tab = "hist"
		Changed()
	end)
	f.perPlayer:SetPoint("TOPLEFT", 4, -28); f.perPlayer:SetPoint("BOTTOMRIGHT", -4, 4)

	-- Tiradas y reparto (para quien reparte)
	local mp = f.panes.master
	local mi = UI.InfoCard(mp, L("Ventana de tiradas"),
		L("Para el que reparte el botín. Cuenta sólo la primera tirada de cada jugador y marca las tardías, muestra quién reservó el objeto y quién ya ganó algo esta noche, y anuncia el ganador.\nSe abre sola cuando el líder, un asistente o el maestro despojador enlaza un objeto en la banda."))
	local ma = UI.CardButtons(UI.Card(mp, L("Acciones"), mi, 92), {
		{ L("Abrir ventana de tiradas"), function() H.Rolls.Show() end },
	})
	UI.CardHint(ma, L("Atajo: /gh dados"))
	local mo = UI.Card(mp, L("Opciones"), ma, 66)
	f.rollAuto = UI.Check(mo, L("Abrir sola cuando el líder enlaza un objeto"), function() return H.db.rollAuto ~= false end, function(v) H.db.rollAuto = v and true or false end)
	f.rollAuto:SetPoint("TOPLEFT", 10, -30)
	local mr = UI.InfoCard(mp, L("Cómo se anota el botín"),
		L("Cada objeto que se entrega en la banda queda en el Historial solo (en mazmorras también, si lo activás en Ajustes; ahí se elige además la calidad mínima).\nLos oficiales pueden clasificar cada entrega (principal, secundaria, alter, desencantado, banco) o anotarle algo con un clic en su fila."))
	mr:ClearAllPoints()
	mr:SetPoint("TOPLEFT", mo, "BOTTOMLEFT", 0, -10); mr:SetPoint("RIGHT", mp, "RIGHT", -10, 0)
	local ms = UI.CardButtons(UI.Card(mp, L("Ajustes"), mr, 70), {
		{ L("Ir a Ajustes de botín"), function() UI.ShowPage("settings") end },
	})
	f.masterSettings = ms

	-- Reservas
	BuildReserves(f.panes.res)

	-- Consejo de botín: opciones del sistema de consejo
	if H.CouncilUI then H.CouncilUI.BuildOptions(f.panes.council) end
end

local function Refresh(f)
	if H.lootTab then f.tab = H.lootTab; H.lootTab = nil end
	local tab = f.tab or "hist"
	for _, b in ipairs(f.tabs) do
		local on = b.key == tab
		b.text:SetTextColor(on and 1 or 0.7, on and 0.82 or 0.7, on and 0.3 or 0.7)
	end
	for key, pane in pairs(f.panes) do pane:SetShown(key == tab) end
	f.bar:SetShown(tab == "hist" or tab == "players")
	if tab == "res" then
		local p = f.panes.res
		if not p.loaded then
			p.loaded = true
			local active = H.SR.Active()
			p.key = active and active._key or nil
		end
		if not p.text.edit:HasFocus() then p:Load() end
		return
	end
	if tab == "master" then f.rollAuto:Refresh() return end
	if tab == "council" then if H.CouncilUI then H.CouncilUI.RefreshOptions(f.panes.council) end return end
	state.scope = H.RaidLog.ValidScope(state.scope, ScopeItems())
	f.dCore:Refresh(); f.dQ:Refresh(); f.dDays:Refresh(); f.dScope:Refresh()
	local list = Filtered()
	f.list:SetItems(list)
	f.empty:SetShown(#list == 0)
	f.count:SetText((L("%d entregas")):format(#list))
	local per = {}
	for _, r in ipairs(list) do
		local p = per[r.w]
		if not p then p = { name = r.w, c = r.c, n = 0, ms = 0 }; per[r.w] = p end
		p.n = p.n + 1
		if r.a == "ms" then p.ms = p.ms + 1 end
	end
	local data = {}
	for _, p in pairs(per) do
		local cr, cg, cb = H.ClassColor(p.c)
		data[#data + 1] = { name = p.name, label = H.Short(p.name), value = p.n, r = cr, g = cg, b = cb,
			text = p.ms > 0 and ("%d |cffffd100(%d MS)|r"):format(p.n, p.ms) or tostring(p.n) }
	end
	table.sort(data, function(a, b) if a.value ~= b.value then return a.value > b.value end return a.label < b.label end)
	f.perPlayer:SetData(data)
end

UI.RegisterPage("loot", "Botín", "Interface\\Icons\\INV_Misc_Bag_10_Blue", Build, Refresh, 55)
H.LT(ASSIGN); H.LT(ASSIGN_NAME); H.LT(DAY_ITEMS)
