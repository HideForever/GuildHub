-- GuildHub :: página del banco del gremio
local _, H = ...
local L = H.L
local UI = H.UI
local Bank = H.Bank

local state = { view = "ledger", type = false, search = "", tab = false, mode = "gold" }

local MODES = {
	{ value = "gold", text = "Oro neto aportado" },
	{ value = "itemsIn", text = "Objetos depositados" },
	{ value = "itemsOut", text = "Objetos retirados" },
	{ value = "repair", text = "Oro usado en reparaciones" },
}

local function TypeItems()
	local items = { { value = false, text = L("Todos los movimientos") } }
	for k, v in pairs(Bank.TYPE) do if k ~= "buyTab" then items[#items + 1] = { value = k, text = "|cff" .. v.color .. v.text .. "|r" } end end
	return items
end

local function TabItems()
	local items = { { value = false, text = L("Todas las pestañas") } }
	for _, t in ipairs(Bank.Tabs()) do items[#items + 1] = { value = t.tab, text = ("|T%s:14|t %s"):format(t.icon or "Interface\\Icons\\INV_Misc_QuestionMark", t.name or (L("Pestaña ") .. t.tab)) } end
	return items
end

local function Build(f)
	local hdr = UI.Header(f, L("Banco del gremio"))
	hdr:SetPoint("TOPLEFT", 4, -4)
	f.status = UI.Text(f, "GameFontHighlightSmall"); f.status:SetPoint("TOPLEFT", 4, -28); f.status:SetWidth(760)

	local p1 = UI.Panel(f)
	p1:SetPoint("TOPLEFT", 0, -48); p1:SetSize(400, 200)
	local t1 = UI.Text(p1, "GameFontNormal", L("Oro del banco (90 días)")); t1:SetPoint("TOPLEFT", 8, -6)
	f.gold = UI.LineChart(p1); f.gold:SetPoint("TOPLEFT", 4, -24); f.gold:SetPoint("BOTTOMRIGHT", -4, 4)

	local p2 = UI.Panel(f)
	p2:SetPoint("TOPLEFT", p1, "TOPRIGHT", 8, 0); p2:SetPoint("TOPRIGHT", 0, -48); p2:SetHeight(200)
	f.mode = UI.Dropdown(p2, 200, function() return MODES end, function() return state.mode end, function(v) state.mode = v; UI.RefreshCurrent() end)
	f.mode:SetPoint("TOPLEFT", 6, -4)
	f.members = UI.BarChart(p2, 18, function(item) state.search = H.Short(item.name):lower(); f.search:SetText(H.Short(item.name)); state.view = "ledger"; UI.RefreshCurrent() end)
	f.members:SetPoint("TOPLEFT", 4, -30); f.members:SetPoint("BOTTOMRIGHT", -4, 4)

	-- vista inferior
	f.bLedger = UI.Button(f, L("Movimientos"), 110, 22, function() state.view = "ledger"; UI.RefreshCurrent() end)
	f.bLedger:SetPoint("TOPLEFT", 0, -256)
	f.bContents = UI.Button(f, L("Contenido"), 110, 22, function() state.view = "contents"; UI.RefreshCurrent() end)
	f.bContents:SetPoint("LEFT", f.bLedger, "RIGHT", 6, 0)
	f.dType = UI.Dropdown(f, 170, TypeItems, function() return state.type end, function(v) state.type = v; UI.RefreshCurrent() end)
	f.dType:SetPoint("LEFT", f.bContents, "RIGHT", 12, 0)
	f.dTab = UI.Dropdown(f, 170, TabItems, function() return state.tab end, function(v) state.tab = v; UI.RefreshCurrent() end)
	f.dTab:SetPoint("LEFT", f.dType, "RIGHT", 6, 0)
	f.search = UI.Edit(f, 150, 22, { search = true, onChange = function(t) state.search = t:lower(); UI.RefreshCurrent() end })
	f.search:SetPoint("TOPRIGHT", -52, -256)
	local export = UI.Button(f, "CSV", 46, 22, function()
		local lines = { L("fecha;tipo;jugador;objeto;cantidad;oro_cobre;pestaña") }
		for _, e in ipairs(Bank.Ledger()) do
			lines[#lines + 1] = table.concat({ H.Date(e.t, "%Y-%m-%d %H:00"), e.ty or "", e.w or "",
				(e.it and e.it:match("%[(.-)%]")) or "", e.c or "", e.amt or "", e.tab or "" }, ";")
		end
		UI.ShowCopy(L("Exportar banco (CSV)"), table.concat(lines, "\n"))
	end)
	export:SetPoint("TOPRIGHT", 0, -256)

	local lp = UI.Panel(f)
	lp:SetPoint("TOPLEFT", 0, -284); lp:SetPoint("BOTTOMRIGHT")
	f.ledger = UI.List(lp, 20, function(row)
		row.date = UI.Text(row, "GameFontDisableSmall"); row.date:SetPoint("LEFT", 6, 0); row.date:SetWidth(80)
		row.ty = UI.Text(row, "GameFontHighlightSmall"); row.ty:SetPoint("LEFT", 90, 0); row.ty:SetWidth(110)
		row.who = UI.Text(row, "GameFontHighlightSmall"); row.who:SetPoint("LEFT", 204, 0); row.who:SetWidth(110); row.who:SetWordWrap(false)
		row.what = UI.Text(row, "GameFontHighlightSmall"); row.what:SetPoint("LEFT", 318, 0); row.what:SetPoint("RIGHT", -6, 0); row.what:SetWordWrap(false)
		row:SetScript("OnEnter", function(self)
			if self.item and self.item.it then
				GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); pcall(GameTooltip.SetHyperlink, GameTooltip, self.item.it); GameTooltip:Show()
			end
		end)
		row:SetScript("OnLeave", function() GameTooltip:Hide() end)
	end, function(row, e)
		row.date:SetText(H.Date(e.t, "%d/%m %H:00"))
		local ty = Bank.TYPE[e.ty]
		row.ty:SetText(ty and ("|cff" .. ty.color .. ty.text .. "|r") or (e.ty or "?"))
		local r = e.w and H.roster[e.w]
		row.who:SetText(e.w and H.ColorName(e.w, r and r.class) or "|cff888888—|r")
		if e.k == "m" then
			row.what:SetText(Bank.Money(e.amt))
		else
			local tabName = ""
			if e.ty == "move" and e.t1 and e.t2 then tabName = (L(" |cff888888(pestaña %d » %d)|r")):format(e.t1, e.t2)
			elseif e.tab then tabName = (L(" |cff888888(pestaña %d)|r")):format(e.tab) end
			row.what:SetText(("%s x%d%s"):format(e.it or "?", e.c or 1, tabName))
		end
	end)
	f.ledger:SetPoint("TOPLEFT", 4, -4); f.ledger:SetPoint("BOTTOMRIGHT", -4, 4)

	f.contents = UI.List(lp, 22, function(row)
		row.icon = row:CreateTexture(nil, "ARTWORK"); row.icon:SetSize(18, 18); row.icon:SetPoint("LEFT", 6, 0)
		row.name = UI.Text(row, "GameFontHighlightSmall"); row.name:SetPoint("LEFT", 30, 0); row.name:SetWidth(320); row.name:SetWordWrap(false)
		row.count = UI.Text(row, "GameFontHighlight"); row.count:SetPoint("LEFT", 360, 0); row.count:SetWidth(70)
		row.tabs = UI.Text(row, "GameFontDisableSmall"); row.tabs:SetPoint("LEFT", 434, 0); row.tabs:SetPoint("RIGHT", -6, 0); row.tabs:SetWordWrap(false)
		row:SetScript("OnEnter", function(self)
			if self.item then GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); pcall(GameTooltip.SetItemByID, GameTooltip, self.item.id); GameTooltip:Show() end
		end)
		row:SetScript("OnLeave", function() GameTooltip:Hide() end)
	end, function(row, it)
		row.icon:SetTexture(H.Char.ItemIcon(it.id))
		row.name:SetText(it.name or (L("|cff888888objeto ") .. it.id .. "|r"))
		row.count:SetText("x" .. it.count)
		row.tabs:SetText(table.concat(it.tabs, ", "))
	end)
	f.contents:SetPoint("TOPLEFT", 4, -4); f.contents:SetPoint("BOTTOMRIGHT", -4, 4)
	f.empty = UI.Text(lp, "GameFontDisable", L("Sin datos del banco todavía.\nSe registran cada vez que alguien con GuildHub abre el banco del gremio."), "CENTER")
	f.empty:SetPoint("CENTER")
