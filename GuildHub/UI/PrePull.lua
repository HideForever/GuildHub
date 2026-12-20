-- GuildHub :: Consumibles antes del pull (EXPERIMENTAL)
--
-- Cada personaje arma su lista de consumibles (elixires, frascos, aceites, comida...).
-- La ventana los muestra como íconos: un clic en cada uno lo toma (el juego exige un clic
-- real por cada uso; no se pueden encadenar solos).
-- Si un consumible ya está activo avisa cuánto le queda; se toma igual con un segundo clic.
-- Muestra cuántos faltan y el tiempo estimado para tomarlos.
-- Fuera de combate únicamente (el juego no deja cambiar estos botones en combate).
local _, H = ...
local L = H.L
local UI = H.UI
local Plain = H.Plain
local D = H.Data
local PP = {}
H.PrePull = PP

local ICON = 40   -- tamaño por defecto; se cambia desde el botón de tamaño
local function IconSize() return tonumber(H.db and H.db.prepullIcon) or ICON end
local CONFIRM_SECONDS = 4
local FOOD_SECONDS = 10      -- comer hasta que aparece el beneficio

local win
local confirmAt = {}        -- [itemID] = GetTime() del primer clic sobre algo ya activo

local function Cfg()
	H.db.prepull = H.db.prepull or {}
	local me = H.Me() or "?"
	local c = H.db.prepull[me]
	if not c then c = { items = {} }; H.db.prepull[me] = c end
	return c
end

-------------------------------------------------------------------------------
-- Datos de cada objeto
-------------------------------------------------------------------------------
local function ItemSpell(id)
	local fn = (C_Item and C_Item.GetItemSpell) or GetItemSpell
	if not fn then return nil end
	local ok, name, spellID = pcall(fn, id)
	if not ok then return nil end
	return Plain(name), Plain(spellID)
end

local function CastSeconds(spellID)
	if not spellID then return 0 end
	if C_Spell and C_Spell.GetSpellInfo then
		local ok, info = pcall(C_Spell.GetSpellInfo, spellID)
		if ok and type(info) == "table" then return (Plain(info.castTime) or 0) / 1000 end
	end
	if GetSpellInfo then
		local ok, _, _, _, cast = pcall(GetSpellInfo, spellID)
		if ok then return (Plain(cast) or 0) / 1000 end
	end
	return 0
end

local function ItemName(id)
	local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
	local name = getInfo(id)
	if not name and C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
	return Plain(name)
end

local function Info(id)
	local spellName, spellID = ItemSpell(id)
	local name = ItemName(id)
	local cat = (spellID and D.ConsCat(spellID, spellName)) or D.ConsCat(nil, name) or "other"
	local cast = CastSeconds(spellID)
	if cat == "food" then cast = math.max(cast, FOOD_SECONDS) end
	return { id = id, name = name or ("#" .. id), spell = spellName, spellID = spellID, cat = cat, cast = cast,
		count = H.ItemCount(id) }
end

-- Beneficios propios activos: por hechizo, por nombre y por categoría de consumible.
local function MyAuras()
	local byId, byName, byCat = {}, {}, {}
	if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
		for i = 1, 40 do
			local ok, a = pcall(C_UnitAuras.GetAuraDataByIndex, "player", i, "HELPFUL")
			if not ok or not a then break end
			local id, name, exp = Plain(a.spellId), Plain(a.name), Plain(a.expirationTime) or 0
			if id then byId[id] = exp end
			if name then byName[name] = exp end
			local cat = D.ConsCat(id, name)
			if cat then byCat[cat] = math.max(byCat[cat] or 0, exp) end
		end
	end
	return byId, byName, byCat
end

-- ¿Está activo? Devuelve true y los segundos que le quedan (nil si no vence).
local function Active(it, auras)
	if it.cat == "weapon" and GetWeaponEnchantInfo then
		local has, ms = GetWeaponEnchantInfo()
		if Plain(has) then return true, (Plain(ms) or 0) / 1000 end
		return false
	end
	local byId, byName, byCat = auras[1], auras[2], auras[3]
	local exp = (it.spellID and byId[it.spellID]) or (it.spell and byName[it.spell]) or (it.name and byName[it.name])
	if not exp and it.cat == "food" then exp = byCat.food end
	if not exp then return false end
	if exp == 0 then return true, nil end
	return true, math.max(0, exp - GetTime())
