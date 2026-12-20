-- GuildHub :: Subasta del gremio
-- Buscador con la forma de la casa de subastas del juego (nombre, nivel, rareza, categorías
-- a la izquierda y columnas ordenables) sobre los precios que fueron viendo los miembros.
-- Clic: buscarlo en la subasta (si está abierta) · Mayús+clic: enlazar · Clic derecho: más.
local _, H = ...
local L = H.L
local UI = H.UI
local Plain = H.Plain

local state = { search = "", minLvl = nil, maxLvl = nil, quality = -1, cat = nil, sub = nil, slot = nil, sort = "p", desc = false, days = 0 }

-- Categorías en el orden de la subasta clásica (id de clase de objeto del juego).
local CATS = {
	{ id = 2,  name = "Armas" },
	{ id = 4,  name = "Armadura" },
	{ id = 1,  name = "Contenedores" },
	{ id = 0,  name = "Consumibles" },
	{ id = 7,  name = "Bienes comerciables" },
	{ id = 6,  name = "Proyectiles" },
	{ id = 11, name = "Carcajes" },
	{ id = 9,  name = "Recetas" },
	{ id = 5,  name = "Componentes" },
	{ id = 15, name = "Miscelánea" },
}
H.LT(CATS)

local QUALITIES = {
	{ value = -1, text = "Todas" },
	{ value = 0, text = "|cff9d9d9dPobre|r" },
	{ value = 1, text = "|cffffffffComún|r" },
	{ value = 2, text = "|cff1eff00Poco común|r" },
	{ value = 3, text = "|cff0070ddRaro|r" },
	{ value = 4, text = "|cffa335eeÉpico|r" },
	{ value = 5, text = "|cffff8000Legendario|r" },
}
H.LT(QUALITIES)

local AGES = {
	{ value = 0,  text = "Cualquier fecha" },
	{ value = 1,  text = "Visto hoy" },
	{ value = 3,  text = "Últimos 3 días" },
	{ value = 7,  text = "Últimos 7 días" },
}
H.LT(AGES)

local function CatName(c)
	local n = GetItemClassInfo and Plain(GetItemClassInfo(c.id))
	return (type(n) == "string" and n ~= "") and n or c.name
end

-- Nombres de subcategorías: los del juego si los informa; si no, los aprendidos de los
-- objetos vistos y, por último, esta tabla.
local SUBNAMES = {
	[2]  = { [0] = "Hachas de una mano", "Hachas de dos manos", "Arcos", "Armas de fuego", "Mazas de una mano", "Mazas de dos manos", "Armas de asta", "Espadas de una mano", "Espadas de dos manos", [10] = "Bastones", [13] = "Armas de puño", [14] = "Misceláneas", [15] = "Dagas", [16] = "Arrojadizas", [18] = "Ballestas", [19] = "Varitas", [20] = "Cañas de pescar" },
	[4]  = { [0] = "Misceláneas", "Tela", "Cuero", "Malla", "Placas", [6] = "Escudos", [7] = "Libros", [8] = "Ídolos", [9] = "Tótems" },
	[1]  = { [0] = "Bolsas", "Bolsas de almas", "Bolsas de herboristería", "Bolsas de encantamiento", "Bolsas de ingeniería" },
	[0]  = { [0] = "Consumibles", "Pociones", "Elixires", "Frascos", "Pergaminos", "Comida y bebida", "Mejoras de objeto", "Vendas", "Otros" },
	[7]  = { [0] = "Objetos comerciables", "Piezas", "Explosivos", "Dispositivos", "Joyería", "Tela", "Cuero", "Metal y piedra", "Carne", "Hierbas", "Elementales", "Otros", "Encantamiento" },
	[6]  = { [2] = "Flechas", [3] = "Balas" },
	[11] = { [2] = "Carcajes", [3] = "Bolsas de munición" },
	[9]  = { [0] = "Libros", "Peletería", "Sastrería", "Ingeniería", "Herrería", "Cocina", "Alquimia", "Primeros auxilios", "Encantamiento", "Pesca", "Joyería" },
	[5]  = { [0] = "Componentes" },
	[15] = { [0] = "Chatarra", "Componentes", "Mascotas", "Festividades", "Otros", "Monturas" },
}
local learned = {}   -- [cid][sid] = nombre visto en un objeto

