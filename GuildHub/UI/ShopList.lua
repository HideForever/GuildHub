-- GuildHub :: Lista de compras (personal, no se comparte)
-- Materiales u objetos que se quieren comprar: cuánto hace falta, cuánto se tiene (bolsas
-- y banco), cuánto falta y el costo estimado con los precios de subasta del gremio.
-- Se agregan desde Artesanos (los materiales de una receta) o desde la Subasta.
local _, H = ...
local L = H.L
local UI = H.UI
local Plain = H.Plain
local Shop = {}
H.Shop = Shop

local function DB()
	H.db.shop = H.db.shop or {}
	return H.db.shop
end

local win

local function Have(id)
	local n = H.ItemCount(id, true)
	return tonumber(n) or 0
end

local function ItemName(id)
	local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
	local name, _, q = getInfo(id)
	if not name then
		if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
		local p = H.AH.Price(id)
		return p and p.n or ("#" .. id), 1
	end
	return Plain(name), Plain(q) or 1
end

function Shop.Add(id, n, silent)
	id = tonumber(id)
	if not id or id <= 0 then return end
	local db = DB()
	db[id] = (db[id] or 0) + (n or 1)
	if not silent then H.Print(L("Agregado a la lista de compras: %s x%d."), ItemName(id), n or 1) end
	if win and win:IsShown() then win:Update() end
end

-- Suma los materiales de una receta, "veces" veces.
function Shop.AddRecipe(recipeID, times)
	local mats = H.Char.Mats(recipeID)
	if not mats then
		H.Print(L("Todavía nadie del gremio compartió los materiales de esta receta (se guardan al abrir la ventana de la profesión)."))
		return
	end
	times = times or 1
	for _, m in ipairs(mats) do Shop.Add(m.id, m.n * times, true) end
	H.Print(L("Materiales agregados a la lista de compras (x%d)."), times)
	Shop.Show(true)
end

-- Costo estimado de los materiales de una receta (o nil si falta algún precio).
function Shop.RecipeCost(recipeID)
	local mats = H.Char.Mats(recipeID)
	if not mats then return nil end
	local total, missing = 0, false
	for _, m in ipairs(mats) do
		local p = H.AH.Price(m.id)
		if p then total = total + p.p * m.n else missing = true end
	end
	return total, missing
end

local function Rows()
	local out = {}
	for id, need in pairs(DB()) do
		local name, q = ItemName(id)
		local have = Have(id)
		local price = H.AH.Price(id)
		local miss = math.max(0, need - have)
		out[#out + 1] = { id = id, name = name, q = q, need = need, have = have, miss = miss,
			price = price and price.p, cost = price and price.p * miss }
	end
	table.sort(out, function(a, b)
		if (a.miss > 0) ~= (b.miss > 0) then return a.miss > 0 end
		return a.name < b.name
	end)
	return out
end