end

local function FmtLeft(s)
	if not s then return L("sin vencimiento") end
	if s >= 60 then return (L("%d min")):format(math.floor(s / 60)) end
	return (L("%d s")):format(math.floor(s))
end

local function UseLines(it)
	-- aceites y piedras: al arma principal
	if it.cat == "weapon" then return "/use item:" .. it.id .. "\n/use 16" end
	-- el resto (jujus incluidos) siempre sobre uno mismo, sin cambiar el objetivo
	return "/use [@player] item:" .. it.id
end

-- Estado actual de la lista: info + activo + restante.
local function State()
	local auras = { MyAuras() }
	local list = {}
	for _, id in ipairs(Cfg().items) do
		local it = Info(id)
		it.active, it.left = Active(it, auras)
		list[#list + 1] = it
	end
	return list
end

-- Lo que falta (sin tener en bolsas no cuenta), en el orden que eligió el jugador.
local function Missing(list)
	local out = {}
	for _, it in ipairs(list) do
		if not it.active and it.count > 0 then out[#out + 1] = it end
	end
	return out
end

-------------------------------------------------------------------------------
-- Tiempo de reutilización global: se aprende usando cada consumible
-------------------------------------------------------------------------------
local GCD_SPELL = 61304   -- hechizo que el juego usa para informar el tiempo global

local function GcdLeft()
	if C_Spell and C_Spell.GetSpellCooldown then
		local ok, info = pcall(C_Spell.GetSpellCooldown, GCD_SPELL)
		if ok and type(info) == "table" then
			local s, d = Plain(info.startTime), Plain(info.duration)
			if s and d then return d, (d > 0) and (s + d - GetTime()) or 0 end
		end
	end
	return nil
end

-- false = sabemos que no usa el tiempo global (jujus, aguardiente...); si no, se asume que sí.
local function OnGcd(it)
	local g = Cfg().gcd
	return not (g and g[it.id] == false)
end

local function GcdSeconds() return Cfg().gcdDur or 1.5 end

local function Estimate(missing)
	local s = 0
	for _, it in ipairs(missing) do
		if OnGcd(it) then s = s + math.max(it.cast, GcdSeconds()) else s = s + it.cast end
	end
	return s
end

-- Al usar un consumible de la lista, anotar si disparó el tiempo global y cuánto dura.
H:On("UNIT_SPELLCAST_SUCCEEDED", function(unit, _, spellID)
	if Plain(unit) ~= "player" or not H.db or not H.db.prepull then return end
	spellID = Plain(spellID)
	if not spellID then return end
	local hit
	for _, id in ipairs(Cfg().items) do
		local _, sid = ItemSpell(id)
		if sid == spellID then hit = id break end
	end
	if not hit then return end
	C_Timer.After(0.05, function()
		local dur, left = GcdLeft()
		if not dur then return end
		local c = Cfg()
		c.gcd = c.gcd or {}
		c.gcd[hit] = left > 0
		if left > 0 and dur > 0.5 and dur < 2 then c.gcdDur = dur end
	end)
end)

-------------------------------------------------------------------------------
-- Ventana
-------------------------------------------------------------------------------
local function UseKeyDown()
	return GetCVarBool and GetCVarBool("ActionButtonUseKeyDown") or false
end

local function ItemTooltip(self)
	local it = self.it
	if not it then return end
	GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
	pcall(GameTooltip.SetItemByID, GameTooltip, it.id)
	GameTooltip:AddLine(" ")
	if it.active then GameTooltip:AddLine((L("Activo: quedan %s")):format(FmtLeft(it.left)), 0.25, 1, 0.25) end
	if it.count > 0 then GameTooltip:AddLine((L("En bolsas: %d")):format(it.count), 1, 1, 1)
	else GameTooltip:AddLine((L("En bolsas: %d")):format(0), 1, 0.3, 0.3) end
	if it.cast > 0 then GameTooltip:AddLine((L("Tarda %.1f s"):format(it.cast)), 0.7, 0.7, 0.7) end
	GameTooltip:AddLine(L("Clic: tomar · Clic derecho: mover o quitar"), 0.5, 0.8, 1)
	GameTooltip:Show()
end

local function IconMenu(it)
	local items = Cfg().items
	local idx
	for i, id in ipairs(items) do if id == it.id then idx = i end end
	if not idx then return end
	UI.ContextMenu({
		{ text = it.name, title = true },
		{ text = L("Mover a la izquierda"), disabled = idx == 1, fn = function() items[idx], items[idx - 1] = items[idx - 1], items[idx]; PP.Rebuild() end },
		{ text = L("Mover a la derecha"), disabled = idx == #items, fn = function() items[idx], items[idx + 1] = items[idx + 1], items[idx]; PP.Rebuild() end },
		{ text = L("Quitar de la lista"), fn = function() table.remove(items, idx); PP.Rebuild() end },
	})
end

-- Ícono común (sin clic seguro): se usa si el juego no deja crear el botón protegido.
-- Muestra igual el consumible, cuántos hay y si está activo; clic derecho: mover o quitar.
local function NewPlainIcon(parent)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(ICON, ICON)
	b:RegisterForClicks("AnyUp")
	b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetAllPoints(); b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	b.count = b:CreateFontString(nil, "OVERLAY", "NumberFontNormal"); b.count:SetPoint("BOTTOMRIGHT", -2, 2)
	b.left = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); b.left:SetPoint("TOP", 0, -2)
	b.glow = b:CreateTexture(nil, "OVERLAY"); b.glow:SetAllPoints(); b.glow:SetColorTexture(0.2, 1, 0.2, 0.18); b.glow:Hide()
	local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); hl:SetColorTexture(1, 1, 1, 0.15)
	b:SetScript("OnEnter", ItemTooltip)
	b:SetScript("OnLeave", function() GameTooltip:Hide() end)
	b:SetScript("OnClick", function(self, button)
		if not self.it then return end
		if button == "RightButton" then IconMenu(self.it) return end
		H.Print(L("Tomalo desde tus bolsas: el juego no dejó crear el botón para usarlo desde acá."))
	end)
	return b
end

local function NewIcon(parent)
	local b = CreateFrame("Button", nil, parent, "SecureActionButtonTemplate")
	b:SetSize(ICON, ICON)
	b:RegisterForClicks("AnyUp", "AnyDown")
	b:SetAttribute("type", "macro")
	b:SetAttribute("type2", "")         -- clic derecho: sólo el menú
	b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetAllPoints(); b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	b.count = b:CreateFontString(nil, "OVERLAY", "NumberFontNormal"); b.count:SetPoint("BOTTOMRIGHT", -2, 2)
	b.left = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); b.left:SetPoint("TOP", 0, -2)
	b.glow = b:CreateTexture(nil, "OVERLAY"); b.glow:SetAllPoints(); b.glow:SetColorTexture(0.2, 1, 0.2, 0.18); b.glow:Hide()
	local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); hl:SetColorTexture(1, 1, 1, 0.15)
	b:SetScript("OnEnter", ItemTooltip)
	b:SetScript("OnLeave", function() GameTooltip:Hide() end)
	-- antes del clic seguro (fuera de combate se puede cambiar qué hace)
	b:SetScript("PreClick", function(self, button, down)
		if InCombatLockdown() or down ~= UseKeyDown() or button ~= "LeftButton" then return end
		local it = self.it
		if not it then self:SetAttribute("macrotext", "") return end
		local cur = State()
		for _, c in ipairs(cur) do if c.id == it.id then it = c end end
		if it.count == 0 then
			self:SetAttribute("macrotext", "")
			H.Print(L("No tenés %s en las bolsas."), it.name)
			return
		end
		if it.active and not (confirmAt[it.id] and GetTime() - confirmAt[it.id] < CONFIRM_SECONDS) then
			confirmAt[it.id] = GetTime()
			self:SetAttribute("macrotext", "")
			H.Print(L("Ya tenés %s activo (quedan %s). Clic de nuevo para tomarlo igual."), it.name, FmtLeft(it.left))
			return
		end
		confirmAt[it.id] = nil
		self:SetAttribute("macrotext", UseLines(it))
	end)
	b:SetScript("PostClick", function(self, button, down)
		if button == "RightButton" and down == UseKeyDown() and self.it then IconMenu(self.it) end
	end)
	return b
