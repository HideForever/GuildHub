-- GuildHub :: pedidos de fabricación (tablón)
-- Cualquiera pide algo ("2 x Frasco de los Titanes, pongo los materiales, propina 5g"); los que
-- saben fabricarlo lo ven y uno lo toma. Estados: abierto -> tomado -> hecho (o cancelado).
-- Colección "orders" (la edita cualquier miembro del gremio).
local _, H = ...
local L = H.L
local UI = H.UI
local Char = H.Char

local O = {}
H.Orders = O

local STATE = { open = "|cff40ff40Abierto|r", taken = "|cffffd100Tomado|r", done = "|cff888888Hecho|r", cancel = "|cff888888Cancelado|r" }
local view = { filter = "all", sel = nil }
local win

local function CanCraft(iid, name)
	local list = iid and Char.Crafters(iid)
	name = name or H.Me()
	for _, n in ipairs(list or {}) do if n == name then return true end end
	return false
end
O.CanCraft = CanCraft

local function ItemName(iid)
	return (iid and Char.ItemName(iid)) or ("#" .. tostring(iid))
end

function O.List()
	local list = H.Live("orders")
	local ord = { open = 1, taken = 2, done = 3, cancel = 4 }
	table.sort(list, function(a, b)
		if a.st ~= b.st then return (ord[a.st] or 9) < (ord[b.st] or 9) end
		return (a.created or a.ts or 0) > (b.created or b.ts or 0)
	end)
	return list
end

local function Save(key, o, changes)
	local copy = H.CopyTable(o)
	copy._key = nil
	for k, v in pairs(changes) do copy[k] = v end
	if changes.taker == false then copy.taker = nil end
	H.Sync:Publish("orders", key, copy)
end

function O.New(iid, n, mats, tip, note)
	if not iid then return end
	H.Sync:Publish("orders", H.NewID(), { iid = iid, n = n or 1, mats = mats or nil, tip = tip ~= "" and tip or nil, note = note ~= "" and note or nil,
		who = H.Me(), st = "open", created = H.Now() })
	H.Print(L("Pedido publicado: %d x %s."), n or 1, ItemName(iid))
end

-- Busca un objeto por enlace, número o nombre (entre las recetas conocidas del gremio).
local function ResolveItem(text)
	text = H.Trim(text or "")
	if text == "" then return nil end
	local id = tonumber(text:match("item:(%d+)")) or tonumber(text:match("enchant:(%d+)") and -tonumber(text:match("enchant:(%d+)"))) or tonumber(text)
	if id then return id end
	local low = text:lower()
	local best
	for iid in pairs(Char.Index().byItem) do
		local n = Char.ItemName(iid)
		if n then
			local nl = n:lower()
			if nl == low then return iid end
			if not best and nl:find(low, 1, true) then best = iid end
		end
	end
	return best
end

-------------------------------------------------------------------------------
-- Avisos: pedido nuevo que podés hacer; tu pedido tomado o hecho.
-------------------------------------------------------------------------------
local known = {}   -- [key] = estado visto
local primed = false
local function Notify()
	if not IsInGuild() or not H.rosterReady then return end
	local me = H.Me()
	for _, o in ipairs(H.Live("orders")) do
		local prev = known[o._key]
		if primed and prev ~= o.st then
			if not prev and o.st == "open" and o.who ~= me and CanCraft(o.iid) then
				H.Print(L("Nuevo pedido de %s: %d x %s. Lo podés fabricar: /gh pedidos"), H.Short(o.who or "?"), o.n or 1, ItemName(o.iid))
			elseif o.who == me and o.st == "taken" and o.taker ~= me then
				H.Print(L("%s tomó tu pedido de %s."), H.Short(o.taker or "?"), ItemName(o.iid))
			elseif o.who == me and o.st == "done" and o.taker ~= me then
				H.Print(L("Tu pedido de %s está hecho (%s)."), ItemName(o.iid), H.Short(o.taker or "?"))
			end
		end
		known[o._key] = o.st
	end
	primed = true
end
local QueueNotify = H.Debounce(2, Notify)
H:On("GH_DATA_CHANGED", function(coll) if coll == "orders" or not coll then QueueNotify() end end)
H:On("GH_READY", function() C_Timer.After(20, Notify) end)

