-- GuildHub :: kit de interfaz propio (sin librerías externas)
local _, H = ...
local L = H.L
local UI = {}
H.UI = UI

local WHITE = "Interface\\Buttons\\WHITE8X8"
UI.WHITE = WHITE
UI.ACCENT = { 0.83, 0.63, 0.09 }

function UI.Backdrop(f, alpha, border)
	if not f.SetBackdrop then Mixin(f, BackdropTemplateMixin) end
	f:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
	f:SetBackdropColor(0.055, 0.06, 0.075, alpha or 0.92)
	local b = border or 0.18
	f:SetBackdropBorderColor(b, b, b + 0.03, 1)
end

-- Degradado en una textura (compatible con APIs viejas y nuevas)
function UI.Gradient(tex, orient, r1, g1, b1, a1, r2, g2, b2, a2)
	tex:SetTexture(WHITE)
	if CreateColor and tex.SetGradient then
		local ok = pcall(tex.SetGradient, tex, orient, CreateColor(r1, g1, b1, a1), CreateColor(r2, g2, b2, a2))
		if ok then return tex end
	end
	if tex.SetGradientAlpha then
		tex:SetGradientAlpha(orient, r1, g1, b1, a1, r2, g2, b2, a2)
	else
		tex:SetColorTexture(r1, g1, b1, a1)
	end
	return tex
end

function UI.Panel(parent, alpha)
	local p = CreateFrame("Frame", nil, parent, "BackdropTemplate")
	UI.Backdrop(p, alpha or 0.6, 0.16)
	-- brillo suave arriba
	local sheen = p:CreateTexture(nil, "BACKGROUND", nil, 1)
	sheen:SetPoint("TOPLEFT", 1, -1); sheen:SetPoint("TOPRIGHT", -1, -1); sheen:SetHeight(28)
	UI.Gradient(sheen, "VERTICAL", 1, 1, 1, 0, 1, 1, 1, 0.035)
	return p
end

function UI.Text(parent, template, text, justify)
	local fs = parent:CreateFontString(nil, "OVERLAY", template or "GameFontHighlight")
	if text then fs:SetText(text) end
	fs:SetJustifyH(justify or "LEFT")
	fs:SetWordWrap(true)
	return fs
end

function UI.Header(parent, text)
	local fs = UI.Text(parent, "GameFontNormalLarge", text)
	fs:SetTextColor(1, 0.82, 0.38)
	fs:SetShadowColor(0, 0, 0, 1); fs:SetShadowOffset(1, -1)
	-- marca de acento a la izquierda del título (no ocupa lugar debajo)
	local line = parent:CreateTexture(nil, "ARTWORK")
	line:SetPoint("TOPRIGHT", fs, "TOPLEFT", -5, -1); line:SetPoint("BOTTOMRIGHT", fs, "BOTTOMLEFT", -5, 1); line:SetWidth(3)
	line:SetColorTexture(UI.ACCENT[1], UI.ACCENT[2], UI.ACCENT[3], 1)
	fs.line = line
	hooksecurefunc(fs, "SetShown", function(self, shown) self.line:SetShown(shown) end)
	hooksecurefunc(fs, "Hide", function(self) self.line:Hide() end)
	hooksecurefunc(fs, "Show", function(self) self.line:Show() end)
	return fs
end

function UI.Tooltip(frame, title, body)
	frame:HookScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText(type(title) == "function" and title() or title, 1, 1, 1)
		local b = type(body) == "function" and body() or body
		if b then GameTooltip:AddLine(b, nil, nil, nil, true) end
		GameTooltip:Show()
	end)
	frame:HookScript("OnLeave", function() GameTooltip:Hide() end)
end

