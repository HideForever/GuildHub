-- GuildHub :: buscador de objetos
-- El juego no deja buscar objetos por nombre, así que se busca en una base propia (equipo de
-- mazmorras, bandas, conjuntos, JcJ y reputaciones) más todo lo que GuildHub ya vio: subasta,
-- historial de botín, listas BiS, tu equipo y tus bolsas. Se escribe parte del nombre (las
-- palabras en cualquier orden, sin importar tildes ni mayúsculas) y aparecen sugerencias;
-- también vale el número del objeto, un enlace o Shift+clic.
local _, H = ...
local L = H.L
local Plain = H.Plain
local UI = H.UI

local ROWS = 12
local static          -- base fija, se arma la primera vez que se busca
local extra, extraAt = nil, 0

-- minúsculas, sin tildes ni signos: "Señal de Eldre'Thalas" -> "senal de eldrethalas"
local ACC = { ["á"]="a", ["é"]="e", ["í"]="i", ["ó"]="o", ["ú"]="u", ["ü"]="u", ["ñ"]="n",
	["Á"]="a", ["É"]="e", ["Í"]="i", ["Ó"]="o", ["Ú"]="u", ["Ü"]="u", ["Ñ"]="n",
	["à"]="a", ["è"]="e", ["ì"]="i", ["ò"]="o", ["ù"]="u", ["â"]="a", ["ê"]="e", ["î"]="i", ["ô"]="o", ["û"]="u",
	["ä"]="a", ["ë"]="e", ["ï"]="i", ["ö"]="o", ["ç"]="c", ["ß"]="ss" }
local function Norm(s)
	s = (s or ""):gsub("[\195][\128-\191]", ACC):lower()
	s = s:gsub("['`´’%-]", ""):gsub("[^%w%s]", " "):gsub("%s+", " ")
	return H.Trim(s)
end
H.ItemNorm = Norm

local function LocalName(id)
	return C_Item.GetItemNameByID and Plain(C_Item.GetItemNameByID(id))
end

