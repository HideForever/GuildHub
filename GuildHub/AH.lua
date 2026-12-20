-- GuildHub :: precios de la casa de subastas compartidos por el gremio
--
-- Cada vez que un miembro con GuildHub busca algo en la subasta, se anota el precio más
-- bajo por unidad (compra directa) y la cantidad vista de cada objeto. Se comparte con el
-- gremio en la colección "ah" (objeto -> { p = precio por unidad en cobre, q = cantidad,
-- n = nombre, at = cuándo se vio }); el dato más reciente reemplaza al anterior.
-- No hace búsquedas por su cuenta: sólo lee lo que el jugador ya está viendo.
local _, H = ...
local L = H.L
local Plain = H.Plain
local AH = {}
H.AH = AH

local out = {}        -- [itemID] = { p, q, n } listo para publicar
local pages = {}      -- búsqueda clásica: [página] = { [itemID] = { p, q, n } }
local curPage = 0

local function Merge(into, id, name, unit, qty)
	if not id or not unit or unit <= 0 then return end
	local s = into[id]
	if not s then s = { p = unit, q = 0 }; into[id] = s end
	if unit < s.p then s.p = unit end
	s.q = s.q + (qty or 1)
	if type(name) == "string" and name ~= "" then s.n = name end
end

-- Junta todas las páginas vistas de la búsqueda actual.
local function Collect()
	local all = {}
	for _, page in pairs(pages) do
		for id, s in pairs(page) do
			local a = all[id]
			if not a then all[id] = { p = s.p, q = s.q, n = s.n }
			else
				if s.p < a.p then a.p = s.p end
				a.q = a.q + s.q
				a.n = a.n or s.n
			end
		end
	end
	for id, a in pairs(all) do out[id] = a end
end

-- Subasta clásica: página de resultados de la búsqueda.
local function ReadLegacy()
	if not H.ModuleOn("auction") then return end
	if not (GetNumAuctionItems and GetAuctionItemInfo) then return end
	local okN, n = pcall(GetNumAuctionItems, "list")
	n = okN and tonumber(Plain(n)) or 0
	local page = {}
	for i = 1, n do
		local ok, name, _, count, _, _, _, _, _, _, buyout, _, _, _, _, _, _, itemID = pcall(GetAuctionItemInfo, "list", i)
		if ok then
			count, buyout, itemID = tonumber(Plain(count)), tonumber(Plain(buyout)), tonumber(Plain(itemID))
			if itemID and buyout and buyout > 0 and count and count > 0 then
				Merge(page, itemID, Plain(name), math.floor(buyout / count + 0.5), count)
			end
		end
	end
	pages[curPage] = page
	Collect()
end

local scan   -- escaneo completo en curso (ver más abajo)

-- Subasta moderna: filas de resultados (todas, o sólo las que acaban de llegar).
local function ReadResults(results)
	if type(results) ~= "table" then return end
	for _, r in ipairs(results) do
		local id = type(r) == "table" and r.itemKey and Plain(r.itemKey.itemID)
		local price, qty = id and Plain(r.minPrice), id and Plain(r.totalQuantity)
		if id and price and price > 0 then
			local cur = out[id]
			-- en un escaneo el mismo objeto puede venir en varias filas (rarezas, variantes)
			if scan and cur and scan.seen[id] then
				if price < cur.p then cur.p = price end
				cur.q = (cur.q or 0) + (qty or 1)
			else
				local name = C_Item and C_Item.GetItemNameByID and Plain(C_Item.GetItemNameByID(id))
				out[id] = { p = price, q = qty or 1, n = name }
			end
			if scan and not scan.seen[id] then scan.seen[id] = true; scan.n = scan.n + 1 end
		end
		if scan then scan.rows = scan.rows + 1 end
	end
end

local function ReadModern()
	if not H.ModuleOn("auction") then return end
	local AHapi = C_AuctionHouse
	if not (AHapi and AHapi.GetBrowseResults) then return end
	if scan then return end   -- durante el escaneo se leen sólo las filas nuevas
	local ok, results = pcall(AHapi.GetBrowseResults)
	if ok then ReadResults(results) end