local function SubName(cid, sid)
	local fn = GetItemSubClassInfo or (C_Item and C_Item.GetItemSubClassInfo)
	local ok, n = false, nil
	if fn then ok, n = pcall(fn, cid, sid); n = ok and Plain(n) or nil end
	if type(n) == "string" and n ~= "" then return n end
	n = learned[cid] and learned[cid][sid]
	if n then return n end
	n = SUBNAMES[cid] and SUBNAMES[cid][sid]
	return n and L(n) or nil
end

-- Subcategorías de cada categoría, como en la subasta del juego (si el juego no informa
-- la lista, se usa esta; las que no existan en el cliente se descartan solas).
local SUBS = {
	[2]  = { 0, 1, 2, 3, 4, 5, 6, 7, 8, 10, 13, 15, 16, 18, 19, 20, 14 },
	[4]  = { 1, 2, 3, 4, 6, 7, 8, 9, 0 },
	[1]  = { 0, 1, 2, 3, 4 },
	[0]  = { 1, 2, 3, 4, 5, 6, 7, 8, 0 },
	[7]  = { 5, 6, 7, 8, 9, 10, 12, 1, 2, 3, 11, 0 },
	[6]  = { 2, 3 },
	[11] = { 2, 3 },
	[9]  = { 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10 },
	[5]  = { 0 },
	[15] = { 0, 1, 2, 3, 4, 5 },
}