-------------------------------------------------------------------------------
-- Botones
-------------------------------------------------------------------------------
function UI.Button(parent, text, w, h, onClick, tip)
	local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
	b:SetSize(w or 100, h or 22)
	UI.Backdrop(b, 1, 0.26)
	b:SetBackdropColor(0.11, 0.115, 0.135, 1)
	local fill = b:CreateTexture(nil, "BACKGROUND", nil, 1)
	fill:SetPoint("TOPLEFT", 1, -1); fill:SetPoint("BOTTOMRIGHT", -1, 1)
	UI.Gradient(fill, "VERTICAL", 0.10, 0.10, 0.12, 1, 0.20, 0.20, 0.24, 1)
	b.fill = fill
	local glow = b:CreateTexture(nil, "BACKGROUND", nil, 2)
	glow:SetPoint("TOPLEFT", 1, -1); glow:SetPoint("BOTTOMRIGHT", -1, 1)
	UI.Gradient(glow, "VERTICAL", UI.ACCENT[1], UI.ACCENT[2], UI.ACCENT[3], 0.22, UI.ACCENT[1], UI.ACCENT[2], UI.ACCENT[3], 0.04)
	glow:Hide()
	b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	b.text:SetPoint("CENTER")
	b.text:SetText(text)
	b:SetScript("OnEnter", function(self)
		if self:IsEnabled() then self:SetBackdropBorderColor(UI.ACCENT[1], UI.ACCENT[2], UI.ACCENT[3], 1); glow:Show() end
	end)
	b:SetScript("OnLeave", function(self) self:SetBackdropBorderColor(0.26, 0.26, 0.29, 1); glow:Hide() end)
	b:SetScript("OnMouseDown", function(self) if self:IsEnabled() then self.text:SetPoint("CENTER", 1, -1) end end)
	b:SetScript("OnMouseUp", function(self) self.text:SetPoint("CENTER") end)
	b:HookScript("OnDisable", function(self) self.text:SetTextColor(0.45, 0.45, 0.45) end)
	b:HookScript("OnEnable", function(self) self.text:SetTextColor(1, 1, 1) end)
	if onClick then b:SetScript("OnClick", onClick) end
	if tip then UI.Tooltip(b, text, tip) end
	function b:SetText(t) self.text:SetText(t) end
	return b
end

-- Botón de icono pequeño
function UI.IconButton(parent, icon, size, onClick, tip)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(size or 18, size or 18)
	b.icon = b:CreateTexture(nil, "ARTWORK")
	b.icon:SetAllPoints()
	b.icon:SetTexture(icon)
	b:SetHighlightTexture(WHITE)
	b:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.15)
	if onClick then b:SetScript("OnClick", onClick) end
	if tip then UI.Tooltip(b, tip) end
	return b
end

-------------------------------------------------------------------------------
-- Casillas
-------------------------------------------------------------------------------
function UI.Check(parent, label, get, set, tip)
	local c = CreateFrame("CheckButton", nil, parent, "BackdropTemplate")
	c:SetSize(16, 16)
	UI.Backdrop(c, 1, 0.35)
	c:SetBackdropColor(0.1, 0.1, 0.12, 1)
	local mark = c:CreateTexture(nil, "ARTWORK")
	mark:SetPoint("TOPLEFT", 3, -3); mark:SetPoint("BOTTOMRIGHT", -3, 3)
	mark:SetColorTexture(UI.ACCENT[1], UI.ACCENT[2], UI.ACCENT[3], 1)
	c:SetCheckedTexture(mark)
	c.label = UI.Text(c, "GameFontHighlightSmall", label)
	c.label:SetPoint("LEFT", c, "RIGHT", 6, 0)
	c:SetScript("OnClick", function(self) set(self:GetChecked() and true or false) end)
	function c:Refresh() self:SetChecked(get() and true or false) end
	c:SetScript("OnShow", c.Refresh)
	if tip then UI.Tooltip(c, label, tip) end
	return c
end

-------------------------------------------------------------------------------
-- Campos de texto
-------------------------------------------------------------------------------
local function StyleEdit(e)
	e:SetFontObject("ChatFontNormal")
	e:SetTextInsets(6, 6, 2, 2)
	e:SetAutoFocus(false)
	e:SetScript("OnEscapePressed", e.ClearFocus)
end