end

if hooksecurefunc and QueryAuctionItems then
	hooksecurefunc("QueryAuctionItems", function(_, _, _, page)
		page = tonumber(page) or 0
		if page == 0 then wipe(pages) end   -- búsqueda nueva
		curPage = page
	end)
end

local readLegacy = H.Debounce(0.5, ReadLegacy)
H:On("AUCTION_ITEM_LIST_UPDATE", readLegacy)
H:On("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", function()
	if scan then
		-- primera tanda del escaneo: la lista entera que devolvió el juego
		scan.waiting, scan.last = false, GetTime()
		if not scan.first then
			scan.first = true
			local ok, results = pcall(C_AuctionHouse.GetBrowseResults)
			if ok and H.ModuleOn("auction") then ReadResults(results) end
		end
		return
	end
	ReadModern()
end)
H:On("AUCTION_HOUSE_BROWSE_RESULTS_ADDED", function(added)
	if scan then
		scan.waiting, scan.last = false, GetTime()
		if H.ModuleOn("auction") then ReadResults(added) end
		return
	end
	ReadModern()
end)

-------------------------------------------------------------------------------
-- Escaneo completo (botón en la subasta): una búsqueda sin texto que trae todo lo
-- publicado, pidiendo más resultados hasta que el juego dice que no hay más.
-------------------------------------------------------------------------------
local ahOpen = false
local scanTicker

local function ScanText()
	if scan then return (L("Detener escaneo (%d)")):format(scan.n) end
	return L("Escanear subasta")
end

local function NotifyScan()
	if AH.scanBtn then AH.scanBtn:SetText(ScanText()) end
	H:Fire("GH_AH_SCAN")
end

local function FinishScan(reason)
	if not scan then return end
	local s = scan
	scan = nil
	if scanTicker then scanTicker:Cancel(); scanTicker = nil end
	H.db.ahScanAt = H.Now()
	local secs = GetTime() - s.started
	if reason == "done" then
		H.Print(L("Escaneo terminado: %d objetos con precio en %d s. Se comparten con el gremio de a poco."), s.n, math.floor(secs))
	else
		H.Print(L("Escaneo detenido: %d objetos con precio hasta ahora. Se comparten con el gremio de a poco."), s.n)
	end
	NotifyScan()
end

local function ScanTick()
	local A = C_AuctionHouse
	if not scan then return end
	if not ahOpen then FinishScan("closed") return end
	local okF, full = pcall(A.HasFullBrowseResults)
	if scan.first and okF and full then FinishScan("done") return end
	local now = GetTime()
	if now - scan.last > 25 then FinishScan("stall") return end
	-- esperar la respuesta del pedido anterior (con un margen por si se pierde)
	if scan.waiting and now - scan.req < 6 then return end
	if not scan.first then return end
	if A.IsThrottledMessageSystemReady and not A.IsThrottledMessageSystemReady() then return end
	if pcall(A.RequestMoreBrowseResults) then
		scan.waiting, scan.req = true, now
	end
	NotifyScan()
end

function AH.CanScan()
	return ahOpen and C_AuctionHouse and C_AuctionHouse.SendBrowseQuery and true or false
end
function AH.Scanning() return scan ~= nil, scan and scan.n or 0 end

function AH.StartScan()
	if scan then FinishScan("stop") return end
	if not H.ModuleOn("auction") then return end
	if not AH.CanScan() then H.Print(L("Abrí la casa de subastas para escanear.")) return end
	local A = C_AuctionHouse
	if A.IsThrottledMessageSystemReady and not A.IsThrottledMessageSystemReady() then
		H.Print(L("La subasta está ocupada; probá de nuevo en unos segundos."))
		return
	end
	local sortOrder = (Enum and Enum.AuctionHouseSortOrder and Enum.AuctionHouseSortOrder.Price) or 0
	local query = { searchString = "", sorts = { { sortOrder = sortOrder, reverseSort = false } }, filters = {}, itemClassFilters = {} }
	local now = GetTime()
	scan = { n = 0, rows = 0, seen = {}, started = now, last = now, req = now, waiting = true, first = false }
	local ok, err = pcall(A.SendBrowseQuery, query)
	if not ok then
		scan = nil
		H.Print(L("No se pudo escanear: %s"), tostring(err))
		return
	end
	H.Print(L("Escaneando la subasta… Puede tardar un minuto; no cierres la ventana."))
	scanTicker = C_Timer.NewTicker(0.5, ScanTick)
	NotifyScan()
