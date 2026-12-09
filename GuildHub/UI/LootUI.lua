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
	return H.RaidLog.ScopeItems(recs)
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

-- Reservas de botín (listas "jugador: objeto"; una lista activa a la vez)
local srWin
local function OpenReserves()
	if not srWin then
		srWin = UI.Window("GuildHubReserves", L("Reservas de botín"), 560, 470)
		srWin:SetFrameStrata("DIALOG")
		local function Lists()
			local items = { { value = "_new", text = L("+ Nueva lista") } }
			for _, l in ipairs(H.Live("sr")) do
				items[#items + 1] = { value = l._key, text = (l.active and "|TInterface\\FriendsFrame\\StatusIcon-Online:12|t " or "") .. (l.name or l._key) }
			end
			return items
		end
		srWin.pick = UI.Dropdown(srWin, 220, Lists, function() return srWin.key or "_new" end, function(v)
			srWin.key = (v ~= "_new") and v or nil
			srWin:Load()
		end)
		srWin.pick:SetPoint("TOPLEFT", 10, -34)
		srWin.name = UI.Edit(srWin, 200, 22, { max = 60 })
		srWin.name:SetPoint("LEFT", srWin.pick, "RIGHT", 8, 0)
		srWin.active = UI.Check(srWin, L("Activa"), function() return srWin.act end, function(v) srWin.act = v end,
			L("La lista activa se muestra en las descripciones de los objetos y en el historial de botín."))
		srWin.active:SetPoint("LEFT", srWin.name, "RIGHT", 10, 0)
		local help = UI.Text(srWin, "GameFontDisableSmall",
			L("Una reserva por línea: |cffffffffJugador: objeto|r (nombre, número de objeto o enlace). Varias separadas por comas. También sirve pegar una planilla \"Jugador,Objeto\"."))
		help:SetPoint("TOPLEFT", 10, -62); help:SetWidth(540)
		srWin.text = UI.Edit(srWin, 540, 300, { multi = true, max = 3900 })
		srWin.text:SetPoint("TOPLEFT", 10, -90)
		srWin.parsed = UI.Text(srWin, "GameFontDisableSmall")
		srWin.parsed:SetPoint("BOTTOMLEFT", 12, 16)
		srWin.save = UI.Button(srWin, L("Guardar"), 90, 22, function()
			local key = srWin.key or H.NewID()
			if srWin.act then
				for _, l in ipairs(H.Live("sr")) do
					if l._key ~= key and l.active then
						local copy = H.CopyTable(l); copy._key = nil; copy.active = nil; copy.ts = H.Now()
						H.Sync:Publish("sr", l._key, copy)
					end
				end
			end
			local name = H.Trim(srWin.name:GetText())
			H.Sync:Publish("sr", key, { name = name ~= "" and name or H.Date(H.Now(), L("Reservas %d/%m")), text = srWin.text:GetText(), active = srWin.act or nil })
			srWin.key = key
			srWin:Load()
		end)
		srWin.save:SetPoint("BOTTOMRIGHT", -10, 10)
		srWin.del = UI.Button(srWin, L("Borrar"), 80, 22, function()
			if not srWin.key then return end
			UI.Confirm(L("¿Borrar esta lista de reservas para todo el gremio?"), function()
				H.Sync:Delete("sr", srWin.key); srWin.key = nil; srWin:Load()
			end)
		end)
		srWin.del:SetPoint("RIGHT", srWin.save, "LEFT", -8, 0)
		function srWin:Load()
			local l = self.key and H.G().sr[self.key]
			if l and l.del then l, self.key = nil, nil end
			self.name:SetText(l and l.name or "")
			self.text:SetText(l and l.text or "")
			self.act = l and l.active or false
			self.active:Refresh(); self.pick:Refresh()
			local n = l and #H.SR.Parse(l.text) or 0
			self.parsed:SetText(l and (L("%d reservas reconocidas")):format(n) or L("Lista nueva"))
			local can = H.CanEdit()
			self.save:SetShown(can); self.del:SetShown(can and l ~= nil)
			self.text.edit:SetEnabled(can); self.name.edit:SetEnabled(can)
		end
	end
	local active = H.SR.Active()
	srWin.key = active and active._key or srWin.key
	srWin:Show()
	srWin:Load()
end

local function Build(f)	local hdr = UI.Header(f, L("Historial de botín"))
	hdr:SetPoint("TOPLEFT", 4, -4)

	local function Changed() UI.RefreshCurrent() end
	f.search = UI.Edit(f, 170, 22, { onChange = function(t) state.search = t; Changed() end })
	f.search:SetPoint("TOPLEFT", 4, -30)
	local sh = UI.Text(f.search, "GameFontDisableSmall", L("Buscar jugador u objeto")); sh:SetPoint("LEFT", 8, 0)
	f.search.edit:HookScript("OnTextChanged", function(self) sh:SetShown(self:GetText() == "") end)
	f.dCore = UI.Dropdown(f, 130, CoreItems, function() return state.core end, function(v) state.core = v; Changed() end)
	f.dCore:SetPoint("LEFT", f.search, "RIGHT", 6, 0)
	f.dQ = UI.Dropdown(f, 130, QualityItems, function() return state.quality end, function(v) state.quality = v; Changed() end)
	f.dQ:SetPoint("LEFT", f.dCore, "RIGHT", 6, 0)
	f.dDays = UI.Dropdown(f, 120, function() return DAY_ITEMS end, function() return state.days end, function(v) state.days = v; Changed() end)
	f.dDays:SetPoint("LEFT", f.dQ, "RIGHT", 6, 0)
	f.dScope = UI.Dropdown(f, 170, ScopeItems, function() return state.scope end, function(v) state.scope = v; Changed() end)
	f.dScope:SetPoint("LEFT", f.dDays, "RIGHT", 6, 0)
	local export = UI.Button(f, "CSV", 46, 22, function()
		local lines = { L("fecha;jugador;clase;objeto;id;jefe;zona;asignacion;nota") }
		for _, r in ipairs(Filtered()) do
			lines[#lines + 1] = table.concat({ H.Date(r.at, "%Y-%m-%d %H:%M"), r.w or "", r.c or "",
				(r.item or ""):match("%[(.-)%]") or "", r.iid or "", r.boss or "", r.zone or "",
				r.a and ASSIGN_NAME[r.a] or "", ((r.note or ""):gsub(";", ",")) }, ";")
		end
		UI.ShowCopy(L("Exportar botín (CSV)"), table.concat(lines, "\n"))
	end, L("Exporta el historial filtrado."))
	export:SetPoint("TOPRIGHT", -4, -30)
	local res = UI.Button(f, L("Reservas"), 80, 22, function() OpenReserves() end, L("Listas de reservas de botín: quién reservó cada objeto."))
	res:SetPoint("RIGHT", export, "LEFT", -6, 0)

	-- lista
	local p1 = UI.Panel(f)
	p1:SetPoint("TOPLEFT", 0, -60); p1:SetPoint("BOTTOMRIGHT", -290, 0)
	f.count = UI.Text(p1, "GameFontNormal"); f.count:SetPoint("TOPLEFT", 8, -6)
	f.list = UI.List(p1, 22, function(row)
		row.date = UI.Text(row, "GameFontDisableSmall"); row.date:SetPoint("LEFT", 4, 0); row.date:SetWidth(66)
		row.icon = row:CreateTexture(nil, "ARTWORK"); row.icon:SetSize(18, 18); row.icon:SetPoint("LEFT", 72, 0)
		row.itemText = UI.Text(row, "GameFontHighlightSmall"); row.itemText:SetPoint("LEFT", 94, 0); row.itemText:SetWidth(190); row.itemText:SetWordWrap(false)
		row.who = UI.Text(row, "GameFontHighlightSmall"); row.who:SetPoint("LEFT", 288, 0); row.who:SetWidth(90); row.who:SetWordWrap(false)
		row.extra = UI.Text(row, "GameFontDisableSmall"); row.extra:SetPoint("LEFT", 380, 0); row.extra:SetPoint("RIGHT", -4, 0); row.extra:SetWordWrap(false)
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

	-- objetos por jugador
	local p2 = UI.Panel(f)
	p2:SetPoint("TOPLEFT", p1, "TOPRIGHT", 8, 0); p2:SetPoint("BOTTOMRIGHT", 0, 0)
	local t2 = UI.Text(p2, "GameFontNormal", L("Objetos por jugador")); t2:SetPoint("TOPLEFT", 8, -6)
	f.perPlayer = UI.BarChart(p2, 18, function(item)
		state.search = H.Short(item.name)
		f.search:SetText(state.search)
		Changed()
	end)
	f.perPlayer:SetPoint("TOPLEFT", 4, -26); f.perPlayer:SetPoint("BOTTOMRIGHT", -4, 4)
end

local function Refresh(f)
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