local function Build()
	local f = UI.Window("GuildHubShopList", L("Lista de compras"), 520, 380)
	f.icon:SetTexture("Interface\\Icons\\INV_Misc_Bag_10")
	f:SetPoint("CENTER", 260, 0)
	local heads = { { L("Objeto"), 8 }, { L("Necesito"), 250 }, { L("Tengo"), 310 }, { L("Falta"), 362 }, { L("Costo"), 420 } }
	for _, h in ipairs(heads) do
		local t = UI.Text(f, "GameFontNormalSmall", h[1]); t:SetPoint("TOPLEFT", h[2], -38)
	end
	f.list = UI.List(f, 24, function(row)
		row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
		row.icon = row:CreateTexture(nil, "ARTWORK"); row.icon:SetSize(20, 20); row.icon:SetPoint("LEFT", 2, 0)
		row.name = UI.Text(row, "GameFontHighlightSmall"); row.name:SetPoint("LEFT", 26, 0); row.name:SetWidth(210); row.name:SetWordWrap(false)
		row.need = UI.Text(row, "GameFontHighlightSmall", nil, "CENTER"); row.need:SetPoint("LEFT", 236, 0); row.need:SetWidth(50)
		row.have = UI.Text(row, "GameFontHighlightSmall", nil, "CENTER"); row.have:SetPoint("LEFT", 294, 0); row.have:SetWidth(50)
		row.miss = UI.Text(row, "GameFontHighlightSmall", nil, "CENTER"); row.miss:SetPoint("LEFT", 346, 0); row.miss:SetWidth(50)
		row.cost = UI.Text(row, "GameFontHighlightSmall", nil, "RIGHT"); row.cost:SetPoint("RIGHT", -4, 0); row.cost:SetWidth(100)
		row:SetScript("OnEnter", function(self)
			if not self.item then return end
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			pcall(GameTooltip.SetItemByID, GameTooltip, self.item.id)
			GameTooltip:AddLine(" ")
			GameTooltip:AddLine(L("Clic: buscar en la subasta abierta · Clic derecho: cambiar o quitar"), 0.5, 0.8, 1)
			GameTooltip:Show()
		end)
		row:SetScript("OnLeave", function() GameTooltip:Hide() end)
		row:SetScript("OnClick", function(self, button)
			local it = self.item
			if not it then return end
			if button == "RightButton" then
				UI.ContextMenu({
					{ text = it.name, title = true },
					{ text = L("+1"), fn = function() Shop.Add(it.id, 1, true) end },
					{ text = L("+5"), fn = function() Shop.Add(it.id, 5, true) end },
					{ text = L("-1"), fn = function()
						local db = DB(); db[it.id] = (db[it.id] or 1) - 1
						if db[it.id] <= 0 then db[it.id] = nil end
						f:Update()
					end },
					{ text = L("Quitar de la lista"), fn = function() DB()[it.id] = nil; f:Update() end },
				})
				return
			end
			if not H.AH.SearchInGame(it.name) then H.Print(L("Abrí la casa de subastas para buscar este objeto.")) end
		end)
	end, function(row, it)
		row.icon:SetTexture(H.Char.ItemIcon(it.id))
		local color = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[it.q]
		row.name:SetText(color and (color.hex .. it.name .. "|r") or it.name)
		row.need:SetText(it.need)
		row.have:SetText(it.have >= it.need and ("|cff40ff40" .. it.have .. "|r") or it.have)
		row.miss:SetText(it.miss > 0 and ("|cffff8040" .. it.miss .. "|r") or "|cff40ff400|r")
		row.cost:SetText(it.miss == 0 and "" or (it.cost and H.AH.Money(it.cost) or L("|cff888888sin precio|r")))
	end)
	f.list:SetPoint("TOPLEFT", 6, -54); f.list:SetPoint("BOTTOMRIGHT", -6, 36)
	f.total = UI.Text(f, "GameFontHighlight"); f.total:SetPoint("BOTTOMLEFT", 10, 12)
	f.clear = UI.Button(f, L("Vaciar"), 70, 22, function()
		UI.Confirm(L("¿Vaciar la lista de compras?"), function() wipe(DB()); f:Update() end)
	end)
	f.clear:SetPoint("BOTTOMRIGHT", -10, 8)
	f.empty = UI.Text(f, "GameFontDisable", L("La lista está vacía. Agregá materiales desde Artesanos (clic derecho en una receta) o desde la Subasta."), "CENTER")
	f.empty:SetPoint("CENTER"); f.empty:SetWidth(420)
	function f:Update()
		local rows = Rows()
		self.list:SetItems(rows)
		self.empty:SetShown(#rows == 0)
		local total, unknown = 0, 0
		for _, r in ipairs(rows) do
			if r.miss > 0 then if r.cost then total = total + r.cost else unknown = unknown + 1 end end
		end
		self.total:SetText(L("Costo estimado de lo que falta: ") .. H.AH.Money(total)
			.. (unknown > 0 and ("  |cff888888" .. (L("(%d sin precio)")):format(unknown) .. "|r") or ""))
	end
	local deb = H.Debounce(0.5, function() if f:IsShown() then f:Update() end end)
	f:SetScript("OnEvent", deb)
	f:SetScript("OnShow", function(self)
		self:RegisterEvent("BAG_UPDATE_DELAYED"); self:RegisterEvent("GET_ITEM_INFO_RECEIVED")
		self:Update()
	end)
	f:SetScript("OnHide", function(self) self:UnregisterAllEvents() end)
	return f
end

function Shop.Show(show)
	win = win or Build()
	if show == nil then show = not win:IsShown() end
	win:SetShown(show)
	if show then win:Raise(); win:Update() end
end