end

local function Refresh(f)
	f.mode:Refresh(); f.dType:Refresh(); f.dTab:Refresh()
	local s = state.search
	-- estado
	local pts = Bank.GoldHistory(90)
	local lastG = pts[#pts]
	local tabs = Bank.Tabs()
	local lastSeen = 0
	for _, t in ipairs(tabs) do if (t.t or 0) > lastSeen then lastSeen = t.t end end
	f.status:SetText(lastG and (L("Oro actual: %s   ·   Última lectura: %s   ·   %d pestañas visibles")):format(Bank.Money(lastG.v), H.Ago(math.max(lastSeen, lastG.t or 0)), #tabs)
		or L("|cffff8040Abrí el banco del gremio una vez con GuildHub para empezar a registrar.|r"))
	-- oro en el tiempo
	local xl, pt = {}, {}
	for i, p in ipairs(pts) do xl[i] = H.Date(p.t, "%d/%m"); pt[i] = p.v / 10000 end
	f.gold:SetSeries(#pts > 0 and { { name = L("Oro"), r = 1, g = 0.82, b = 0.1, points = pt } } or {}, xl, function(v) return H.Abbrev(v) .. "o" end)

	-- por miembro
	local ledger = Bank.Ledger()
	local per = {}
	for _, e in ipairs(ledger) do
		if e.w then
			local p = per[e.w] or { gold = 0, itemsIn = 0, itemsOut = 0, repair = 0 }
			per[e.w] = p
			if e.k == "m" then
				if e.ty == "deposit" or e.ty == "depositSummary" then p.gold = p.gold + (e.amt or 0)
				elseif e.ty == "withdraw" then p.gold = p.gold - (e.amt or 0)
				elseif e.ty == "repair" then p.repair = p.repair + (e.amt or 0) end
			elseif e.ty == "deposit" then p.itemsIn = p.itemsIn + (e.c or 1)
			elseif e.ty == "withdraw" then p.itemsOut = p.itemsOut + (e.c or 1) end
		end
	end
	local data = {}
	for name, p in pairs(per) do
		local v = p[state.mode]
		if v ~= 0 then
			local r = H.roster[name]
			local cr, cg, cb = H.ClassColor(r and r.class)
			local money = state.mode == "gold" or state.mode == "repair"
			data[#data + 1] = { name = name, label = H.Short(name), value = math.abs(v), r = v < 0 and 1 or cr, g = v < 0 and 0.3 or cg, b = v < 0 and 0.3 or cb,
				text = money and ((v < 0 and "|cffff6060-|r" or "") .. Bank.Money(math.abs(v))) or tostring(v) }
		end
	end
	table.sort(data, function(a, b) return a.value > b.value end)
	f.members:SetData(data)

	-- lista inferior
	local ledgerView = state.view == "ledger"
	f.ledger:SetShown(ledgerView); f.contents:SetShown(not ledgerView)
	f.dType:SetShown(ledgerView)
	f.bLedger:SetBackdropColor(ledgerView and 0.3 or 0.14, ledgerView and 0.24 or 0.15, ledgerView and 0.08 or 0.18, 1)
	f.bContents:SetBackdropColor(not ledgerView and 0.3 or 0.14, not ledgerView and 0.24 or 0.15, not ledgerView and 0.08 or 0.18, 1)
	if ledgerView then
		local list = {}
		for _, e in ipairs(ledger) do
			if (not state.type or e.ty == state.type) and (not state.tab or e.tab == state.tab)
				and (s == "" or (e.w or ""):lower():find(s, 1, true) or (e.it or ""):lower():find(s, 1, true)) then
				list[#list + 1] = e
			end
		end
		f.ledger:SetItems(list)
		f.empty:SetShown(#list == 0)
	else
		local agg, order = {}, {}
		for _, t in ipairs(tabs) do
			if not state.tab or t.tab == state.tab then
				for id, c in (t.items or ""):gmatch("(%d+):(%d+)") do
					id, c = tonumber(id), tonumber(c)
					local a = agg[id]
					if not a then a = { id = id, count = 0, tabs = {} }; agg[id] = a; order[#order + 1] = a end
					a.count = a.count + c
					a.tabs[#a.tabs + 1] = t.name or (L("Pestaña ") .. t.tab)
				end
			end
		end
		local list = {}
		for _, a in ipairs(order) do
			a.name = H.Char.ItemName(a.id)
			if s == "" or (a.name and a.name:lower():find(s, 1, true)) then list[#list + 1] = a end
		end
		table.sort(list, function(a, b) return (a.name or "~") < (b.name or "~") end)
		f.contents:SetItems(list)
		f.empty:SetShown(#list == 0)
	end
end

UI.RegisterPage("bank", "Banco", "Interface\\Icons\\INV_Misc_Coin_02", Build, Refresh, 57)
H.LT(MODES)