function UI.Edit(parent, w, h, opts)
	opts = opts or {}
	if not opts.multi then
		local holder = CreateFrame("Frame", nil, parent, "BackdropTemplate")
		holder:SetSize(w, h or 22)
		UI.Backdrop(holder, 1, 0.3)
		holder:SetBackdropColor(0.03, 0.03, 0.04, 1)
		local e = CreateFrame("EditBox", nil, holder)
		e:SetAllPoints()
		StyleEdit(e)
		if opts.max then e:SetMaxLetters(opts.max) end
		if opts.numeric then e:SetNumeric(true) end
		if opts.onEnter then e:SetScript("OnEnterPressed", function(self) opts.onEnter(self:GetText()); self:ClearFocus() end)
		else e:SetScript("OnEnterPressed", e.ClearFocus) end
		if opts.onChange then e:SetScript("OnTextChanged", function(self, user) if user then opts.onChange(self:GetText()) end end) end
		holder.edit = e
		function holder:GetText() return e:GetText() end
		function holder:SetText(t) e:SetText(t or "") end
		return holder
	end
	-- multilínea con desplazamiento
	local holder = CreateFrame("Frame", nil, parent, "BackdropTemplate")
	holder:SetSize(w, h)
	UI.Backdrop(holder, 1, 0.3)
	holder:SetBackdropColor(0.03, 0.03, 0.04, 1)
	local sf = CreateFrame("ScrollFrame", nil, holder)
	sf:SetPoint("TOPLEFT", 4, -4); sf:SetPoint("BOTTOMRIGHT", -4, 4)
	local e = CreateFrame("EditBox", nil, sf)
	e:SetMultiLine(true)
	e:SetWidth(w - 12)
	StyleEdit(e)
	e:SetTextInsets(2, 2, 2, 2)
	if opts.max then e:SetMaxLetters(opts.max) end
	sf:SetScrollChild(e)
	sf:EnableMouseWheel(true)
	sf:SetScript("OnMouseWheel", function(self, delta)
		local max = math.max(0, e:GetHeight() - self:GetHeight())
		self:SetVerticalScroll(H.Clamp(self:GetVerticalScroll() - delta * 20, 0, max))
	end)
	e:SetScript("OnCursorChanged", function(_, _, y, _, ch)
		local top = sf:GetVerticalScroll()
		local bottom = top + sf:GetHeight()
		y = -y
		if y < top then sf:SetVerticalScroll(y) elseif y + ch > bottom then sf:SetVerticalScroll(y + ch - sf:GetHeight()) end
	end)
	holder:EnableMouse(true)
	holder:SetScript("OnMouseDown", function() e:SetFocus() end)
	if opts.onChange then e:SetScript("OnTextChanged", function(self, user) if user then opts.onChange(self:GetText()) end end) end
	holder.edit = e
	function holder:GetText() return e:GetText() end
	function holder:SetText(t) e:SetText(t or ""); sf:SetVerticalScroll(0) end
	return holder
end