-------------------------------------------------------------------------------
-- Ventana
-------------------------------------------------------------------------------
local FILTERS = { { value = "all", text = "Todos" }, { value = "can", text = "Los que puedo hacer" }, { value = "mine", text = "Mis pedidos" }, { value = "taken", text = "Los que tomé" } }

local function Build()
	local w = UI.Window("GuildHubOrders", L("Pedidos de fabricación"), 820, 500)
	w.icon:SetTexture("Interface\\Icons\\Trade_BlackSmithing")
	w.filter = UI.Dropdown(w, 180, function() return FILTERS end, function() return view.filter end, function(v) view.filter = v; w:Update() end)
	w.filter:SetPoint("TOPLEFT", 10, -36)
	w.openOnly = UI.Check(w, L("Sólo abiertos y tomados"), function() return view.open ~= false end, function(v) view.open = v; w:Update() end)
	w.openOnly:SetPoint("LEFT", w.filter, "RIGHT", 12, 0)

	local lp = UI.Panel(w)
	lp:SetPoint("TOPLEFT", 8, -66); lp:SetPoint("BOTTOMRIGHT", -8, 128)
	local hx = { { L("Objeto"), 8 }, { L("Pidió"), 290 }, { L("Estado"), 400 }, { L("Detalle"), 520 } }
	for _, h in ipairs(hx) do local t = UI.Text(lp, "GameFontNormalSmall", h[1]); t:SetPoint("TOPLEFT", h[2], -4) end
	w.list = UI.List(lp, 22, function(row)
		row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
		row.icon = row:CreateTexture(nil, "ARTWORK"); row.icon:SetSize(18, 18); row.icon:SetPoint("LEFT", 4, 0)
		row.item = UI.Text(row, "GameFontHighlightSmall"); row.item:SetPoint("LEFT", 26, 0); row.item:SetWidth(258); row.item:SetWordWrap(false)
		row.who = UI.Text(row, "GameFontHighlightSmall"); row.who:SetPoint("LEFT", 286, 0); row.who:SetWidth(108); row.who:SetWordWrap(false)
		row.st = UI.Text(row, "GameFontHighlightSmall"); row.st:SetPoint("LEFT", 396, 0); row.st:SetWidth(120); row.st:SetWordWrap(false)
		row.det = UI.Text(row, "GameFontDisableSmall"); row.det:SetPoint("LEFT", 516, 0); row.det:SetPoint("RIGHT", -6, 0); row.det:SetWordWrap(false)
		row:SetScript("OnEnter", function(self)
			local o = self.item
			if not o then return end
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			if (o.iid or 0) > 0 then pcall(GameTooltip.SetItemByID, GameTooltip, o.iid) else pcall(GameTooltip.SetSpellByID, GameTooltip, -(o.iid or 0)) end
			if o.note then GameTooltip:AddLine(o.note, 1, 1, 1, true) end
			local list = Char.Crafters(o.iid)
			if list then
				local names = {}
				for i = 1, math.min(8, #list) do names[i] = H.Short(list[i]) end
				GameTooltip:AddLine(L("Lo fabrican: ") .. table.concat(names, ", "), 0.6, 0.8, 1, true)
			end
			GameTooltip:AddLine(L("Clic: elegir · Clic derecho: más opciones"), 0.5, 0.8, 1)
			GameTooltip:Show()
		end)
		row:SetScript("OnLeave", function() GameTooltip:Hide() end)
		row:SetScript("OnClick", function(self, button)
			local o = self.item
			if not o then return end
			view.sel = o._key
			w:Update()
			if button == "RightButton" then O.Menu(o) end
		end)
	end, function(row, o)
		row.icon:SetTexture(Char.ItemIcon(o.iid or 0))
		local can = CanCraft(o.iid)
		row.item:SetText(((view.sel == o._key) and "|cffffd100" or "") .. ("%d x %s"):format(o.n or 1, ItemName(o.iid)) .. ((view.sel == o._key) and "|r" or "")
			.. (can and " |TInterface\\RAIDFRAME\\ReadyCheck-Ready:12|t" or ""))
		row.who:SetText(H.ColorName(o.who or "?", H.roster[o.who or ""] and H.roster[o.who].class))
		row.st:SetText((L(STATE[o.st] or o.st or "?")) .. (o.taker and (" · " .. H.Short(o.taker)) or ""))
		local det = {}
		if o.mats then det[#det + 1] = L("pone materiales") end
		if o.tip then det[#det + 1] = L("propina: ") .. o.tip end
		if o.note then det[#det + 1] = o.note end
		row.det:SetText(table.concat(det, " · "))
	end)
	w.list:SetPoint("TOPLEFT", 4, -20); w.list:SetPoint("BOTTOMRIGHT", -4, 4)
	w.empty = UI.Text(lp, "GameFontDisable", L("No hay pedidos."), "CENTER"); w.empty:SetPoint("CENTER")

	-- acciones sobre el elegido
	w.take = UI.Button(w, L("Tomar"), 90, 22, function() local o = O.Selected(); if o then Save(o._key, o, { st = "taken", taker = H.Me() }) end end)
	w.take:SetPoint("BOTTOMLEFT", 10, 98)
	w.done = UI.Button(w, L("Marcar hecho"), 110, 22, function() local o = O.Selected(); if o then Save(o._key, o, { st = "done", taker = o.taker or H.Me() }) end end)
	w.done:SetPoint("LEFT", w.take, "RIGHT", 6, 0)
	w.release = UI.Button(w, L("Soltar"), 80, 22, function() local o = O.Selected(); if o then Save(o._key, o, { st = "open", taker = false }) end end,
		L("Lo devuelve a abierto para que lo tome otro."))
	w.release:SetPoint("LEFT", w.done, "RIGHT", 6, 0)
	w.cancel = UI.Button(w, L("Cancelar pedido"), 120, 22, function() local o = O.Selected(); if o then Save(o._key, o, { st = "cancel" }) end end)
	w.cancel:SetPoint("LEFT", w.release, "RIGHT", 6, 0)
	w.whisper = UI.Button(w, L("Susurrar"), 90, 22, function()
		local o = O.Selected()
		if not o then return end
		local target = (o.who == H.Me()) and o.taker or o.who
		if target then H.OpenWhisper(target) end
	end)
	w.whisper:SetPoint("LEFT", w.cancel, "RIGHT", 6, 0)

	-- nuevo pedido
	local np = UI.Panel(w)
	np:SetPoint("BOTTOMLEFT", 8, 8); np:SetPoint("BOTTOMRIGHT", -8, 8); np:SetHeight(82)
	local t = UI.Text(np, "GameFontNormal", L("Nuevo pedido")); t:SetPoint("TOPLEFT", 8, -6)
	local l1 = UI.Text(np, "GameFontDisableSmall", L("Objeto (nombre, número o Shift+clic)")); l1:SetPoint("TOPLEFT", 8, -26)
	w.nItem = UI.Edit(np, 250, 22, { max = 255 }); w.nItem:SetPoint("TOPLEFT", 8, -42)
	local l2 = UI.Text(np, "GameFontDisableSmall", L("Cantidad")); l2:SetPoint("TOPLEFT", 266, -26)
	w.nQty = UI.Edit(np, 50, 22, { max = 3, numeric = true }); w.nQty:SetPoint("TOPLEFT", 266, -42)
	local l3 = UI.Text(np, "GameFontDisableSmall", L("Propina (opcional)")); l3:SetPoint("TOPLEFT", 324, -26)
	w.nTip = UI.Edit(np, 100, 22, { max = 30 }); w.nTip:SetPoint("TOPLEFT", 324, -42)
	local l4 = UI.Text(np, "GameFontDisableSmall", L("Nota (opcional)")); l4:SetPoint("TOPLEFT", 432, -26)
	w.nNote = UI.Edit(np, 200, 22, { max = 120 }); w.nNote:SetPoint("TOPLEFT", 432, -42)
	w.nMats = UI.Check(np, L("Pongo los materiales"), function() return w.mats end, function(v) w.mats = v end)
	w.nMats:SetPoint("TOPLEFT", 642, -26)
	w.nGo = UI.Button(np, L("Pedir"), 80, 22, function()
		local iid = ResolveItem(w.nItem:GetText())
		if not iid then H.Print(L("No encontré ese objeto: probá con Shift+clic o el nombre exacto de una receta del gremio.")) return end
		O.New(iid, math.max(1, tonumber(w.nQty:GetText()) or 1), w.mats, H.Trim(w.nTip:GetText()), H.Trim(w.nNote:GetText()))
		w.nItem:SetText(""); w.nQty:SetText(""); w.nTip:SetText(""); w.nNote:SetText("")
	end)
	w.nGo:SetPoint("TOPLEFT", 642, -46)

	function w:Update()
		local me = H.Me()
		local items = {}
		for _, o in ipairs(O.List()) do
			local f = view.filter
			local ok = (f == "all") or (f == "can" and CanCraft(o.iid)) or (f == "mine" and o.who == me) or (f == "taken" and o.taker == me)
			if ok and view.open ~= false and (o.st == "done" or o.st == "cancel") then ok = false end
			if ok then items[#items + 1] = o end
		end
		self.list:SetItems(items)
		self.empty:SetShown(#items == 0)
		self.filter:Refresh(); self.openOnly:Refresh(); self.nMats:Refresh()
		local o = O.Selected()
		local mine = o and o.who == me
		local editor = H.CanEdit()
		self.take:SetEnabled(o ~= nil and o.st == "open" and not mine)
		self.done:SetEnabled(o ~= nil and (o.st == "taken" or o.st == "open") and (o.taker == me or mine))
		self.release:SetEnabled(o ~= nil and o.st == "taken" and (o.taker == me or mine or editor))
		self.cancel:SetEnabled(o ~= nil and (o.st == "open" or o.st == "taken") and (mine or editor))
		self.whisper:SetEnabled(o ~= nil and ((mine and o.taker) or (not mine and o.who)) and true or false)
	end
	local upd = H.Debounce(0.5, function() if w:IsShown() then w:Update() end end)
	H:On("GH_DATA_CHANGED", function(coll) if w:IsShown() and (not coll or coll == "orders") then upd() end end)
	return w
end

function O.Selected()
	local o = view.sel and H.G().orders[view.sel]
	if o and not o.del then o._key = view.sel; return o end
end

function O.Menu(o)
	local me = H.Me()
	UI.ContextMenu({
		{ text = ("%d x %s"):format(o.n or 1, ItemName(o.iid)), title = true },
		{ text = L("Tomar"), disabled = not (o.st == "open" and o.who ~= me), fn = function() Save(o._key, o, { st = "taken", taker = me }) end },
		{ text = L("Marcar hecho"), disabled = not ((o.st == "taken" or o.st == "open") and (o.taker == me or o.who == me)), fn = function() Save(o._key, o, { st = "done", taker = o.taker or me }) end },
		{ text = L("Susurrar a quien lo pidió"), disabled = o.who == me, fn = function() H.OpenWhisper(o.who) end },
		{ text = L("Materiales a la lista de compras"), disabled = not (H.Char.Mats(o.iid)), fn = function() H.Shop.AddRecipe(o.iid, o.n or 1) end },
	})
end

function O.Show(prefill)
	win = win or Build()
	win:Show()
	if prefill then win.nItem:SetText(Char.ItemName(prefill) or tostring(prefill)); win.nQty:SetText("1") end
	win:Update()
end

-- Contador para el botón de Artesanos: abiertos que puedo fabricar.
function O.OpenForMe()
	local n = 0
	for _, o in ipairs(H.Live("orders")) do
		if o.st == "open" and o.who ~= H.Me() and CanCraft(o.iid) then n = n + 1 end
	end
	return n
end

-- Shift+clic en un objeto con el campo de pedido activo.
if hooksecurefunc and ChatEdit_InsertLink then
	hooksecurefunc("ChatEdit_InsertLink", function(link)
		if win and win:IsShown() and win.nItem.edit:HasFocus() and type(link) == "string" then
			win.nItem:SetText(link)
		end
	end)
end

H.LT(FILTERS); H.LT(STATE)
