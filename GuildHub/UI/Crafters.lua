-- GuildHub :: Artesanos (cobertura de profesiones y buscador de recetas del gremio)
local _, H = ...
local L = H.L
local UI, D = H.UI, H.Data
local Char = H.Char

local state = { prof = false, search = "", online = false, sort = "name" }

local function ProfItems()
	local out = { { value = false, text = L("Todas las profesiones") } }
	for _, p in ipairs(D.PROFESSIONS) do
		if Char.CRAFT_PROFS[p.id] then out[#out + 1] = { value = p.id, text = ("|T%s:14|t %s"):format(p.icon, p.name) } end
	end
	return out
end

local SORTS = {
	{ value = "name", text = "Ordenar: nombre" },
	{ value = "online", text = "Ordenar: conectados primero" },
	{ value = "many", text = "Ordenar: más fabricantes" },
	{ value = "few", text = "Ordenar: menos fabricantes" },
	{ value = "prof", text = "Ordenar: profesión" },
	{ value = "profit", text = "Ordenar: ganancia" },
}
H.LT(SORTS)

local pending = {}   -- [id] = nombre pedido al juego por esta página, esperando respuesta

local function OnlineCount(list)
	local n = 0
	for _, name in ipairs(list) do if H.roster[name] and H.roster[name].online then n = n + 1 end end
	return n
end

-- Menú con los miembros que tienen una profesión pero no compartieron sus recetas.
local function MissingMenu()
	local byProf = {}
	for name, pr in pairs(H.G().profiles) do
		if H.roster[name] and type(pr) == "table" and not pr.del then
			for _, id in ipairs(Char.MissingRecipes(name)) do
				byProf[id] = byProf[id] or {}
				table.insert(byProf[id], name)
			end
		end
	end
	local items = { { text = L("Falta que compartan sus recetas"), title = true } }
	for _, p in ipairs(D.PROFESSIONS) do
		local list = byProf[p.id]
		if list then
			table.sort(list)
			local sub = {}
			for _, name in ipairs(list) do
				local r = H.roster[name]
				local label = (r and r.online) and (H.ColorName(name, r.class) .. " |TInterface\\FriendsFrame\\StatusIcon-Online:12|t") or ("|cff888888" .. H.Short(name) .. "|r")
				sub[#sub + 1] = { text = label, fn = function() H.OpenWhisper(name) end }
			end
			items[#items + 1] = { text = ("|T%s:14|t %s (%d)"):format(p.icon, p.name, #list), sub = sub }
		end
	end
	if #items == 1 then items[#items + 1] = { text = L("Nadie: ya compartieron todos."), disabled = true } end
	UI.ContextMenu(items)
end

-- Materiales de la receta en el cuadro de información, con precio de subasta y lo que se tiene.
local function MatsTooltip(id)
	local mats = Char.Mats(id)
	GameTooltip:AddLine(" ")
	if not mats then
		GameTooltip:AddLine(L("Materiales: todavía nadie los compartió (se guardan al abrir la ventana de la profesión)."), 0.6, 0.6, 0.6, true)
		return
	end
	GameTooltip:AddLine(L("Materiales:"), 1, 0.82, 0)
	local total, partial = 0, false
	for _, m in ipairs(mats) do
		local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
		local name = getInfo(m.id)
		local p = H.AH.Price(m.id)
		name = H.Plain(name) or (p and p.n) or ("#" .. m.id)
		local have = H.ItemCount(m.id, true)
		local col = have >= m.n and "|cff40ff40" or "|cffaaaaaa"
		GameTooltip:AddDoubleLine(("|T%s:14|t %s x%d  %s(%d)|r"):format(Char.ItemIcon(m.id), name, m.n, col, have),
			p and H.AH.Money(p.p * m.n) or L("|cff888888sin precio|r"), 1, 1, 1, 1, 1, 1)
		if p then total = total + p.p * m.n else partial = true end
	end
	if total > 0 then
		GameTooltip:AddDoubleLine(partial and L("Costo (incompleto):") or L("Costo estimado:"), H.AH.Money(total), 1, 0.82, 0, 1, 1, 1)
	end
	local profit, sell = H.AH.Profit(id)
	if profit then
		GameTooltip:AddDoubleLine(L("Se vende a:"), H.AH.Money(sell), 1, 0.82, 0, 1, 1, 1)
		GameTooltip:AddDoubleLine(L("Ganancia (menos 5% de la subasta):"), H.AH.SignedMoney(profit), 1, 0.82, 0, 1, 1, 1)
	end
end

local function RecipeMenu(it)
	local has = Char.Mats(it.id) ~= nil
	UI.ContextMenu({
		{ text = it.name or "?", title = true },
		{ text = L("Materiales a la lista de compras x1"), disabled = not has, fn = function() H.Shop.AddRecipe(it.id, 1) end },
		{ text = L("Materiales a la lista de compras x5"), disabled = not has, fn = function() H.Shop.AddRecipe(it.id, 5) end },
		{ text = L("Materiales a la lista de compras x10"), disabled = not has, fn = function() H.Shop.AddRecipe(it.id, 10) end },
		{ text = L("Hacer un pedido de esto"), fn = function() H.Orders.Show(it.id) end },
		{ text = L("Historial de precio"), disabled = it.id <= 0, fn = function() H.AH.ShowHistory(it.id, it.name) end },
		{ text = L("Abrir la lista de compras"), fn = function() H.Shop.Show(true) end },
	})
end

local function Build(f)
	local hdr = UI.Header(f, L("Artesanos del gremio"))
	hdr:SetPoint("TOPLEFT", 4, -4)
	local hint = UI.Text(f, "GameFontDisableSmall",
		L("Tus recetas se comparten solas al abrir la ventana de cada profesión, y las nuevas que aprendas se suman sin abrirla. Pasá el mouse sobre cualquier objeto del juego para ver quién del gremio lo fabrica."))
	hint:SetPoint("TOPLEFT", 4, -26); hint:SetWidth(760)

	-- cobertura
	local p1 = UI.Panel(f)
	p1:SetPoint("TOPLEFT", 0, -50); p1:SetPoint("BOTTOMLEFT", 0, 0); p1:SetWidth(330)
	local t1 = UI.Text(p1, "GameFontNormal", L("Miembros por profesión")); t1:SetPoint("TOPLEFT", 8, -6)
	local t1b = UI.Text(p1, "GameFontDisableSmall", L("barra: total · texto: al máximo / con recetas")); t1b:SetPoint("TOPLEFT", 8, -22)
	f.cover = UI.BarChart(p1, 24, function(item)
		state.prof = (state.prof == item.key) and false or item.key
		UI.RefreshCurrent()
	end)
	f.cover:SetPoint("TOPLEFT", 4, -40); f.cover:SetPoint("BOTTOMRIGHT", -4, 4)

	-- buscador
	local p2 = UI.Panel(f)
	p2:SetPoint("TOPLEFT", p1, "TOPRIGHT", 8, 0); p2:SetPoint("BOTTOMRIGHT")
	f.search = UI.Edit(p2, 170, 22, { search = true, onChange = function(t) state.search = t:lower(); UI.RefreshCurrent() end })
	f.search:SetPoint("TOPLEFT", 8, -8)
	local sl = UI.Text(f.search, "GameFontDisableSmall", L("Buscar objeto o fabricante")); sl:SetPoint("LEFT", 8, 0)
	f.search.edit:HookScript("OnTextChanged", function(self) sl:SetShown(self:GetText() == "") end)
	f.profD = UI.Dropdown(p2, 140, ProfItems, function() return state.prof end, function(v) state.prof = v; UI.RefreshCurrent() end)
	f.onlineC = UI.Check(p2, L("Sólo conectados"), function() return state.online end, function(v) state.online = v; UI.RefreshCurrent() end,
		L("Muestra sólo recetas que alguien conectado puede fabricar ahora."))
	f.sortD = UI.Dropdown(p2, 150, function() return SORTS end, function() return state.sort end, function(v) state.sort = v; UI.RefreshCurrent() end)
	-- de derecha a izquierda, para que nada se salga del recuadro: el buscador ocupa lo que sobra
	f.sortD:SetPoint("TOPRIGHT", p2, "TOPRIGHT", -10, -8)
	f.onlineC:SetPoint("RIGHT", f.sortD, "LEFT", -(math.ceil(f.onlineC.label:GetStringWidth()) + 18), 0)
	f.profD:SetPoint("RIGHT", f.onlineC, "LEFT", -12, 0)
	f.search:SetPoint("RIGHT", f.profD, "LEFT", -8, 0)
	f.missBtn = UI.Button(p1, L("¿Quién falta?"), 96, 22)
	f.missBtn:SetPoint("TOPRIGHT", -6, -6)
	f.missBtn:SetScript("OnClick", MissingMenu)
	UI.Tooltip(f.missBtn, L("¿Quién falta?"), L("Miembros con una profesión que todavía no compartieron sus recetas. Clic en un nombre para escribirle."))
	f.count = UI.Text(p2, "GameFontDisableSmall", nil, "RIGHT"); f.count:SetPoint("BOTTOMRIGHT", -10, 11)
	f.list = UI.List(p2, 22, function(row)
		row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
		row.icon = row:CreateTexture(nil, "ARTWORK"); row.icon:SetSize(18, 18); row.icon:SetPoint("LEFT", 4, 0)
		row.name = UI.Text(row, "GameFontHighlightSmall"); row.name:SetPoint("LEFT", 26, 0); row.name:SetWidth(200); row.name:SetWordWrap(false)
		row.who = UI.Text(row, "GameFontHighlightSmall"); row.who:SetPoint("LEFT", 230, 0); row.who:SetPoint("RIGHT", -100, 0); row.who:SetWordWrap(false)
		row.cost = UI.Text(row, "GameFontHighlightSmall", nil, "RIGHT"); row.cost:SetPoint("RIGHT", -6, 0); row.cost:SetWidth(92)
		row:SetScript("OnEnter", function(self)
			local it = self.item
			if not it then return end
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			if it.id > 0 then pcall(GameTooltip.SetItemByID, GameTooltip, it.id) else pcall(GameTooltip.SetSpellByID, GameTooltip, -it.id) end
			MatsTooltip(it.id)
			GameTooltip:AddLine(" ")
			for _, n in ipairs(it.crafters) do
				local r = H.roster[n]
				GameTooltip:AddLine((r and r.online) and H.ColorName(n, r.class) .. L(" |cff40ff40(conectado)|r") or ("|cff888888" .. H.Short(n) .. "|r"))
			end
			GameTooltip:AddLine(L("Clic: susurrar al primer fabricante conectado · Clic derecho: materiales a la lista de compras"), 0.5, 0.8, 1, true)
			GameTooltip:Show()
		end)
		row:SetScript("OnLeave", function() GameTooltip:Hide() end)
		row:SetScript("OnClick", function(self, button)
			local it = self.item
			if not it then return end
			if button == "RightButton" then RecipeMenu(it) return end
			local target = it.crafters[1]
			for _, n in ipairs(it.crafters) do if H.roster[n] and H.roster[n].online then target = n break end end
			H.OpenWhisper(target)
		end)
	end, function(row, it)
		-- fila visible: pedir el nombre si falta (llega y la lista se actualiza sola)
		if not it.name then
			it.name = Char.ItemName(it.id)
			if not it.name then pending[it.id] = true end
		end
		-- fabricantes ordenados (conectados primero) recién al mostrar la fila
		if not it.sorted then it.sorted = true; it.crafters = Char.Crafters(it.id) or it.crafters end
		row.icon:SetTexture(Char.ItemIcon(it.id))
		row.name:SetText(it.name or (L("|cff888888cargando (") .. math.abs(it.id) .. ")|r"))
		local names = {}
		for i = 1, math.min(5, #it.crafters) do
			local n = it.crafters[i]
			local r = H.roster[n]
			names[i] = (r and r.online) and H.ColorName(n, r.class) or ("|cff888888" .. H.Short(n) .. "|r")
		end
		row.who:SetText(table.concat(names, ", ") .. (#it.crafters > 5 and (" +" .. (#it.crafters - 5)) or ""))
		local profit, _, _, pp = H.AH.Profit(it.id)
		local cost, partial = H.Shop.RecipeCost(it.id)
		if profit then
			row.cost:SetText(((pp and "|cff888888~|r") or "") .. H.AH.SignedMoney(profit))
		else
			row.cost:SetText(cost and cost > 0 and ((partial and "|cff888888~|r" or "") .. H.AH.Money(cost)) or "")
		end
	end)
	f.list:SetPoint("TOPLEFT", 4, -36); f.list:SetPoint("BOTTOMRIGHT", -4, 32)
	f.shopBtn = UI.Button(p2, L("Lista de compras"), 130, 22, function() H.Shop.Show() end,
		L("Materiales que querés comprar, con lo que te falta y el costo estimado según los precios de subasta del gremio."))
	f.shopBtn:SetPoint("BOTTOMLEFT", 8, 6)
	f.ordBtn = UI.Button(p2, L("Pedidos"), 130, 22, function() H.Orders.Show() end,
		L("Tablón de pedidos: pedí algo a los artesanos o tomá un pedido que puedas fabricar. También con /gh pedidos."))
	f.ordBtn:SetPoint("LEFT", f.shopBtn, "RIGHT", 8, 0)
	f.empty = UI.Text(p2, "GameFontDisable", L("Todavía nadie compartió recetas.\nCada miembro con el addon tiene que abrir sus ventanas de profesión."), "CENTER")
	f.empty:SetPoint("CENTER")
	f.pick = UI.Text(p2, "GameFontDisable", L("Buscá una receta o un artesano, o elegí una profesión, para ver la lista."), "CENTER")
	f.pick:SetPoint("CENTER"); f.pick:SetWidth(360)
end

local function Refresh(f)
	local idx = Char.Index()
	-- cobertura de profesiones (perfiles) y recetas compartidas
	local withRecipes = {}
	for name, it in pairs(H.G().recipes) do
		if type(it) == "table" and not it.del and type(it.p) == "table" then
			for prof in pairs(it.p) do prof = tonumber(prof); withRecipes[prof] = (withRecipes[prof] or 0) + 1 end
		end
	end
	local data = {}
	for _, p in ipairs(D.PROFESSIONS) do
		local total, maxed = 0, 0
		for name, pr in pairs(H.G().profiles) do
			if H.roster[name] and type(pr) == "table" then
				for _, x in ipairs(pr.profs or {}) do
					if x.id == p.id then total = total + 1; if (x.rank or 0) >= 300 then maxed = maxed + 1 end end
				end
			end
		end
		local missing = total == 0 and L(" |cffff4040¡nadie!|r") or ""
		data[#data + 1] = { key = p.id, label = ("|T%s:16|t %s"):format(p.icon, p.name), value = total, r = 0.83, g = 0.63, b = 0.09,
			text = ("%d · %d/%d%s"):format(total, maxed, withRecipes[p.id] or 0, missing), selected = state.prof == p.id }
	end
	f.cover:SetData(data)

	-- recetas
	local items, s = {}, state.search
	-- la lista se arma recién al buscar o elegir una profesión (con miles de recetas, abrir
	-- la pestaña con todas trababa el juego)
	local show = s ~= "" or state.prof ~= nil
	for id, crafters in pairs(show and idx.byItem or {}) do
		if not state.prof or crafters.prof == state.prof then
			-- sólo nombres que el juego ya tiene: pedirlos todos al servidor trababa la ventana
			-- (al buscar sí se piden, una sola vez cada uno)
			local name = Char.ItemName(id, true)
			if not name and s ~= "" then name = Char.ItemName(id); if not name then pending[id] = true end end
			local ok = s == "" or (name and name:lower():find(s, 1, true))
			if not ok then
				for _, n in ipairs(crafters) do
					if n:lower():find(s, 1, true) then ok = true break end
				end
			end
			if ok then
				local list = crafters   -- sin copiar ni ordenar: eso se hace al mostrar la fila
				local on = OnlineCount(list)
				if not state.online or on > 0 then
					items[#items + 1] = { id = id, name = name, crafters = list, on = on, prof = crafters.prof, profit = (H.AH.Profit(id)) }
				end
			end
		end
	end
	local profOrder = {}
	for i, p in ipairs(D.PROFESSIONS) do profOrder[p.id] = i end
	local mode = state.sort
	table.sort(items, function(a, b)
		if (a.name ~= nil) ~= (b.name ~= nil) then return a.name ~= nil end
		if mode == "online" and a.on ~= b.on then return a.on > b.on
		elseif mode == "many" and #a.crafters ~= #b.crafters then return #a.crafters > #b.crafters
		elseif mode == "few" and #a.crafters ~= #b.crafters then return #a.crafters < #b.crafters
		elseif mode == "prof" and a.prof ~= b.prof then return (profOrder[a.prof] or 99) < (profOrder[b.prof] or 99)
		elseif mode == "profit" and a.profit ~= b.profit then return (a.profit or -math.huge) > (b.profit or -math.huge) end
		return (a.name or "") < (b.name or "")
	end)
	f.list:SetItems(items)
	f.profD:Refresh(); f.sortD:Refresh(); f.onlineC:Refresh()
	local total = #items
	if not show then total = 0; for _ in pairs(idx.byItem) do total = total + 1 end end
	f.count:SetText((L("%d recetas")):format(total))
	local po = H.Orders and H.Orders.OpenForMe() or 0
	f.ordBtn:SetText(po > 0 and (L("Pedidos (%d)")):format(po) or L("Pedidos"))
	f.empty:SetShown(next(idx.byItem) == nil)
	f.pick:SetShown(not show and next(idx.byItem) ~= nil)
end

UI.RegisterPage("crafters", "Artesanos", "Interface\\Icons\\Trade_BlackSmithing", Build, Refresh, 27)

local deb = H.Debounce(1, function() if UI.IsPageShown("crafters") then UI.RefreshCurrent() end end)
-- sólo cuando llega un nombre que pidió esta página (filas visibles o búsqueda)
H:On("GET_ITEM_INFO_RECEIVED", function(id)
	if id and pending[id] then pending[id] = nil; if UI.IsPageShown("crafters") then deb() end end
end)