end

-- Botón en la ventana de la subasta del juego.
local function AttachButton()
	local frame = _G.AuctionHouseFrame
	if AH.scanBtn or not frame or not H.UI or not H.UI.Button then return end
	local b = H.UI.Button(frame, ScanText(), 170, 22, function() AH.StartScan() end)
	-- debajo de la ventana, por fuera: adentro tapaba botones del juego (Cancelar subasta, etc.)
	b:SetPoint("TOPRIGHT", frame, "BOTTOMRIGHT", -4, -2)
	b:SetFrameLevel(frame:GetFrameLevel() + 20)
	b:HookScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:AddLine(L("GuildHub: escanear subasta"))
		GameTooltip:AddLine(L("Lee todos los precios publicados (tarda entre 10 segundos y un minuto) y los comparte con el gremio. Clic de nuevo para detenerlo."), 1, 1, 1, true)
		local at = H.db.ahScanAt
		GameTooltip:AddLine(at and (L("Último escaneo: %s")):format(AH.Age(at)) or L("Todavía no escaneaste."), 0.6, 0.8, 1)
		GameTooltip:Show()
	end)
	b:HookScript("OnLeave", function() GameTooltip:Hide() end)
	AH.scanBtn = b
end

H:On("AUCTION_HOUSE_SHOW", function()
	ahOpen = true
	if H.ModuleOn("auction") then pcall(AttachButton) end
	if AH.scanBtn then AH.scanBtn:SetShown(H.ModuleOn("auction")) end
	NotifyScan()
end)
H:On("AUCTION_HOUSE_CLOSED", function()
	wipe(pages)
	ahOpen = false
	FinishScan("closed")
	NotifyScan()
end)

-- Publica lo anotado de a tandas, fuera de combate y sin apurar el resto de los mensajes.
H.Ticker(15, function()
	if not next(out) or not IsInGuild() or not H.rosterReady then return end
	if InCombatLockdown() or H.MessagingLocked() then return end
	local now = H.Now()
	local batch, n = {}, 0
	for id, s in pairs(out) do
		batch[tostring(id)] = { p = s.p, q = s.q, n = s.n, at = now }
		out[id] = nil
		n = n + 1
		if n >= 150 then break end
	end
	H.Sync:PublishMany("ah", batch, "LOW")
end)

-------------------------------------------------------------------------------
-- Consultas
-------------------------------------------------------------------------------
-- Último precio conocido de un objeto: { p, q, n, at, by } o nil.
function AH.Price(itemID)
	local it = itemID and H.G().ah[tostring(itemID)]
	if type(it) ~= "table" or it.del or not it.p then return nil end
	return it
end