-------------------------------------------------------------------------------
-- Lista virtualizada (filas reutilizadas, sólo se dibuja lo visible)
-------------------------------------------------------------------------------
function UI.List(parent, rowHeight, createRow, updateRow)
	local list = CreateFrame("Frame", nil, parent)
	list.rowHeight = rowHeight
	list.items = {}
	list.offset = 0
	list.rows = {}

	local bar = CreateFrame("Slider", nil, list, "BackdropTemplate")
	bar:SetWidth(8)
	bar:SetPoint("TOPRIGHT", 0, 0); bar:SetPoint("BOTTOMRIGHT", 0, 0)
	bar:SetOrientation("VERTICAL")
	UI.Backdrop(bar, 0.6, 0.12)
	local thumb = bar:CreateTexture(nil, "OVERLAY")
	thumb:SetColorTexture(0.45, 0.45, 0.5, 0.9)
	thumb:SetSize(8, 30)
	bar:SetThumbTexture(thumb)
	bar:SetValueStep(1)
	bar:SetObeyStepOnDrag(true)
	bar:SetScript("OnValueChanged", function(_, v)
		v = math.floor(v + 0.5)
		if v ~= list.offset then list.offset = v; list:Draw() end
	end)
	list.bar = bar

	list:EnableMouseWheel(true)
	list:SetScript("OnMouseWheel", function(self, delta)
		local maxOff = math.max(0, #self.items - self:Visible())
		bar:SetValue(H.Clamp(self.offset - delta * 3, 0, maxOff))
	end)

	function list:Visible()
		return math.max(1, math.floor(self:GetHeight() / self.rowHeight))
	end

	function list:EnsureRows()
		local need = self:Visible()
		for i = #self.rows + 1, need do
			local row = CreateFrame("Button", nil, self)
			row:SetHeight(self.rowHeight)
			row:SetPoint("TOPLEFT", 0, -(i - 1) * self.rowHeight)
			row:SetPoint("RIGHT", bar, "LEFT", -2, 0)
			local hl = row:CreateTexture(nil, "HIGHLIGHT")
			hl:SetAllPoints(); hl:SetColorTexture(1, 1, 1, 0.06)
			if i % 2 == 0 then
				local bg = row:CreateTexture(nil, "BACKGROUND")
				bg:SetAllPoints(); bg:SetColorTexture(1, 1, 1, 0.025)
			end
			createRow(row)
			self.rows[i] = row
		end
	end

	function list:Draw()
		self:EnsureRows()
		local vis = self:Visible()
		for i, row in ipairs(self.rows) do
			local idx = self.offset + i
			local item = self.items[idx]
			if item and i <= vis then
				row.item, row.index = item, idx
				updateRow(row, item, idx)
				row:Show()
			else
				row.item = nil
				row:Hide()
			end
		end
	end

	function list:SetItems(items)
		self.items = items or {}
		local maxOff = math.max(0, #self.items - self:Visible())
		bar:SetMinMaxValues(0, maxOff)
		bar:SetShown(maxOff > 0)
		if self.offset > maxOff then self.offset = maxOff end
		bar:SetValue(self.offset)
		self:Draw()
	end

	function list:Refresh() self:SetItems(self.items) end
	list:SetScript("OnSizeChanged", function(self) if self:IsVisible() then self:Refresh() end end)
	return list
end

-------------------------------------------------------------------------------
-- Desplegable propio: un botón que abre una lista (con desplazamiento)
-------------------------------------------------------------------------------
local popup
local function GetPopup()
	if popup then return popup end
	popup = CreateFrame("Frame", "GuildHubDropdownPopup", UIParent, "BackdropTemplate")
	popup:SetFrameStrata("FULLSCREEN_DIALOG")
	UI.Backdrop(popup, 0.98, 0.35)
	popup:SetClampedToScreen(true)
	popup:EnableMouse(true)
	popup:Hide()
	popup.list = UI.List(popup, 18, function(row)
		row.text = UI.Text(row, "GameFontHighlightSmall")
		row.text:SetPoint("LEFT", 6, 0); row.text:SetPoint("RIGHT", -4, 0)
		row.text:SetWordWrap(false)
		row.check = row:CreateTexture(nil, "OVERLAY")
		row.check:SetSize(4, 12); row.check:SetPoint("LEFT", 0, 0)
		row.check:SetColorTexture(UI.ACCENT[1], UI.ACCENT[2], UI.ACCENT[3], 1)
		row:SetScript("OnClick", function(self)
			if self.item and self.item.header then return end   -- divisor: no se elige
			local owner = popup.owner
			popup:Hide()
			if owner and self.item then owner:Select(self.item.value) end
		end)
	end, function(row, item)
		-- item.header: divisor de categoría (dorado, no clickeable); item.indent: debajo de un divisor
		row.text:SetText(item.header and ("|cffffd100" .. item.text .. "|r") or ((item.indent and "    " or "") .. item.text))
		row.check:SetShown(not item.header and popup.owner and popup.owner.get() == item.value)
	end)
	popup.list:SetPoint("TOPLEFT", 3, -3); popup.list:SetPoint("BOTTOMRIGHT", -3, 3)
	popup:SetScript("OnHide", function() popup.owner = nil end)
	-- cerrar al hacer clic fuera
	popup:RegisterEvent("GLOBAL_MOUSE_DOWN")
	popup:SetScript("OnEvent", function(self)
		if self:IsShown() and not self:IsMouseOver() and not (self.owner and self.owner:IsMouseOver()) then self:Hide() end
	end)
	return popup
end

function UI.Dropdown(parent, w, itemsFn, get, set)
	local b = UI.Button(parent, "", w, 22)
	b.text:ClearAllPoints()
	b.text:SetPoint("LEFT", 8, 0); b.text:SetPoint("RIGHT", -18, 0)
	b.text:SetJustifyH("LEFT")
	b.text:SetWordWrap(false)
	local arrow = b:CreateTexture(nil, "OVERLAY")
	arrow:SetTexture("Interface\\Buttons\\Arrow-Down-Up")
	arrow:SetSize(12, 12); arrow:SetPoint("RIGHT", -5, -2)
	b.get = get
	function b:Select(value) set(value); self:Refresh() end
	function b:Refresh()
		local cur = get()
		local label = "—"
		for _, it in ipairs(itemsFn()) do if it.value == cur then label = it.text break end end
		self.text:SetText(label)
	end
	b:SetScript("OnClick", function(self)
		local p = GetPopup()
		if p:IsShown() and p.owner == self then p:Hide() return end
		local items = itemsFn()
		p.owner = self
		p:ClearAllPoints()
		p:SetPoint("TOPLEFT", self, "BOTTOMLEFT", 0, -2)
		p:SetWidth(math.max(self:GetWidth(), 140))
		p:SetHeight(math.min(#items, 16) * 18 + 6)
		p:Show()
		p.list.offset = 0
		p.list:SetItems(items)
	end)
	b:SetScript("OnShow", b.Refresh)
	return b
end

-------------------------------------------------------------------------------
-- Menú contextual (clic derecho): acciones junto al cursor, con submenús de un nivel.
-- items: { text, fn, title = true, disabled = true, checked = true, sub = items | function }
-------------------------------------------------------------------------------
local menus = {}
local MENU_ROW = 18
local function MenuFrame(level)
	if menus[level] then return menus[level] end
	local m = CreateFrame("Frame", "GuildHubContextMenu" .. level, UIParent, "BackdropTemplate")
	m:SetFrameStrata("FULLSCREEN_DIALOG")
	m:SetFrameLevel(20 + level * 10)
	UI.Backdrop(m, 0.98, 0.35)
	m:SetClampedToScreen(true)
	m:EnableMouse(true)
	m:Hide()
	m.rows = {}
	m:RegisterEvent("GLOBAL_MOUSE_DOWN")
	m:SetScript("OnEvent", function(self)
		if not self:IsShown() then return end
		for _, o in pairs(menus) do if o:IsShown() and o:IsMouseOver() then return end end
		self:Hide()
	end)
	m:SetScript("OnHide", function() if menus[level + 1] then menus[level + 1]:Hide() end end)
	menus[level] = m
	return m
end

local function CloseMenus() for _, m in pairs(menus) do m:Hide() end end
UI.CloseMenus = CloseMenus

local FillMenu
FillMenu = function(m, level, items)
	local width = 120
	m.items = items
	for i, it in ipairs(items) do
		local row = m.rows[i]
		if not row then
			row = CreateFrame("Button", nil, m)
			row:SetHeight(MENU_ROW)
			row.hl = row:CreateTexture(nil, "HIGHLIGHT")
			row.hl:SetAllPoints(); row.hl:SetColorTexture(1, 1, 1, 0.08)
			row.text = UI.Text(row, "GameFontHighlightSmall")
			row.text:SetPoint("LEFT", 8, 0); row.text:SetWordWrap(false)
			row.arrow = UI.Text(row, "GameFontHighlightSmall", "|TInterface\\ChatFrame\\ChatFrameExpandArrow:12|t")
			row.arrow:SetPoint("RIGHT", -6, 0)
			row:SetScript("OnEnter", function(self)
				local sub = self.item and self.item.sub
				local nextM = menus[level + 1]
				if not sub or self.item.disabled then if nextM then nextM:Hide() end return end
				if type(sub) == "function" then sub = sub() end
				local m2 = MenuFrame(level + 1)
				FillMenu(m2, level + 1, sub)
				m2:ClearAllPoints()
				m2:SetPoint("TOPLEFT", self, "TOPRIGHT", 6, 4)
				m2:Show()
			end)
			row:SetScript("OnClick", function(self)
				local item = self.item
				if not item or item.title or item.disabled or not item.fn then return end
				if item.keep then
					-- opción que se puede tildar varias veces sin cerrar el menú
					item.fn()
					if item.checked ~= nil then item.checked = not item.checked end
					FillMenu(m, level, m.items)
					return
				end
				CloseMenus()
				item.fn()
			end)
			m.rows[i] = row
		end
		row:ClearAllPoints()
		row:SetPoint("TOPLEFT", 4, -4 - (i - 1) * MENU_ROW); row:SetPoint("RIGHT", -4, 0)
		row.item = it
		local text = it.text or ""
		if it.title then text = "|cffffd100" .. text .. "|r"
		elseif it.disabled then text = "|cff777777" .. text .. "|r"
		elseif it.checked then text = "|TInterface\\Buttons\\UI-StopButton:12|t " .. text
		elseif it.checked == false then text = "|cff555555o|r   " .. text end
		row.text:SetText(text)
		row.arrow:SetShown(it.sub ~= nil)
		row.hl:SetShown(not it.title)
		width = math.max(width, row.text:GetStringWidth() + (it.sub and 40 or 24))
		row:Show()
	end
	for i = #items + 1, #m.rows do m.rows[i]:Hide(); m.rows[i].item = nil end
	m:SetSize(math.min(width, 320), #items * MENU_ROW + 8)
end

function UI.ContextMenu(items)
	CloseMenus()
	local m = MenuFrame(1)
	FillMenu(m, 1, items)
	local x, y = GetCursorPosition()
	local s = UIParent:GetEffectiveScale()
	m:ClearAllPoints()
	m:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x / s, y / s)
	m:Show()
end

-------------------------------------------------------------------------------
-- Ventana principal genérica
-------------------------------------------------------------------------------
function UI.Window(name, title, w, h)
	local f = CreateFrame("Frame", name, UIParent, "BackdropTemplate")
	f:SetSize(w, h)
	f:SetPoint("CENTER")
	f:SetFrameStrata("HIGH")
	f:SetToplevel(true)
	f:SetClampedToScreen(true)
	f:SetMovable(true)
	f:EnableMouse(true)
	UI.Backdrop(f, 0.97, 0.3)
	f:SetBackdropColor(0.04, 0.045, 0.055, 0.97)
	-- sombra exterior
	local shadow = CreateFrame("Frame", nil, f, "BackdropTemplate")
	shadow:SetPoint("TOPLEFT", -4, 4); shadow:SetPoint("BOTTOMRIGHT", 4, -4)
	shadow:SetFrameLevel(math.max(0, f:GetFrameLevel() - 1))
	shadow:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 2 })
	shadow:SetBackdropColor(0, 0, 0, 0.35)
	shadow:SetBackdropBorderColor(0, 0, 0, 0.55)
	-- fondo con un degradado suave
	local tint = f:CreateTexture(nil, "BACKGROUND", nil, 1)
	tint:SetPoint("TOPLEFT", 1, -1); tint:SetPoint("BOTTOMRIGHT", -1, 1)
	UI.Gradient(tint, "VERTICAL", 0.02, 0.02, 0.03, 0.6, 0.09, 0.08, 0.06, 0.35)
	local bar = CreateFrame("Frame", nil, f)
	bar:SetPoint("TOPLEFT", 1, -1); bar:SetPoint("TOPRIGHT", -1, -1); bar:SetHeight(30)
	bar:EnableMouse(true)
	bar:RegisterForDrag("LeftButton")
	bar:SetScript("OnDragStart", function() f:StartMoving() end)
	bar:SetScript("OnDragStop", function() f:StopMovingOrSizing() end)
	local bg = bar:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	UI.Gradient(bg, "HORIZONTAL", 0.24, 0.17, 0.05, 1, 0.07, 0.065, 0.06, 1)
	local line = bar:CreateTexture(nil, "BORDER")
	line:SetPoint("BOTTOMLEFT"); line:SetPoint("BOTTOMRIGHT"); line:SetHeight(1)
	UI.Gradient(line, "HORIZONTAL", UI.ACCENT[1], UI.ACCENT[2], UI.ACCENT[3], 1, UI.ACCENT[1], UI.ACCENT[2], UI.ACCENT[3], 0.1)
	f.icon = bar:CreateTexture(nil, "ARTWORK")
	f.icon:SetSize(20, 20); f.icon:SetPoint("LEFT", 8, 0)
	f.icon:SetTexture("Interface\\Icons\\INV_Misc_Note_01"); f.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	f.title = UI.Text(bar, "GameFontNormal", title)
	f.title:SetPoint("LEFT", f.icon, "RIGHT", 8, 0)
	f.title:SetTextColor(1, 0.85, 0.45)
	f.title:SetShadowColor(0, 0, 0, 1); f.title:SetShadowOffset(1, -1)
	local close = CreateFrame("Button", nil, bar)
	close:SetSize(22, 22)
	close:SetPoint("RIGHT", -6, 0)
	close.x = close:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	close.x:SetPoint("CENTER", 0, 1); close.x:SetText("×"); close.x:SetTextColor(0.75, 0.75, 0.75)
	close:SetScript("OnEnter", function(self) self.x:SetTextColor(1, 0.35, 0.3) end)
	close:SetScript("OnLeave", function(self) self.x:SetTextColor(0.75, 0.75, 0.75) end)
	close:SetScript("OnClick", function() f:Hide() end)
	f.close = close
	f.bar = bar
	if name then tinsert(UISpecialFrames, name) end
	f:Hide()
	return f
end

-- Ventana de texto para copiar (exportaciones)
local copyWin
function UI.ShowCopy(title, text)
	if not copyWin then
		copyWin = UI.Window("GuildHubCopyFrame", "", 620, 420)
		copyWin:SetFrameStrata("DIALOG")
		copyWin.edit = UI.Edit(copyWin, 600, 360, { multi = true })
		copyWin.edit:SetPoint("TOPLEFT", 10, -34)
		local hint = UI.Text(copyWin, "GameFontDisableSmall", L("Ctrl+A para seleccionar todo, Ctrl+C para copiar."))
		hint:SetPoint("BOTTOMLEFT", 10, 8)
	end
	copyWin.title:SetText(title)
	copyWin.edit:SetText(text)
	copyWin:Show()
	copyWin.edit.edit:SetFocus()
	copyWin.edit.edit:HighlightText()
end

-- Ventana para copiar un enlace: el juego no deja abrir el navegador ni escribir
-- en el portapapeles, así que se muestra el enlace ya seleccionado y alcanza con Ctrl+C.
local linkWin
function UI.CopyLink(title, url)
	url = H.Trim(url)
	if url == "" then return end
	if not linkWin then
		local w = UI.Window("GuildHubLinkFrame", "", 480, 132)
		w:SetFrameStrata("DIALOG")
		w.icon:SetTexture("Interface\\Icons\\INV_Letter_15")
		w.label = UI.Text(w, "GameFontHighlightSmall")
		w.label:SetPoint("TOPLEFT", 12, -40); w.label:SetPoint("RIGHT", -12, 0)
		w.box = UI.Edit(w, 456, 26)
		w.box:SetPoint("TOPLEFT", 12, -58)
		local e = w.box.edit
		-- el texto no se puede modificar: cualquier cambio vuelve al enlace seleccionado
		e:SetScript("OnTextChanged", function(self, user)
			if user and self:GetText() ~= w.url then self:SetText(w.url); self:HighlightText() end
		end)
		e:SetScript("OnEscapePressed", function() w:Hide() end)
		e:SetScript("OnEnterPressed", function() w:Hide() end)
		e:SetScript("OnMouseUp", function(self) self:HighlightText() end)
		e:SetScript("OnKeyDown", function(_, key)
			if key == "C" and (IsControlKeyDown() or (IsMetaKeyDown and IsMetaKeyDown())) then
				C_Timer.After(0.05, function()
					if w:IsShown() then
						w:Hide()
						H.Print(L("Enlace copiado. Pegalo en el navegador o en Discord con Ctrl+V."))
					end
				end)
			end
		end)
		w.hint = UI.Text(w, "GameFontDisableSmall", L("Ctrl+C para copiar · Esc para cerrar"))
		w.hint:SetPoint("BOTTOMLEFT", 12, 12)
		w.guild = UI.Button(w, L("Enviar al chat del gremio"), 170, 22, function()
			if not IsInGuild() then return end
			local msg = ("[GuildHub] %s: %s"):format(w.name or "", w.url or "")
			H.SendChat(msg:sub(1, 255), "GUILD")
			w:Hide()
		end, L("Lo publica en el chat del gremio (y en Discord, si el gremio tiene el puente activado)."))
		w.guild:SetPoint("BOTTOMRIGHT", -10, 8)
		linkWin = w
	end
	linkWin.url, linkWin.name = url, title
	linkWin.title:SetText(title or L("Enlace"))
	linkWin.label:SetText(L("Copiá el enlace y pegalo en el navegador:"))
	linkWin.box:SetText(url)
	linkWin.guild:SetShown(IsInGuild() and true or false)
	linkWin:Show()
	linkWin:Raise()
	linkWin.box.edit:SetFocus()
	linkWin.box.edit:SetCursorPosition(0)
	linkWin.box.edit:HighlightText()
end

-- Texto largo con desplazamiento (rueda del mouse)
function UI.ScrollText(parent, template)
	local sf = CreateFrame("ScrollFrame", nil, parent)
	local child = CreateFrame("Frame", nil, sf)
	child:SetSize(10, 10)
	sf:SetScrollChild(child)
	local fs = UI.Text(child, template or "GameFontHighlightSmall")
	fs:SetPoint("TOPLEFT")
	fs:SetJustifyV("TOP")
	if fs.SetSpacing then fs:SetSpacing(2) end
	local function Layout()
		local w = sf:GetWidth()
		if not w or w <= 0 then return end
		child:SetWidth(w); fs:SetWidth(w)
		child:SetHeight(math.max(1, fs:GetStringHeight() + 6))
	end
	sf:EnableMouseWheel(true)
	sf:SetScript("OnMouseWheel", function(self, delta)
		local max = math.max(0, child:GetHeight() - self:GetHeight())
		self:SetVerticalScroll(H.Clamp(self:GetVerticalScroll() - delta * 30, 0, max))
	end)
	sf:SetScript("OnSizeChanged", Layout)
	function sf:SetText(t) fs:SetText(t or ""); Layout(); self:SetVerticalScroll(0) end
	sf.fs = fs
	return sf
end

-- Confirmación simple reutilizable
StaticPopupDialogs["GUILDHUB_CONFIRM"] = {
	text = "%s", button1 = YES or "Sí", button2 = NO or "No",
	OnAccept = function(_, data) if data and data.fn then data.fn() end end,
	timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}
function UI.Confirm(text, fn)
	StaticPopup_Show("GUILDHUB_CONFIRM", text, nil, { fn = fn })
end

-------------------------------------------------------------------------------
-- Recuadros de página (explicación, acciones, opciones)
-------------------------------------------------------------------------------
-- Recuadros de la página: explicación, acciones y opciones, cada cosa en su lugar.
function UI.Card(pane, title, anchor, h)
	local c = UI.Panel(pane, 0.35)
	if anchor then c:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -10) else c:SetPoint("TOPLEFT", 4, -6) end
	c:SetPoint("RIGHT", pane, "RIGHT", -10, 0)
	c:SetHeight(h or 70)
	c.title = UI.Text(c, "GameFontNormal", title)
	c.title:SetPoint("TOPLEFT", 12, -10)
	return c
end

-- Recuadro con texto: su alto se ajusta al texto cuando ya tiene ancho.
function UI.InfoCard(pane, title, body)
	local c = UI.Card(pane, title, nil, 60)
	c.body = UI.Text(c, "GameFontHighlight", body)
	c.body:SetPoint("TOPLEFT", 12, -30); c.body:SetPoint("RIGHT", -14, 0)
	c.body:SetSpacing(2)
	local function Fit() c:SetHeight(math.max(60, c.body:GetStringHeight() + 44)) end
	c:SetScript("OnSizeChanged", Fit)
	c:SetScript("OnShow", Fit)
	return c
end

-- Fila de botones del mismo ancho, con su ayuda debajo.
function UI.CardButtons(card, list)
	local prev
	for _, b in ipairs(list) do
		local btn = UI.Button(card, b[1], b.w or 220, 26, b[2], b[3])
		if prev then btn:SetPoint("LEFT", prev, "RIGHT", 10, 0) else btn:SetPoint("TOPLEFT", 12, -32) end
		prev = btn
		card[#card + 1] = btn
	end
	return card
end

function UI.CardHint(card, text)
	card.hint = UI.Text(card, "GameFontDisableSmall", text)
	card.hint:SetPoint("BOTTOMLEFT", 12, 10); card.hint:SetPoint("RIGHT", -12, 0)
	return card.hint
end