end

local function AddFromBags()
	local seen, out = {}, {}
	local have = {}
	for _, id in ipairs(Cfg().items) do have[id] = true end
	local C = C_Container
	for bag = 0, 4 do
		local n = C and C.GetContainerNumSlots and C.GetContainerNumSlots(bag) or 0
		for slot = 1, n do
			local id = C.GetContainerItemID and Plain(C.GetContainerItemID(bag, slot))
			if id and not seen[id] and not have[id] then
				seen[id] = true
				local _, spellID = ItemSpell(id)
				local classID = C_Item and C_Item.GetItemInfoInstant and select(6, C_Item.GetItemInfoInstant(id))
				if spellID and Plain(classID) == 0 then
					local it = Info(id)
					out[#out + 1] = { text = ("|T%s:14|t %s"):format(H.Char.ItemIcon(id), it.name), fn = function()
						table.insert(Cfg().items, id); PP.Rebuild()
					end }
				end
			end
		end
	end
	table.sort(out, function(a, b) return a.text < b.text end)
	if #out == 0 then out[1] = { text = L("No hay consumibles nuevos en tus bolsas."), disabled = true } end
	table.insert(out, 1, { text = L("Agregar desde tus bolsas"), title = true })
	UI.ContextMenu(out)
end

-- Medidas de la ventana: la grilla empieza debajo de la línea de arriba; el ancho mínimo
-- deja ver el título y los botones de la barra.
local GRID_TOP, MIN_W = 62, 200
local function PerRow(width, size) return math.max(1, math.floor((width - 24 + 6) / (size + 6))) end
local function FitWidth(per, size) return math.max(MIN_W, 24 + per * (size + 6) - 6) end