-- Todos los precios conocidos: lista de { id, p, q, n, at, by }.
-- Guardada: son miles y la página de la subasta la pedía en cada actualización. Se arma de
-- nuevo cuando cambian los precios.
local allCache
function AH.All()
	if allCache then return allCache end
	local list = {}
	for key, it in pairs(H.G().ah) do
		local id = tonumber(key)
		if id and type(it) == "table" and not it.del and it.p then
			list[#list + 1] = { id = id, p = it.p, q = it.q or 0, n = it.n, at = it.at or it.ts or 0, by = it.by }
		end
	end
	allCache = list
	return list
end
H:On("GH_DATA_CHANGED", function(coll) if coll == "ah" or not coll then allCache = nil end end)

-- Precio en texto con íconos de monedas.
function AH.Money(copper)
	copper = math.floor(tonumber(copper) or 0)
	if GetCoinTextureString then return GetCoinTextureString(copper) end
	local g, s, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
	if g > 0 then return ("%dg %ds %dc"):format(g, s, c) end
	if s > 0 then return ("%ds %dc"):format(s, c) end
	return ("%dc"):format(c)
end

-- "hace 3 h", "hace 2 d"...
function AH.Age(ts)
	local d = H.Now() - (ts or 0)
	if d < 3600 then return (L("hace %d min")):format(math.max(1, math.floor(d / 60))) end
	if d < 86400 then return (L("hace %d h")):format(math.floor(d / 3600)) end
	return (L("hace %d d")):format(math.floor(d / 86400))
end

-- Línea en el cuadro de información de los objetos.
local function TooltipLine(tt)
	if not H.ModuleOn("auction") then return end
	if not tt or not tt.GetItem then return end
	local ok, _, link = pcall(tt.GetItem, tt)
	link = ok and Plain(link)
	local id = type(link) == "string" and tonumber(link:match("item:(%d+)"))
	local it = id and AH.Price(id)
	if not it then return end
	tt:AddDoubleLine(L("Subasta (GuildHub)"), AH.Money(it.p) .. "  |cff888888" .. AH.Age(it.at or it.ts) .. "|r", 0.5, 0.8, 1, 1, 1, 1)
end

if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
	TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tt) pcall(TooltipLine, tt) end)
elseif GameTooltip and GameTooltip.HookScript then
	GameTooltip:HookScript("OnTooltipSetItem", function(tt) pcall(TooltipLine, tt) end)
	if ItemRefTooltip then ItemRefTooltip:HookScript("OnTooltipSetItem", function(tt) pcall(TooltipLine, tt) end) end
end

-------------------------------------------------------------------------------
-- Historial de precios (local: se arma con cada precio nuevo que llega del gremio,
-- un punto por día con el más bajo) y alertas de precio (tuyas, en todos tus personajes).
-------------------------------------------------------------------------------
local HIST_DAYS = 60

local function DayKey(ts) return date("%Y-%m-%d", ts) end