local function SubList(cid)
	local ids = {}
	local fn = (C_AuctionHouse and C_AuctionHouse.GetAuctionItemSubClasses) or GetAuctionItemSubClasses
	if fn then
		local ok, a = pcall(function() return { fn(cid) } end)
		if ok and type(a) == "table" then
			if type(a[1]) == "table" then a = a[1] end
			for _, v in ipairs(a) do v = tonumber(Plain(v)); if v then ids[#ids + 1] = v end end
		end
	end
	if #ids == 0 then for _, v in ipairs(SUBS[cid] or {}) do ids[#ids + 1] = v end end
	local out = {}
	for _, sid in ipairs(ids) do
		local name = SubName(cid, sid)
		if name then out[#out + 1] = { id = sid, name = name } end
	end
	return out
end

-- Tercer nivel en armaduras: la parte del cuerpo (como «Malla > Cabeza»).
local ARMOR_SLOTS = {
	cloth = { "INVTYPE_HEAD", "INVTYPE_SHOULDER", "INVTYPE_CLOAK", "INVTYPE_CHEST", "INVTYPE_WRIST", "INVTYPE_HAND", "INVTYPE_WAIST", "INVTYPE_LEGS", "INVTYPE_FEET" },
	body  = { "INVTYPE_HEAD", "INVTYPE_SHOULDER", "INVTYPE_CHEST", "INVTYPE_WRIST", "INVTYPE_HAND", "INVTYPE_WAIST", "INVTYPE_LEGS", "INVTYPE_FEET" },
	misc  = { "INVTYPE_NECK", "INVTYPE_FINGER", "INVTYPE_TRINKET", "INVTYPE_HOLDABLE", "INVTYPE_CLOAK", "INVTYPE_HEAD", "INVTYPE_BODY", "INVTYPE_TABARD" },
}
local function SlotList(cid, sid)
	if cid ~= 4 then return nil end
	if sid == 1 then return ARMOR_SLOTS.cloth elseif sid >= 2 and sid <= 4 then return ARMOR_SLOTS.body elseif sid == 0 then return ARMOR_SLOTS.misc end
	return nil
end
local function SlotName(loc)
	local n = _G[loc]
	return (type(n) == "string" and n ~= "") and n or loc
end
-- las túnicas cuentan como pecho
local function SameSlot(a, b) if a == "INVTYPE_ROBE" then a = "INVTYPE_CHEST" end return a == b end

-------------------------------------------------------------------------------
-- Datos de objetos (se piden al juego los que todavía no conoce)
-------------------------------------------------------------------------------
-- Antes se pedían los datos completos de todos los objetos al abrir (miles): el juego los
-- buscaba en el servidor uno por uno y la ventana se trababa. Ahora:
--   * categoría, subcategoría, parte del cuerpo e ícono salen al instante del cliente (sin
--     pedir nada al servidor), para todos;
--   * nombre, calidad y nivel se piden sólo para las filas que se ven (o si se filtra por
--     calidad o nivel), y la lista se actualiza cuando llegan.
local info = {}      -- [id] = datos completos
local inst = {}      -- [id] = datos instantáneos (categoría, ícono...)
local pending = {}   -- [id] = true: pedido al juego, esperando respuesta
local asked = {}     -- objetos ya pedidos (una sola vez)

local function Instant(id)
	local i = inst[id]
	if i ~= nil then return i or nil end
	local fn = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
	local ok, _, _, _, loc, tex, classID, subID
	if fn then ok, _, _, _, loc, tex, classID, subID = pcall(fn, id) end
	if ok and Plain(classID) then
		i = { cls = Plain(classID), sub = Plain(subID), loc = Plain(loc), tex = Plain(tex), partial = true }
	else
		i = false
	end
	inst[id] = i
	return i or nil
end

-- Datos completos; si no están, los pide al servidor (una vez) y devuelve nil.
local function ItemInfo(id)
	local i = info[id]
	if i then return i end
	local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
	local name, link, quality, ilvl, minLvl, _, subType, _, loc, tex, _, classID, subID = getInfo(id)
	if not name then
		if not asked[id] then
			asked[id] = true
			pending[id] = true
			if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
		end
		return nil
	end
	i = { name = Plain(name), link = Plain(link), q = Plain(quality) or 1, ilvl = Plain(ilvl), lvl = Plain(minLvl) or 0,
		tex = Plain(tex), cls = Plain(classID), sub = Plain(subID), loc = Plain(loc) }
	info[id] = i
	subType = Plain(subType)
	if i.cls and i.sub and type(subType) == "string" and subType ~= "" then
		learned[i.cls] = learned[i.cls] or {}
		learned[i.cls][i.sub] = subType
	end
	return i
end

local refreshSoon = H.Debounce(1, function()
	if UI.IsPageShown and not UI.IsPageShown("auction") then return end
	UI.RefreshCurrent()
end)
-- sólo cuando llega un objeto que pidió esta página (las filas que se ven)
H:On("GET_ITEM_INFO_RECEIVED", function(id)
	id = Plain(id)
	if id and pending[id] then pending[id] = nil; refreshSoon() end
end)

-------------------------------------------------------------------------------
-- Acciones sobre un objeto
-------------------------------------------------------------------------------
-- Si la subasta del juego está abierta, poner el nombre en su buscador.
function H.AH.SearchInGame(name)
	if not name then return false end
	if BrowseName and AuctionFrame and AuctionFrame:IsShown() then
		BrowseName:SetText(name)
		if AuctionFrameBrowse_Search then pcall(AuctionFrameBrowse_Search) end
		return true
	end
	local sb = AuctionHouseFrame and AuctionHouseFrame:IsShown() and AuctionHouseFrame.SearchBar
	if sb and sb.SearchBox then
		sb.SearchBox:SetText(name)
		if sb.StartSearch then pcall(sb.StartSearch, sb) end
		return true
	end
	return false
end

local function RowMenu(it)
	local i = info[it.id]
	UI.ContextMenu({
		{ text = i and i.name or ("#" .. it.id), title = true },
		{ text = L("Agregar a la lista de compras"), fn = function() if H.Shop then H.Shop.Add(it.id, 1) end end },
		{ text = L("Buscar en la subasta del juego"), disabled = not (i and ((AuctionFrame and AuctionFrame:IsShown()) or (AuctionHouseFrame and AuctionHouseFrame:IsShown()))),
			fn = function() H.AH.SearchInGame(i and i.name) end },
		{ text = L("Historial de precio"), fn = function() H.AH.ShowHistory(it.id, i and i.name or it.n) end },
		{ text = H.AH.Alert(it.id) and L("Cambiar alerta de precio...") or L("Avisarme si baja de..."), fn = function() H.AH.AskAlert(it.id, i and i.name or it.n) end },
		{ text = L("Pedir a un artesano del gremio"), disabled = not (H.Char.Crafters(it.id)), fn = function() H.Orders.Show(it.id) end },
		{ text = L("Abrir la lista de compras"), fn = function() if H.Shop then H.Shop.Show(true) end end },
	})
end

-------------------------------------------------------------------------------
-- Filtro
-------------------------------------------------------------------------------
-- Nombre para buscar: el que ya se sabe (datos, lo guardado con el precio o la caché del
-- juego). Si no hay, se pide al servidor de a tandas y la lista se completa sola al llegar;
-- lo aprendido queda guardado con el precio para la próxima búsqueda.
local askBudget = 0
local function SearchName(it, i)
	local n = it.ln
	if n then return n end
	n = (i and i.name) or it.n or H.Char.ItemName(it.id, true)
	if not n and askBudget > 0 and not asked[it.id] then
		askBudget = askBudget - 1
		ItemInfo(it.id)
	end
	if not n then return nil end
	if not it.n then
		it.n = n
		local saved = H.G().ah[tostring(it.id)]
		if type(saved) == "table" and not saved.n then saved.n = n end
	end
	it.ln = n:lower()
	return it.ln
end

local function Matches(it, i)
	if state.search ~= "" then
		local n = SearchName(it, i)
		if not n or not n:find(state.search, 1, true) then return false end
	end
	if state.days > 0 and (H.Now() - it.at) > state.days * 86400 then return false end
	if not i then return state.cat == nil and state.quality < 0 and not state.minLvl and not state.maxLvl end
	-- calidad y nivel necesitan los datos completos: se piden sólo si se filtra por eso
	if state.quality >= 0 or state.minLvl or state.maxLvl then
		local full = info[it.id] or ItemInfo(it.id)
		if not full then return false end
		if state.quality >= 0 and full.q < state.quality then return false end
		if state.minLvl and full.lvl < state.minLvl then return false end
		if state.maxLvl and full.lvl > state.maxLvl then return false end
	end
	if state.cat and i.cls ~= state.cat then return false end
	if state.sub and i.sub ~= state.sub then return false end
	if state.slot and not SameSlot(i.loc, state.slot) then return false end
	return true
end

-- columna -> campo por el que se ordena
local SORT_FIELD = { n = "name", l = "lvl", q = "q", a = "at", p = "p" }

-------------------------------------------------------------------------------
-- Interfaz
-------------------------------------------------------------------------------
local COLS = {
	{ key = "n", text = "Nombre",          x = 0,   w = 260 },
	{ key = "l", text = "Nivel",           x = 262, w = 46 },
	{ key = "q", text = "Cantidad",        x = 310, w = 66 },
	{ key = "a", text = "Visto",           x = 378, w = 96 },
	{ key = "p", text = "Precio unitario", x = 476, w = 130 },
}
H.LT(COLS)

local subCache = {}
local function CatItems(all)
	local out = { { kind = "all" } }
	for _, c in ipairs(CATS) do
		out[#out + 1] = { kind = "cat", id = c.id, name = CatName(c) }
		if state.cat == c.id then
			-- las del juego y, además, las que aparezcan en los datos
			subCache[c.id] = subCache[c.id] or SubList(c.id)
			local subs, seen = {}, {}
			for _, s in ipairs(subCache[c.id]) do subs[#subs + 1] = s; seen[s.id] = true end
			for _, it in ipairs(all) do
				local i = info[it.id] or Instant(it.id)
				if i and i.cls == c.id and i.sub and not seen[i.sub] then
					seen[i.sub] = true
					local n = SubName(c.id, i.sub)
					if n then subs[#subs + 1] = { id = i.sub, name = n } end
				end
			end
			for _, s in ipairs(subs) do
				out[#out + 1] = { kind = "sub", cid = c.id, id = s.id, name = s.name }
				local slots = state.sub == s.id and SlotList(c.id, s.id)
				if slots then
					for _, loc in ipairs(slots) do out[#out + 1] = { kind = "slot", cid = c.id, sid = s.id, id = loc, name = SlotName(loc) } end
				end
			end
		end
	end
	return out
end

local function Build(f)
	local hdr = UI.Header(f, L("Subasta del gremio"))
	hdr:SetPoint("TOPLEFT", 4, -4)
	f.shopBtn = UI.Button(f, L("Lista de compras"), 120, 22, function() H.Shop.Show() end,
		L("Materiales y objetos que querés comprar, con lo que te falta y el costo estimado."))
	f.shopBtn:SetPoint("TOPRIGHT", -4, -2)
	f.alertBtn = UI.Button(f, L("Alertas"), 80, 22, function() H.AH.AlertsMenu() end, L("Tus alertas de precio: te avisa cuando alguien del gremio ve un objeto por debajo de tu límite."))
	f.alertBtn:SetPoint("RIGHT", f.shopBtn, "LEFT", -6, 0)
	f.scanBtn = UI.Button(f, L("Escanear subasta"), 170, 22, function() H.AH.StartScan() end,
		L("Lee todos los precios publicados y los comparte con el gremio. Hace falta tener abierta la casa de subastas; también está el mismo botón en su ventana."))
	f.scanBtn:SetPoint("RIGHT", f.alertBtn, "LEFT", -6, 0)
	function f:UpdateScan()
		local running, n = H.AH.Scanning()
		self.scanBtn:SetText(running and (L("Detener escaneo (%d)")):format(n) or L("Escanear subasta"))
		self.scanBtn:SetEnabled(running or H.AH.CanScan())
	end
	H:On("GH_AH_SCAN", function() if f:IsVisible() then f:UpdateScan() end end)
	-- barra de búsqueda (como la de la subasta)
	local y = -30
	local lab = UI.Text(f, "GameFontNormalSmall", L("Nombre")); lab:SetPoint("TOPLEFT", 4, y)
	f.search = UI.Edit(f, 200, 22, { search = true, onChange = function(t) state.search = H.Trim(t):lower(); UI.RefreshCurrent() end })
	f.search:SetPoint("TOPLEFT", 4, y - 14)
	local lab2 = UI.Text(f, "GameFontNormalSmall", L("Rango de niveles")); lab2:SetPoint("TOPLEFT", 214, y)
	local function LvlSet(field) return function(t) state[field] = tonumber(t); UI.RefreshCurrent() end end
	f.minL = UI.Edit(f, 36, 22, { numeric = true, max = 2, onChange = LvlSet("minLvl") }); f.minL:SetPoint("TOPLEFT", 214, y - 14)
	local dash = UI.Text(f, "GameFontHighlight", "-"); dash:SetPoint("LEFT", f.minL, "RIGHT", 4, 0)
	f.maxL = UI.Edit(f, 36, 22, { numeric = true, max = 2, onChange = LvlSet("maxLvl") }); f.maxL:SetPoint("LEFT", f.minL, "RIGHT", 14, 0)
	local lab3 = UI.Text(f, "GameFontNormalSmall", L("Rareza")); lab3:SetPoint("TOPLEFT", 320, y)
	f.quality = UI.Dropdown(f, 130, function() return QUALITIES end, function() return state.quality end, function(v) state.quality = v; UI.RefreshCurrent() end)
	f.quality:SetPoint("TOPLEFT", 320, y - 14)
	local lab4 = UI.Text(f, "GameFontNormalSmall", L("Antigüedad del precio")); lab4:SetPoint("TOPLEFT", 456, y)
	f.age = UI.Dropdown(f, 140, function() return AGES end, function() return state.days end, function(v) state.days = v; UI.RefreshCurrent() end)
	f.age:SetPoint("TOPLEFT", 456, y - 14)
	f.reset = UI.Button(f, L("Restablecer"), 90, 22, function()
		state.search, state.minLvl, state.maxLvl, state.quality, state.cat, state.sub, state.slot, state.days = "", nil, nil, -1, nil, nil, nil, 0
		f.search:SetText(""); f.minL:SetText(""); f.maxL:SetText("")
		UI.RefreshCurrent()
	end)
	f.reset:SetPoint("TOPLEFT", 602, y - 14)

	-- categorías
	local cp = UI.Panel(f)
	cp:SetPoint("TOPLEFT", 0, -70); cp:SetPoint("BOTTOMLEFT", 0, 0); cp:SetWidth(160)
	f.cats = UI.List(cp, 20, function(row)
		row.text = UI.Text(row, "GameFontNormalSmall"); row.text:SetPoint("LEFT", 8, 0); row.text:SetPoint("RIGHT", -2, 0)
		row.text:SetWordWrap(false)
		row.sel = row:CreateTexture(nil, "BACKGROUND", nil, 2)
		row.sel:SetAllPoints(); row.sel:SetColorTexture(UI.ACCENT[1], UI.ACCENT[2], UI.ACCENT[3], 0.18)
		row:SetScript("OnClick", function(self)
			local c = self.item
			if c.kind == "all" then state.cat, state.sub, state.slot = nil, nil, nil
			elseif c.kind == "cat" then
				if state.cat == c.id and not state.sub then state.cat = nil else state.cat = c.id end
				state.sub, state.slot = nil, nil
			elseif c.kind == "sub" then
				state.cat = c.cid
				if state.sub == c.id and not state.slot then state.sub = nil else state.sub = c.id end
				state.slot = nil
			else state.cat, state.sub, state.slot = c.cid, c.sid, (state.slot == c.id) and nil or c.id end
			UI.RefreshCurrent()
		end)
	end, function(row, c)
		local sel
		if c.kind == "all" then
			row.text:SetText(L("Todas las categorías")); sel = state.cat == nil
		elseif c.kind == "cat" then
			row.text:SetText(c.name); sel = state.cat == c.id and not state.sub
		elseif c.kind == "sub" then
			row.text:SetText("    |cffdddddd" .. c.name .. "|r"); sel = state.sub == c.id and state.cat == c.cid and not state.slot
		else
			row.text:SetText("        |cffaaaaaa" .. c.name .. "|r"); sel = state.slot == c.id and state.sub == c.sid
		end
		row.sel:SetShown(sel and true or false)
	end)
	f.cats:SetPoint("TOPLEFT", 4, -4); f.cats:SetPoint("BOTTOMRIGHT", -4, 4)

	-- resultados
	local rp = UI.Panel(f)
	rp:SetPoint("TOPLEFT", cp, "TOPRIGHT", 6, 0); rp:SetPoint("BOTTOMRIGHT")
	f.heads = {}
	for _, c in ipairs(COLS) do
		local b = UI.Button(rp, c.text, c.w, 20, function()
			if state.sort == c.key then state.desc = not state.desc else state.sort, state.desc = c.key, false end
			UI.RefreshCurrent()
		end)
		b:SetPoint("TOPLEFT", 4 + c.x, -4)
		b.key, b.label = c.key, c.text
		f.heads[#f.heads + 1] = b
	end
	f.count = UI.Text(rp, "GameFontDisableSmall", nil, "RIGHT"); f.count:SetPoint("BOTTOMRIGHT", -10, 6)
	f.hint = UI.Text(rp, "GameFontDisableSmall", L("Clic: buscar en la subasta abierta · Mayús+clic: enlazar · Clic derecho: lista de compras"))
	f.hint:SetPoint("BOTTOMLEFT", 8, 6)
	f.list = UI.List(rp, 26, function(row)
		row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
		row.icon = row:CreateTexture(nil, "ARTWORK"); row.icon:SetSize(22, 22); row.icon:SetPoint("LEFT", 4, 0)
		row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
		row.name = UI.Text(row, "GameFontHighlightSmall"); row.name:SetPoint("LEFT", 30, 0); row.name:SetWidth(232); row.name:SetWordWrap(false)
		row.lvl = UI.Text(row, "GameFontHighlightSmall", nil, "CENTER"); row.lvl:SetPoint("LEFT", 262, 0); row.lvl:SetWidth(46)
		row.qty = UI.Text(row, "GameFontHighlightSmall", nil, "CENTER"); row.qty:SetPoint("LEFT", 310, 0); row.qty:SetWidth(66)
		row.age = UI.Text(row, "GameFontDisableSmall", nil, "CENTER"); row.age:SetPoint("LEFT", 378, 0); row.age:SetWidth(96)
		row.price = UI.Text(row, "GameFontHighlightSmall", nil, "RIGHT"); row.price:SetPoint("LEFT", 476, 0); row.price:SetWidth(130)
		row:SetScript("OnEnter", function(self)
			local it = self.item
			if not it then return end
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			pcall(GameTooltip.SetItemByID, GameTooltip, it.id)
			GameTooltip:AddLine(" ")
			GameTooltip:AddLine((L("Visto por %s, %s")):format(H.Short(it.by or "?"), H.AH.Age(it.at)), 0.6, 0.6, 0.6)
			local st = H.AH.HistoryStats(it.id)
			if st and st.n > 1 then
				GameTooltip:AddDoubleLine(L("Mínimo / promedio (historial):"), H.AH.Money(st.min) .. " / " .. H.AH.Money(st.avg), 0.6, 0.6, 0.6, 1, 1, 1)
			end
			local al = H.AH.Alert(it.id)
			if al then GameTooltip:AddDoubleLine(L("Tu alerta:"), H.AH.Money(al.max), 0.4, 1, 0.4, 1, 1, 1) end
			GameTooltip:Show()
		end)
		row:SetScript("OnLeave", function() GameTooltip:Hide() end)
		row:SetScript("OnClick", function(self, button)
			local it = self.item
			if not it then return end
			local i = info[it.id]
			if button == "RightButton" then RowMenu(it) return end
			if IsModifiedClick and IsModifiedClick("CHATLINK") and i and i.link then
				if ChatEdit_InsertLink then ChatEdit_InsertLink(i.link) end
				return
			end
			if not H.AH.SearchInGame(i and i.name or it.n) then
				H.Print(L("Abrí la casa de subastas para buscar este objeto."))
			end
		end)
	end, function(row, it)
		-- fila visible: pedir los datos completos si faltan (llegan y se actualiza sola)
		local i = ItemInfo(it.id) or Instant(it.id)
		row.icon:SetTexture((i and i.tex) or H.Char.ItemIcon(it.id))
		local color = i and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[i.q]
		local name = i and i.name or it.n or ("#" .. it.id)
		row.name:SetText(color and (color.hex .. name .. "|r") or name)
		row.lvl:SetText(i and i.lvl and i.lvl > 0 and i.lvl or "")
		row.qty:SetText(it.q or "")
		row.age:SetText(H.AH.Age(it.at))
		row.price:SetText(H.AH.Money(it.p))
	end)
	f.list:SetPoint("TOPLEFT", 4, -26); f.list:SetPoint("BOTTOMRIGHT", -4, 22)
	f.empty = UI.Text(rp, "GameFontDisable", L("Todavía no hay precios. Abrí la casa de subastas y tocá «Escanear subasta», o buscá algo: cada búsqueda de alguien del gremio con GuildHub también suma precios."), "CENTER")
	f.empty:SetPoint("CENTER"); f.empty:SetWidth(440)
end

local function Refresh(f)
	f.quality:Refresh(); f.age:Refresh()
	f:UpdateScan()
	local all = H.AH.All()
	local rows = {}
	askBudget = 150   -- nombres desconocidos que se piden por actualización
	for _, it in ipairs(all) do
		-- lo que ya se sabe, sin pedir nada al servidor
		local i = info[it.id] or Instant(it.id)
		if Matches(it, i) then
			it.name = i and i.name or it.n
			it.lvl = i and i.lvl or 0
			it.qual = i and i.q or 0
			rows[#rows + 1] = it
		end
	end
	-- una sola comparación por par (antes eran dos, con miles de filas)
	local fld = SORT_FIELD[state.sort] or "p"
	local zero = fld == "name" and "" or 0
	local inv = (fld == "at") ~= (state.desc and true or false)   -- «Visto»: lo más nuevo primero
	table.sort(rows, function(a, b)
		local x, y = a[fld] or zero, b[fld] or zero
		if x ~= y then if inv then return x > y end return x < y end
		return (a.name or "") < (b.name or "")
	end)
	f.list:SetItems(rows)
	f.cats:SetItems(CatItems(all))
	for _, b in ipairs(f.heads) do
		b.text:SetText(state.sort == b.key and ("|cffffd100" .. b.label .. (state.desc and " v" or " ^") .. "|r") or b.label)
	end
	f.count:SetText((L("%d de %d objetos")):format(#rows, #all))
	f.empty:SetShown(#all == 0)
end

UI.RegisterPage("auction", "Subasta", "Interface\\Icons\\INV_Misc_Coin_01", Build, Refresh, 58)

-------------------------------------------------------------------------------
-- Historial de un precio y alertas
-------------------------------------------------------------------------------
local histWin
function H.AH.ShowHistory(id, name)
	if not histWin then
		local w = UI.Window("GuildHubPriceHistory", L("Historial de precio"), 560, 320)
		w.icon:SetTexture("Interface\\Icons\\INV_Misc_Coin_02")
		w.chart = UI.LineChart(w)
		w.chart:SetPoint("TOPLEFT", 10, -60); w.chart:SetPoint("BOTTOMRIGHT", -10, 10)
		w.info = UI.Text(w, "GameFontHighlight"); w.info:SetPoint("TOPLEFT", 12, -36); w.info:SetPoint("RIGHT", -12, 0); w.info:SetJustifyH("LEFT")
		histWin = w
	end
	local w = histWin
	local h = H.AH.History(id)
	local pts, labels = {}, {}
	for i, pt in ipairs(h) do pts[i] = pt[2] / 10000; labels[i] = date("%d/%m", pt[1]) end
	local st = H.AH.HistoryStats(id)
	w.title:SetText((L("Historial de precio: %s")):format(name or ("#" .. id)))
	if st then
		w.info:SetText((L("Mínimo %s · promedio %s · último %s  |cff888888(%d días con datos, en oro)|r")):format(
			H.AH.Money(st.min), H.AH.Money(st.avg), H.AH.Money(st.last), st.n))
	else
		w.info:SetText(L("|cff888888Todavía no hay historial: se arma solo con cada precio que ve el gremio.|r"))
	end
	w.chart:SetSeries(#pts > 0 and { { name = name or "?", points = pts, r = 1, g = 0.82, b = 0 } } or {}, labels,
		function(v) return ("%.1fg"):format(v) end)
	w:Show()
end

-- Pide el precio máximo (en oro) para una alerta.
local askWin
function H.AH.AskAlert(id, name)
	if not askWin then
		local w = UI.Window("GuildHubPriceAlert", L("Alerta de precio"), 360, 140)
		w.icon:SetTexture("Interface\\Icons\\INV_Misc_Coin_02")
		w.lbl = UI.Text(w, "GameFontHighlight"); w.lbl:SetPoint("TOPLEFT", 12, -38); w.lbl:SetPoint("RIGHT", -12, 0); w.lbl:SetJustifyH("LEFT")
		w.edit = UI.Edit(w, 120, 22, { max = 12, onEnter = function() w.ok:Click() end }); w.edit:SetPoint("TOPLEFT", 12, -64)
		local g = UI.Text(w, "GameFontHighlight", L("oro")); g:SetPoint("LEFT", w.edit, "RIGHT", 6, 0)
		w.ok = UI.Button(w, L("Guardar"), 90, 22, function()
			local v = tonumber((w.edit:GetText():gsub(",", ".")))
			if not v or v <= 0 then H.Print(L("Escribí un precio en oro, por ejemplo 2.5")) return end
			H.AH.SetAlert(w.id, math.floor(v * 10000 + 0.5), w.name)
			w:Hide()
			UI.RefreshCurrent()
		end)
		w.ok:SetPoint("BOTTOMRIGHT", -12, 10)
		w.del = UI.Button(w, L("Quitar alerta"), 100, 22, function() H.AH.SetAlert(w.id, nil); w:Hide(); UI.RefreshCurrent() end)
		w.del:SetPoint("RIGHT", w.ok, "LEFT", -6, 0)
		askWin = w
	end
	local w = askWin
	w.id, w.name = id, name
	w.lbl:SetText((L("Avisarme cuando %s esté a este precio o menos:")):format(name or ("#" .. id)))
	local a = H.AH.Alert(id)
	w.edit:SetText(a and ("%.2f"):format(a.max / 10000) or "")
	w.del:SetShown(a ~= nil)
	w:Show()
	w.edit.edit:SetFocus()
end

function H.AH.AlertsMenu()
	local items = { { text = L("Tus alertas de precio"), title = true } }
	for _, a in ipairs(H.AH.AlertList()) do
		local p = H.AH.Price(a.id)
		items[#items + 1] = {
			text = ("%s <= %s%s"):format(a.n or ("#" .. a.id), H.AH.Money(a.max), p and ("  |cff888888(" .. L("ahora") .. " " .. H.AH.Money(p.p) .. ")|r") or ""),
			fn = function() H.AH.AskAlert(a.id, a.n) end,
		}
	end
	if #items == 1 then items[2] = { text = L("Ninguna. Clic derecho en un objeto: «Avisarme si baja de...»."), disabled = true } end
	UI.ContextMenu(items)
end