local function Build()
	local f = UI.Window(nil, L("Consumibles antes del pull"), 420, 220)
	f.icon:SetTexture("Interface\\Icons\\INV_Potion_97")
	f:SetPoint("CENTER", 0, 160)
	-- tamaño de los íconos
	f.sizeBtn = UI.IconButton(f.close:GetParent(), "Interface\\Icons\\INV_Misc_Spyglass_02", 16, function()
		local items = { { text = L("Tamaño de los íconos"), title = true } }
		for _, o in ipairs({ { 28, L("Chico") }, { 40, L("Mediano") }, { 52, L("Grande") }, { 64, L("Muy grande") } }) do
			items[#items + 1] = { text = o[2], checked = IconSize() == o[1], fn = function()
				if InCombatLockdown() then return end
				H.db.prepullIcon = o[1]; PP.Rebuild()
			end }
		end
		UI.ContextMenu(items)
	end, L("Tamaño de los íconos"))
	f.sizeBtn:SetPoint("RIGHT", f.close, "LEFT", -6, 0)
	f.title:SetPoint("RIGHT", f.sizeBtn, "LEFT", -6, 0); f.title:SetWordWrap(false)
	f.info = UI.Text(f, "GameFontHighlight"); f.info:SetPoint("TOPLEFT", 12, -40); f.info:SetPoint("RIGHT", -12, 0); f.info:SetWordWrap(false); f.info:SetJustifyH("LEFT")
	f.grid = CreateFrame("Frame", nil, f)
	-- enganchada a la ventana, no al texto: el juego no deja anclar botones protegidos a algo
	-- que dependa de un texto
	f.grid:SetPoint("TOPLEFT", 12, -100); f.grid:SetPoint("TOPRIGHT", -12, -100); f.grid:SetHeight(ICON)
	f.icons = {}
	-- agregar: menú de las bolsas o arrastrar un objeto
	f.add = UI.Button(f, "+", 28, 28, AddFromBags, L("Agregar un consumible: elegilo de tus bolsas o arrastralo hasta acá."))
	f.add:SetScript("OnReceiveDrag", function()
		local kind, id = GetCursorInfo()
		if kind == "item" and id then
			ClearCursor()
			for _, x in ipairs(Cfg().items) do if x == id then return end end
			table.insert(Cfg().items, id); PP.Rebuild()
		end
	end)
	f.add:SetScript("OnMouseUp", function(self)
		if GetCursorInfo() then self:GetScript("OnReceiveDrag")() end
	end)
	f.empty = UI.Text(f, "GameFontDisable", L("La lista está vacía: agregá tus consumibles con el +."), "LEFT")
	f.empty:SetPoint("LEFT", f.add, "RIGHT", 8, 0)

	function f:Update()
		local ok, list = pcall(State)
		if not ok then list = {} end
		-- la grilla no coincide con la lista (cambió o no se llegó a armar): rearmarla, como
		-- mucho cada 2 s; si sigue sin coincidir, avisar con los datos para encontrar la causa
		if #list ~= (self.builtFor or -1) and not InCombatLockdown() then
			if not self.builtAt or GetTime() - self.builtAt > 2 then
				PP.Rebuild()
				return
			elseif not self.mismatchSaid and (self.builtFor or 0) == 0 and #list > 0 then
				self.mismatchSaid = true
				H.Print(L("Consumibles: la lista tiene %d y la ventana armó %d (personaje: %s)."), #list, self.builtFor or 0, tostring(H.Me()))
			end
		end
		local miss = Missing(list)
		local est = Estimate(miss)
		for i, b in ipairs(self.icons) do
			local it = list[i]
			b.it = it
			if it then
				b.icon:SetTexture(H.Char.ItemIcon(it.id))
				b.icon:SetDesaturated(it.count == 0)
				b.count:SetText(it.count)
				b.glow:SetShown(it.active and true or false)
				b.left:SetText(it.active and it.left and FmtLeft(it.left) or "")
			end
		end
		self.empty:SetShown(#Cfg().items == 0)
		if #list == 0 then
			self.info:SetText("")
		elseif #miss == 0 then
			self.info:SetText(L("|cff40ff40Tenés todo listo.|r"))
		else
			self.info:SetText((L("Faltan %d · |cffffd100~%.1f s|r")):format(#miss, est))
		end
	end

	local acc = 0
	f:SetScript("OnUpdate", function(self, e)
		acc = acc + e
		if acc < 0.5 then return end
		acc = 0
		self:Update()
	end)
	f:SetScript("OnEvent", function(self, ev)
		if ev == "PLAYER_REGEN_DISABLED" then
			self:Hide()   -- todavía se puede: el bloqueo de combate empieza después de este evento
			return
		end
		self:Update()
	end)
	f:RegisterEvent("PLAYER_REGEN_DISABLED")
	f:SetScript("OnShow", function(self)
		self:RegisterEvent("UNIT_AURA"); self:RegisterEvent("BAG_UPDATE_DELAYED"); self:RegisterEvent("GET_ITEM_INFO_RECEIVED")
		self:Update()
	end)
	f:SetScript("OnHide", function(self)
		self:UnregisterEvent("UNIT_AURA"); self:UnregisterEvent("BAG_UPDATE_DELAYED"); self:UnregisterEvent("GET_ITEM_INFO_RECEIVED")
	end)
	-- agarre para cambiar el ancho (la altura se ajusta sola a las filas de íconos)
	f.grip = CreateFrame("Button", nil, f)
	f.grip:SetSize(16, 16); f.grip:SetPoint("BOTTOMRIGHT", -3, 3)
	f.grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
	f.grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
	f.grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
	-- arrastrar: los íconos se reacomodan en vivo; al soltar, el ancho queda justo a las columnas
	f.grip:SetScript("OnMouseDown", function(self, button)
		if button ~= "LeftButton" or InCombatLockdown() then return end
		-- fijar la ventana por su esquina de arriba a la izquierda, así crece hacia la derecha
		local l, t = f:GetLeft(), f:GetTop()
		if l and t then f:ClearAllPoints(); f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", l, t) end
		local lastPer
		self:SetScript("OnUpdate", function()
			if InCombatLockdown() then return end
			local x = GetCursorPosition() / f:GetEffectiveScale()
			local left = f:GetLeft()
			if not left then return end
			f:SetWidth(math.max(MIN_W, math.min(1000, x - left + 4)))
			local per = PerRow(f:GetWidth(), IconSize())
			if per ~= lastPer then lastPer = per; PP.Rebuild() end
		end)
	end)
	f.grip:SetScript("OnMouseUp", function(self)
		self:SetScript("OnUpdate", nil)
		if InCombatLockdown() then return end
		local size = IconSize()
		f:SetWidth(FitWidth(PerRow(f:GetWidth(), size), size))
		H.db.prepullW = math.floor(f:GetWidth() + 0.5)
		PP.Rebuild()
	end)
	if H.db.prepullW then f:SetWidth(H.db.prepullW) end
	-- la ventana tiene botones protegidos: no cerrarla en combate
	f.close:SetScript("OnClick", function() if not InCombatLockdown() then f:Hide() end end)
	return f
end

-- Rehace la grilla (sólo fuera de combate: crea y mueve botones protegidos).
local function DoRebuild()
	local items = Cfg().items
	win.builtFor, win.builtAt = #items, GetTime()
	H.db.ppDiag = nil   -- datos de diagnóstico de una versión de prueba
	-- la grilla va debajo de la línea de arriba, enganchada a la ventana
	local top = -GRID_TOP
	win.grid:ClearAllPoints()
	win.grid:SetPoint("TOPLEFT", win, "TOPLEFT", 12, top); win.grid:SetPoint("TOPRIGHT", win, "TOPRIGHT", -12, top)
	-- el «+» primero, para que esté siempre aunque falle algo más abajo
	if not win.add:GetPoint() then win.add:SetPoint("TOPLEFT", win.grid, "TOPLEFT", 4, -4) end
	for i = #win.icons + 1, #items do
		local ok, b = pcall(NewIcon, win.grid)
		if not ok then
			if not win.iconErr then
				win.iconErr = true
				H.Print(L("No se pudieron crear los botones para tomar consumibles (%s). Se muestran igual; tomalos desde tus bolsas."), tostring(b))
			end
			b = NewPlainIcon(win.grid)
		end
		win.icons[i] = b
	end
	local size = IconSize()
	local perRow = PerRow(win:GetWidth(), size)
	for i, b in ipairs(win.icons) do
		b:ClearAllPoints()
		b:SetSize(size, size)
		if i <= #items then
			local r, c = math.floor((i - 1) / perRow), (i - 1) % perRow
			b:SetPoint("TOPLEFT", win.grid, "TOPLEFT", c * (size + 6), -r * (size + 6))
			b:Show()
		else
			b:Hide(); b.it = nil
		end
	end
	-- el «+» ocupa el lugar siguiente al último consumible
	local slot = #items
	local rows = math.floor(slot / perRow) + 1
	local pad = math.floor((size - 28) / 2)
	win.add:ClearAllPoints()
	win.add:SetPoint("TOPLEFT", win.grid, "TOPLEFT", (slot % perRow) * (size + 6) + pad, -(math.floor(slot / perRow) * (size + 6) + pad))
	win.grid:SetHeight(rows * (size + 6) - 6)
	-- alto: cabecera + línea de arriba + filas + margen de abajo
	win:SetHeight(GRID_TOP + rows * (size + 6) - 6 + 22)   -- margen para la esquina de tamaño
	win:Update()
end

-- Rehace la grilla; si algo falla, lo dice en el chat (una vez) en lugar de quedar a medias.
function PP.Rebuild()
	if not win or InCombatLockdown() then return end
	local ok, err = xpcall(DoRebuild, function(e) return tostring(e) .. " @ " .. (debugstack and debugstack(2, 2, 0) or "") end)
	if not ok and not win.rebuildErr then
		win.rebuildErr = true
		H.Print(L("No se pudo armar la ventana de consumibles: %s"), err)
	end
end

function PP.Show(show)
	if InCombatLockdown() then H.Print(L("Los consumibles se preparan fuera de combate.")) return end
	win = win or Build()
	if show == nil then show = not win:IsShown() end
	win:SetShown(show)
	if show then PP.Rebuild() end
end