-- only: claves a revisar (nil = todas)
local function RecordHistory(only)
	local g = H.G()
	g.ahHist = g.ahHist or {}
	local hist = g.ahHist
	local cutoff = H.Now() - HIST_DAYS * 86400
	for key, it in pairs(only or g.ah) do
		if only then it = g.ah[key] end
		if type(it) == "table" and not it.del and it.p and (it.at or it.ts) then
			local at = it.at or it.ts
			if at >= cutoff then
				local h = hist[key]
				if not h then h = {}; hist[key] = h end
				local last = h[#h]
				local day = DayKey(at)
				if last and DayKey(last[1]) == day then
					if it.p < last[2] then last[2] = it.p end
					if at > last[1] then last[1] = at end
				elseif not last or at > last[1] then
					h[#h + 1] = { at, it.p }
				end
				while h[1] and h[1][1] < cutoff do table.remove(h, 1) end
			end
		end
	end
end

-- Puntos { {at, precio}, ... } de los últimos días.
function AH.History(itemID)
	local h = H.G().ahHist and H.G().ahHist[tostring(itemID)]
	return h or {}
end

-- Resumen: mínimo, promedio y último precio del historial.
function AH.HistoryStats(itemID)
	local h = AH.History(itemID)
	if #h == 0 then return nil end
	local min, sum = math.huge, 0
	for _, pt in ipairs(h) do
		if pt[2] < min then min = pt[2] end
		sum = sum + pt[2]
	end
	return { min = min, avg = sum / #h, last = h[#h][2], n = #h, first = h[1][1] }
end

-- Alertas: H.db.priceAlerts[itemID] = { max = cobre, n = nombre, hit = precio ya avisado }
local function Alerts()
	H.db.priceAlerts = H.db.priceAlerts or {}
	return H.db.priceAlerts
end

function AH.Alert(itemID) return Alerts()[tostring(itemID)] end

function AH.SetAlert(itemID, maxCopper, name)
	local a = Alerts()
	if not maxCopper then a[tostring(itemID)] = nil return end
	a[tostring(itemID)] = { max = maxCopper, n = name }
	H.Print(L("Te aviso cuando alguien del gremio vea %s a %s o menos."), name or ("#" .. itemID), AH.Money(maxCopper))
end

function AH.AlertList()
	local out = {}
	for key, a in pairs(Alerts()) do out[#out + 1] = { id = tonumber(key), max = a.max, n = a.n, hit = a.hit } end
	table.sort(out, function(x, y) return (x.n or "") < (y.n or "") end)
	return out
end

local function CheckAlerts()
	for key, a in pairs(Alerts()) do
		local p = AH.Price(key)
		if p and a.max and p.p <= a.max then
			if a.hit ~= p.p then
				a.hit = p.p
				H.Print(L("|cff40ff40Alerta de precio:|r %s a %s (tu límite: %s), visto por %s."),
					p.n or a.n or ("#" .. key), AH.Money(p.p), AH.Money(a.max), H.Short(p.by or "?"))
				if PlaySound then pcall(PlaySound, SOUNDKIT and SOUNDKIT.AUCTION_WINDOW_OPEN or 5274) end
			end
		elseif a.hit then
			a.hit = nil
		end
	end
end

local pricePending, priceAll = {}, false
local onPrices = H.Debounce(3, function()
	local only = not priceAll and pricePending or nil
	pricePending, priceAll = {}, false
	RecordHistory(only); CheckAlerts()
end)
H:On("GH_DATA_CHANGED", function(coll, key, keys)
	if coll ~= "ah" and coll then return end
	if key then pricePending[key] = true
	elseif keys then for k in pairs(keys) do pricePending[k] = true end
	else priceAll = true end
	onPrices()
end)
-- Limpieza del historial de precios: lo de más de 60 días se borra aunque el objeto ya no
-- aparezca en la subasta (antes quedaba para siempre).
local function PruneHistory()
	local hist = H.G().ahHist
	if not hist then return end
	local cutoff = H.Now() - HIST_DAYS * 86400
	for key, h in pairs(hist) do
		if type(h) ~= "table" then hist[key] = nil
		else
			local keep = {}
			for _, pt in ipairs(h) do if type(pt) == "table" and (pt[1] or 0) >= cutoff then keep[#keep + 1] = pt end end
			if #keep == 0 then hist[key] = nil elseif #keep < #h then hist[key] = keep end
		end
	end
end
H:On("GH_READY", function() C_Timer.After(30, function() PruneHistory(); RecordHistory(); CheckAlerts() end) end)

-------------------------------------------------------------------------------
-- Rentabilidad de recetas: precio de venta del objeto - costo de materiales.
-------------------------------------------------------------------------------
-- Devuelve ganancia, venta, costo, incompleto (nil si falta el precio de venta o el costo).
-- Guardada por receta: Artesanos la pide por cada receta y por cada fila dibujada. Se vacía
-- cuando cambian precios o materiales.
local profitCache = {}
function AH.Profit(recipeID)
	if not recipeID or recipeID <= 0 then return nil end
	local c = profitCache[recipeID]
	if c == nil then
		c = false
		local sell = AH.Price(recipeID)
		local cost, partial = H.Shop and H.Shop.RecipeCost(recipeID)
		if sell and cost and cost > 0 then
			-- la subasta se queda con el 5% de la venta
			local net = math.floor(sell.p * 0.95)
			c = { net - cost, sell.p, cost, partial }
		end
		profitCache[recipeID] = c
	end
	if not c then return nil end
	return c[1], c[2], c[3], c[4]
end
H:On("GH_DATA_CHANGED", function(coll) if coll == "ah" or coll == "mats" or not coll then wipe(profitCache) end end)

-- Precio con signo para ganancias.
function AH.SignedMoney(c)
	if c < 0 then return "|cffff4040-|r" .. AH.Money(-c) end
	return "|cff40ff40+|r" .. AH.Money(c)
end