local function Static()
	if static then return static end
	static = { list = {}, byId = {} }
	for id, n in (H.ItemNames or ""):gmatch("(%d+)\t([^\n]+)") do
		id = tonumber(id)
		if not static.byId[id] then
			local it = { id = id, n = n, ln = Norm(n) }
			static.byId[id] = it
			static.list[#static.list + 1] = it
		end
	end
	H.ItemNames = nil -- ya no hace falta el texto
	return static
end

local function Add(seen, list, id, name)
	id = tonumber(id)
	if not id or id <= 0 or seen[id] then return end
	local s = Static().byId[id]
	if s and (not name or name == s.n) then return end -- ya está en la base
	name = name or LocalName(id)
	if not name or name == "" then
		if C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
		return
	end
	seen[id] = true
	list[#list + 1] = { id = id, n = name, ln = Norm(name) }
end

-- Lo que GuildHub vio y no está en la base fija (se rehace como mucho cada 2 minutos).
local function Extra(force)
	if extra and not force and GetTime() - extraAt < 120 then return extra end
	local seen, list = {}, {}
	local g = H.G()
	for key, it in pairs(g.ah or {}) do
		if type(it) == "table" then Add(seen, list, tostring(key):match("^(%d+)"), it.n) end
	end
	for _, r in pairs(g.loot or {}) do
		if type(r) == "table" and not r.del and r.iid then Add(seen, list, r.iid, type(r.item) == "string" and r.item:match("%[(.-)%]") or nil) end
	end
	for _, b in pairs(g.bis or {}) do
		if type(b) == "table" and type(b.items) == "table" then
			for _, e in ipairs(b.items) do Add(seen, list, e.id, e.n) end
		end
	end
	if H.BossGuide and H.BossGuide.AllItems then
		for _, id in ipairs(H.BossGuide.AllItems()) do Add(seen, list, id) end
	end
	for slot = 1, 19 do
		local link = Plain(GetInventoryItemLink("player", slot))
		if link then Add(seen, list, link:match("item:(%d+)"), link:match("%[(.-)%]")) end
	end
	if C_Container and C_Container.GetContainerNumSlots then
		for bag = 0, 4 do
			for s = 1, (Plain(C_Container.GetContainerNumSlots(bag)) or 0) do
				local link = Plain(C_Container.GetContainerItemLink(bag, s))
				if link then Add(seen, list, link:match("item:(%d+)"), link:match("%[(.-)%]")) end
			end
		end
	end
	extra, extraAt = list, GetTime()
	return list
end

-- Clientes en otro idioma: los nombres de la base están en inglés, así que de a poco se piden
-- al juego los nombres traducidos para poder buscar también por ellos.
local warmed, warmIdx = false, 0
local function Warm()
	if warmed then return end
	warmed = true
	local loc = GetLocale and GetLocale() or "enUS"
	if loc == "enUS" or loc == "enGB" or not C_Item.RequestLoadItemDataByID then return end
	local list = Static().list
	H.Ticker(0.5, function(t)
		if InCombatLockdown() then return end
		for _ = 1, 25 do
			warmIdx = warmIdx + 1
			local it = list[warmIdx]
			if not it then t:Cancel() return end
			if not LocalName(it.id) then pcall(C_Item.RequestLoadItemDataByID, it.id) end
		end
	end)
end

local function EquipLoc(id)
	if not C_Item.GetItemInfoInstant then return nil end
	local _, _, _, loc = C_Item.GetItemInfoInstant(id)
	return loc
end
local NOT_GEAR = { [""] = true, INVTYPE_NON_EQUIP_IGNORE = true, INVTYPE_BAG = true, INVTYPE_QUIVER = true,
	INVTYPE_TABARD = true, INVTYPE_BODY = true, INVTYPE_AMMO = true }
local function IsGear(id)
	local loc = EquipLoc(id)
	return loc == nil or not NOT_GEAR[loc] -- si el juego no lo conoce todavía, no esconderlo
end
H.ItemIsGear = IsGear

-- Puntaje de un nombre normalizado contra las palabras buscadas (nil = no coincide).
local function Score(ln, q, words)
	local p = ln:find(q, 1, true)
	if p == 1 then return 0 end
	if p and ln:sub(p - 1, p - 1) == " " then return 1 end
	for _, w in ipairs(words) do
		if not ln:find(w, 1, true) then return nil end
	end
	if p then return 2 end
	-- todas las palabras, en cualquier orden: mejor si alguna arranca una palabra
	if (" " .. ln):find(" " .. words[1], 1, true) then return 3 end
	return 4
end

-- Busca por nombre (o número). opts.gear: sólo equipo. Devuelve hasta max resultados.
function H.FindItems(text, max, opts)
	max = max or ROWS
	local out = {}
	local raw = H.Trim(text or "")
	if raw == "" then return out end
	local id = tonumber(raw:match("item:(%d+)") or raw:match("^#?(%d+)$"))
	if id then
		local s = Static().byId[id]
		local n = LocalName(id) or (s and s.n)
		if not n and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
		out[1] = { id = id, n = n or ("#" .. id) }
		return out
	end
	local q = Norm(raw)
	if #q < 2 then return out end
	local words = {}
	for w in q:gmatch("%S+") do words[#words + 1] = w end
	local hits, seen = {}, {}
	local function Try(it, ln)
		if seen[it.id] then return end
		local sc = Score(ln, q, words)
		if not sc then return end
		if opts and opts.gear and not IsGear(it.id) then return end
		seen[it.id] = true
		hits[#hits + 1] = { it = it, sc = sc }
	end
	local loc = GetLocale and GetLocale() or "enUS"
	local translated = loc ~= "enUS" and loc ~= "enGB"
	for _, it in ipairs(Static().list) do
		if translated then
			local n = LocalName(it.id)
			if n then
				it.lnLoc = it.lnLoc or Norm(n)
				Try(it, it.lnLoc)
			end
		end
		Try(it, it.ln)
	end
	for _, it in ipairs(Extra()) do Try(it, it.ln) end
	table.sort(hits, function(a, b)
		if a.sc ~= b.sc then return a.sc < b.sc end
		if #a.it.ln ~= #b.it.ln then return #a.it.ln < #b.it.ln end
		return a.it.ln < b.it.ln
	end)
	out.total = #hits
	for i = 1, math.min(max, #hits) do
		local it = hits[i].it
		out[i] = { id = it.id, n = LocalName(it.id) or it.n }
	end
	return out
end

-- Compatibilidad: índice plano (base + vistos).
function H.ItemIndex(force)
	local list = {}
	for _, it in ipairs(Static().list) do list[#list + 1] = it end
	for _, it in ipairs(Extra(force)) do list[#list + 1] = it end
	return list
end

-- Ventana de sugerencias (una sola, compartida por todos los campos)
local popup
local function Popup()
	if popup then return popup end
	local p = CreateFrame("Frame", "GuildHubItemSuggest", UIParent, "BackdropTemplate")
	p:SetFrameStrata("TOOLTIP")
	p:SetClampedToScreen(true)
	UI.Backdrop(p, 0.97)
	p.rows = {}
	for i = 1, ROWS do
		local r = CreateFrame("Button", nil, p)
		r:SetHeight(20)
		r:SetPoint("TOPLEFT", 4, -4 - (i - 1) * 20); r:SetPoint("RIGHT", -4, 0)
		r.hl = r:CreateTexture(nil, "HIGHLIGHT"); r.hl:SetAllPoints(); r.hl:SetColorTexture(1, 1, 1, 0.08)
		r.sel = r:CreateTexture(nil, "BACKGROUND"); r.sel:SetAllPoints(); r.sel:SetColorTexture(1, 0.82, 0, 0.15); r.sel:Hide()
		r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(16, 16); r.icon:SetPoint("LEFT", 2, 0)
		r.slot = UI.Text(r, "GameFontDisableSmall", "", "RIGHT"); r.slot:SetPoint("RIGHT", -4, 0); r.slot:SetWidth(90)
		r.text = UI.Text(r, "GameFontHighlightSmall"); r.text:SetPoint("LEFT", 22, 0); r.text:SetPoint("RIGHT", r.slot, "LEFT", -4, 0); r.text:SetWordWrap(false)
		r:SetScript("OnEnter", function(self)
			if not self.item then return end
			GameTooltip:SetOwner(p, "ANCHOR_RIGHT")
			pcall(GameTooltip.SetItemByID, GameTooltip, self.item.id)
			GameTooltip:Show()
		end)
		r:SetScript("OnLeave", function() GameTooltip:Hide() end)
		r:SetScript("OnClick", function(self) if p.owner and self.item then p.owner:Pick(self.item) end end)
		p.rows[i] = r
	end
	p.foot = UI.Text(p, "GameFontDisableSmall", "", "LEFT")
	p.foot:SetPoint("BOTTOMLEFT", 8, 6); p.foot:SetPoint("RIGHT", -8, 0); p.foot:SetWordWrap(false)
	-- llegan nombres e íconos que faltaban: redibujar
	p:RegisterEvent("GET_ITEM_INFO_RECEIVED")
	p:SetScript("OnEvent", function(self) if self:IsShown() and self.owner then self.redraw() end end)
	p.redraw = H.Debounce(0.3, function() if p:IsShown() and p.owner then p.owner:Refresh() end end)
	p:Hide()
	popup = p
	return p
end

local function Paint(p, res, selIdx)
	for i, r in ipairs(p.rows) do
		local it = res[i]
		r.item = it
		if it then
			local icon = C_Item.GetItemIconByID and C_Item.GetItemIconByID(it.id)
			r.icon:SetTexture(icon or "Interface\\Icons\\INV_Misc_QuestionMark")
			local q = C_Item.GetItemQualityByID and Plain(C_Item.GetItemQualityByID(it.id))
			local c = q and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
			r.text:SetText((c and c.hex or "|cffffffff") .. it.n .. "|r")
			local loc = EquipLoc(it.id)
			r.slot:SetText(loc and loc ~= "" and _G[loc] or "")
			r.sel:SetShown(i == selIdx)
			r:Show()
		else r:Hide() end
	end
end

-- Campo con sugerencias. onPick(id, name) al elegir. opts.gear: sólo equipo.
function UI.ItemSearch(parent, w, onPick, placeholder, opts)
	local box = UI.Edit(parent, w, 22, { max = 200, search = true })
	local e = box.edit
	if e.SetAltArrowKeyMode then e:SetAltArrowKeyMode(false) end
	local ph = UI.Text(box, "GameFontDisableSmall", placeholder or L("Buscar objeto (nombre, número o Shift+clic)"))
	ph:SetPoint("LEFT", 8, 0); ph:SetPoint("RIGHT", -6, 0); ph:SetWordWrap(false)
	box.results, box.sel = {}, 1
	function box:Pick(item)
		local p = Popup()
		p:Hide()
		e:SetText("")
		e:ClearFocus()
		if onPick then onPick(item.id, item.n) end
	end
	function box:Refresh()
		local p = Popup()
		local text = e:GetText()
		local res = H.FindItems(text, ROWS, opts)
		box.results = res
		if box.sel > #res then box.sel = 1 end
		if not e:HasFocus() or H.Trim(text) == "" then p:Hide() return end
		p.owner = box
		p:ClearAllPoints()
		p:SetPoint("TOPLEFT", box, "BOTTOMLEFT", 0, -2)
		p:SetWidth(math.max(w, 340))
		Paint(p, res, box.sel)
		local total = res.total or #res
		if #res == 0 then
			p.foot:SetText(#Norm(text) < 2 and L("Escribí al menos 2 letras") or L("Sin resultados · probá con otra palabra, el número del objeto o Shift+clic"))
		elseif total > #res then
			p.foot:SetText((L("%d resultados · seguí escribiendo para achicar · flechas y Enter para elegir")):format(total))
		else
			p.foot:SetText(L("Flechas y Enter para elegir · Esc para cerrar"))
		end
		p:SetHeight(8 + #res * 20 + 20)
		p:Show()
	end
	local soon = H.Debounce(0.12, function() box.sel = 1; box:Refresh() end)
	e:HookScript("OnTextChanged", function(self, user)
		ph:SetShown(self:GetText() == "")
		local t = self:GetText()
		-- enlace pegado o Shift+clic: se elige al toque
		local id = t:match("|Hitem:(%d+)")
		if id then box:Pick({ id = tonumber(id), n = t:match("%[(.-)%]") or ("#" .. id) }) return end
		soon()
	end)
	e:HookScript("OnEditFocusGained", function() Warm(); if e:GetText() ~= "" then box:Refresh() end end)
	e:SetScript("OnEnterPressed", function(self)
		local it = box.results[box.sel] or box.results[1]
		if it then box:Pick(it) else self:ClearFocus() end
	end)
	local function Move(d)
		local n = #box.results
		if n == 0 then return end
		box.sel = ((box.sel - 1 + d) % n) + 1
		Paint(Popup(), box.results, box.sel)
	end
	e:HookScript("OnArrowPressed", function(_, key)
		if key == "DOWN" then Move(1) elseif key == "UP" then Move(-1) end
	end)
	e:SetScript("OnTabPressed", function() Move(IsShiftKeyDown() and -1 or 1) end)
	e:HookScript("OnEditFocusLost", function() C_Timer.After(0.2, function() if popup and popup.owner == box and not e:HasFocus() then popup:Hide() end end) end)
	e:HookScript("OnEscapePressed", function() if popup then popup:Hide() end end)
	-- Shift+clic en un objeto mientras el campo tiene el foco
	local function PutLink(link)
		if type(link) == "string" and e:HasFocus() and link:find("|Hitem:") then e:SetText(link) end
	end
	if hooksecurefunc then
		if ChatEdit_InsertLink then hooksecurefunc("ChatEdit_InsertLink", PutLink) end
		if ChatFrameUtil and ChatFrameUtil.InsertLink then hooksecurefunc(ChatFrameUtil, "InsertLink", PutLink) end
	end
	return box
end
