-- GuildHub :: kit de interfaz propio (sin librerías externas)
local _, H = ...
local L = H.L
local UI = {}
H.UI = UI

local WHITE = "Interface\\Buttons\\WHITE8X8"
UI.WHITE = WHITE
UI.ACCENT = { 0.83, 0.63, 0.09 }

-------------------------------------------------------------------------------
-- Temas: todos los colores de las ventanas salen de acá. Se elige en Ajustes → General
-- y se aplica al recargar (las ventanas toman los colores al crearse).
--   edge = tinte del borde (multiplica el gris de cada borde)
--   rounded = ventanas y tarjetas con esquinas redondeadas
-------------------------------------------------------------------------------
UI.THEMES = {
	classic = {
		name = "Clásico (dorado)", accent = { 0.83, 0.63, 0.09 },
		bg = { 0.055, 0.06, 0.075 }, edge = { 1, 1, 1.17 },
		btn = { 0.11, 0.115, 0.135 }, btnTop = { 0.10, 0.10, 0.12 }, btnBot = { 0.20, 0.20, 0.24 },
		win = { 0.04, 0.045, 0.055 }, tintTop = { 0.02, 0.02, 0.03, 0.6 }, tintBot = { 0.09, 0.08, 0.06, 0.35 },
		barA = { 0.24, 0.17, 0.05 }, barB = { 0.07, 0.065, 0.06 },
		title = { 1, 0.85, 0.45 }, header = { 1, 0.82, 0.38 }, sel = { 1, 0.85, 0.4 },
	},
	modern = {
		name = "Moderno (frío)", accent = { 0.36, 0.81, 0.90 }, rounded = true,
		bg = { 0.07, 0.09, 0.105 }, edge = { 0.85, 1.1, 1.25 },
		btn = { 0.11, 0.14, 0.165 }, btnTop = { 0.10, 0.13, 0.15 }, btnBot = { 0.16, 0.20, 0.23 },
		win = { 0.055, 0.07, 0.08 }, tintTop = { 0.03, 0.04, 0.05, 0.5 }, tintBot = { 0.06, 0.09, 0.10, 0.3 },
		barA = { 0.07, 0.17, 0.20 }, barB = { 0.06, 0.075, 0.085 },
		title = { 0.90, 0.96, 1 }, header = { 0.55, 0.88, 0.95 }, sel = { 0.6, 0.92, 1 },
	},
	crimson = {
		name = "Escarlata", accent = { 0.86, 0.26, 0.20 },
		bg = { 0.07, 0.05, 0.055 }, edge = { 1.3, 0.85, 0.85 },
		btn = { 0.13, 0.09, 0.09 }, btnTop = { 0.12, 0.08, 0.08 }, btnBot = { 0.22, 0.13, 0.12 },
		win = { 0.05, 0.035, 0.04 }, tintTop = { 0.03, 0.02, 0.02, 0.6 }, tintBot = { 0.10, 0.05, 0.04, 0.35 },
		barA = { 0.30, 0.07, 0.06 }, barB = { 0.08, 0.05, 0.05 },
		title = { 1, 0.82, 0.72 }, header = { 1, 0.58, 0.48 }, sel = { 1, 0.6, 0.5 },
	},
	slate = {
		name = "Grafito (neutro)", accent = { 0.80, 0.80, 0.84 }, rounded = true,
		bg = { 0.07, 0.07, 0.075 }, edge = { 1, 1, 1.05 },
		btn = { 0.12, 0.12, 0.13 }, btnTop = { 0.11, 0.11, 0.12 }, btnBot = { 0.19, 0.19, 0.20 },
		win = { 0.05, 0.05, 0.055 }, tintTop = { 0.03, 0.03, 0.03, 0.5 }, tintBot = { 0.08, 0.08, 0.09, 0.3 },
		barA = { 0.16, 0.16, 0.18 }, barB = { 0.07, 0.07, 0.075 },
		title = { 0.95, 0.95, 0.97 }, header = { 0.92, 0.92, 0.95 }, sel = { 1, 1, 1 },
	},
}
UI.THEME_ORDER = { "classic", "modern", "crimson", "slate" }
UI.T = UI.THEMES.classic

-- Toma el tema guardado (se llama cuando la base de datos está lista, antes de crear ventanas)
function UI.ApplyTheme()
	local key = H.db and H.db.ui and H.db.ui.theme
	UI.T = UI.THEMES[key] or UI.THEMES.classic
	local a = UI.T.accent
	UI.ACCENT[1], UI.ACCENT[2], UI.ACCENT[3] = a[1], a[2], a[3]
end
function UI.Animate() return not (H.db and H.db.ui and H.db.ui.anim == false) end

-- Aparece con un fundido corto (ventanas y páginas)
function UI.FadeIn(f, dur)
	if not f.fadeAG then
		local ag = f:CreateAnimationGroup()
		local a = ag:CreateAnimation("Alpha")
		a:SetFromAlpha(0); a:SetToAlpha(1); a:SetDuration(dur or 0.15)
		if a.SetSmoothing then a:SetSmoothing("OUT") end
		f.fadeAG = ag
	end
	if UI.Animate() then f.fadeAG:Stop(); f.fadeAG:Play() end
end

local ROUND_EDGE = "Interface\\Tooltips\\UI-Tooltip-Border"
function UI.Backdrop(f, alpha, border, rounded)
	if not f.SetBackdrop then Mixin(f, BackdropTemplateMixin) end
	local T = UI.T
	if rounded and T.rounded then
		f:SetBackdrop({ bgFile = WHITE, edgeFile = ROUND_EDGE, edgeSize = 12, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
	else
		f:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
	end
	f:SetBackdropColor(T.bg[1], T.bg[2], T.bg[3], alpha or 0.92)
	local b = border or 0.18
	if rounded and T.rounded then b = b + 0.12 end
	f:SetBackdropBorderColor(math.min(1, b * T.edge[1]), math.min(1, b * T.edge[2]), math.min(1, b * T.edge[3]), 1)
end
-- Borde normal y de "encima" de un botón, según el tema
function UI.EdgeColor(b)
	local T = UI.T
	return math.min(1, b * T.edge[1]), math.min(1, b * T.edge[2]), math.min(1, b * T.edge[3])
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
	UI.Backdrop(p, alpha or 0.6, 0.16, true)
	-- brillo suave arriba
	local ins = UI.T.rounded and 3 or 1
	local sheen = p:CreateTexture(nil, "BACKGROUND", nil, 1)
	sheen:SetPoint("TOPLEFT", ins, -ins); sheen:SetPoint("TOPRIGHT", -ins, -ins); sheen:SetHeight(28)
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
	fs:SetTextColor(UI.T.header[1], UI.T.header[2], UI.T.header[3])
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
	local T = UI.T
	UI.Backdrop(b, 1, 0.26)
	b:SetBackdropColor(T.btn[1], T.btn[2], T.btn[3], 1)
	local fill = b:CreateTexture(nil, "BACKGROUND", nil, 1)
	fill:SetPoint("TOPLEFT", 1, -1); fill:SetPoint("BOTTOMRIGHT", -1, 1)
	UI.Gradient(fill, "VERTICAL", T.btnTop[1], T.btnTop[2], T.btnTop[3], 1, T.btnBot[1], T.btnBot[2], T.btnBot[3], 1)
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
	b:SetScript("OnLeave", function(self) local r, g, bl = UI.EdgeColor(0.26); self:SetBackdropBorderColor(r, g, bl, 1); glow:Hide() end)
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
-- Borde de los cuadros de texto: con una escala que no cae justo en los píxeles, un borde
-- de 1 punto puede desaparecer de algún lado; se usa el ancho de un píxel real (o más).
function UI.EditBorder(holder)
	if not holder.SetBackdrop then Mixin(holder, BackdropTemplateMixin) end
	local function Apply()
		local scale = holder:GetEffectiveScale()
		local edge = 1
		if PixelUtil and PixelUtil.GetNearestPixelSize then edge = PixelUtil.GetNearestPixelSize(1, scale, 1) end
		edge = math.max(edge, 1.25)
		if holder.ghEdge == edge then return end
		holder.ghEdge = edge
		holder:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = edge })
		holder:SetBackdropColor(0.03, 0.03, 0.04, 1)
		local r, g, b = UI.EdgeColor(0.34)
		holder:SetBackdropBorderColor(r, g, b, 1)
	end
	Apply()
	holder:HookScript("OnShow", Apply)
end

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
		UI.EditBorder(holder)
		local e = CreateFrame("EditBox", nil, holder)
		e:SetAllPoints()
		StyleEdit(e)
		-- lupa y texto guía (buscadores)
		if opts.search then
			local ic = holder:CreateTexture(nil, "OVERLAY")
			ic:SetSize(12, 12); ic:SetPoint("LEFT", 6, 0)
			ic:SetTexture("Interface\\Common\\UI-Searchbox-Icon"); ic:SetAlpha(0.6)
			e:SetTextInsets(22, 6, 2, 2)
		end
		local ph = opts.placeholder or (opts.search and L("Buscar…"))
		if ph then
			holder.ph = holder:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
			holder.ph:SetPoint("LEFT", opts.search and 22 or 7, 0); holder.ph:SetPoint("RIGHT", -6, 0)
			holder.ph:SetJustifyH("LEFT"); holder.ph:SetWordWrap(false); holder.ph:SetText(ph)
		end
		local function PH() if holder.ph then holder.ph:SetShown(e:GetText() == "" and not e:HasFocus()) end end
		-- borde del color del tema mientras se escribe
		e:HookScript("OnEditFocusGained", function() local a = UI.ACCENT; holder:SetBackdropBorderColor(a[1], a[2], a[3], 1); PH() end)
		e:HookScript("OnEditFocusLost", function() local r, g, b = UI.EdgeColor(0.34); holder:SetBackdropBorderColor(r, g, b, 1); PH() end)
		e:HookScript("OnTextChanged", PH)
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
	UI.EditBorder(holder)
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
			hl:SetAllPoints(); hl:SetColorTexture(UI.ACCENT[1], UI.ACCENT[2], UI.ACCENT[3], 0.10)
			if i % 2 == 0 then
				local bg = row:CreateTexture(nil, "BACKGROUND")
				bg:SetAllPoints(); bg:SetColorTexture(1, 1, 1, 0.025)
			end
			createRow(row)
			self.rows[i] = row
		end
	end

	function list:SetRowHeight(h)
		if h == self.rowHeight then return end
		self.rowHeight = h
		for i, row in ipairs(self.rows) do
			row:SetHeight(h)
			row:SetPoint("TOPLEFT", 0, -(i - 1) * h)
		end
		self:Draw()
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
			row.hl:SetAllPoints(); row.hl:SetColorTexture(UI.ACCENT[1], UI.ACCENT[2], UI.ACCENT[3], 0.12)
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
	local T = UI.T
	local ins = T.rounded and 3 or 1
	UI.Backdrop(f, 0.97, 0.3, true)
	f:SetBackdropColor(T.win[1], T.win[2], T.win[3], 0.97)
	-- sombra exterior suave (tres capas que se van aclarando)
	for i, s in ipairs({ { 3, 0.40 }, { 7, 0.20 }, { 12, 0.09 } }) do
		local shadow = CreateFrame("Frame", nil, f, "BackdropTemplate")
		shadow:SetPoint("TOPLEFT", -s[1], s[1]); shadow:SetPoint("BOTTOMRIGHT", s[1], -s[1])
		shadow:SetFrameLevel(math.max(0, f:GetFrameLevel() - 1))
		if T.rounded then
			shadow:SetBackdrop({ bgFile = WHITE, edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 12, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
		else
			shadow:SetBackdrop({ bgFile = WHITE })
		end
		shadow:SetBackdropColor(0, 0, 0, s[2])
		if shadow.SetBackdropBorderColor then shadow:SetBackdropBorderColor(0, 0, 0, s[2]) end
		if i == 1 then f.shadow = shadow end
	end
	-- fondo con un degradado suave
	local tint = f:CreateTexture(nil, "BACKGROUND", nil, 1)
	tint:SetPoint("TOPLEFT", ins, -ins); tint:SetPoint("BOTTOMRIGHT", -ins, ins)
	UI.Gradient(tint, "VERTICAL", T.tintTop[1], T.tintTop[2], T.tintTop[3], T.tintTop[4], T.tintBot[1], T.tintBot[2], T.tintBot[3], T.tintBot[4])
	local bar = CreateFrame("Frame", nil, f)
	bar:SetPoint("TOPLEFT", ins, -ins); bar:SetPoint("TOPRIGHT", -ins, -ins); bar:SetHeight(30)
	bar:EnableMouse(true)
	bar:RegisterForDrag("LeftButton")
	bar:SetScript("OnDragStart", function() f:StartMoving() end)
	bar:SetScript("OnDragStop", function() f:StopMovingOrSizing() end)
	local bg = bar:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	UI.Gradient(bg, "HORIZONTAL", T.barA[1], T.barA[2], T.barA[3], 1, T.barB[1], T.barB[2], T.barB[3], 1)
	local line = bar:CreateTexture(nil, "BORDER")
	line:SetPoint("BOTTOMLEFT"); line:SetPoint("BOTTOMRIGHT"); line:SetHeight(1)
	UI.Gradient(line, "HORIZONTAL", UI.ACCENT[1], UI.ACCENT[2], UI.ACCENT[3], 1, UI.ACCENT[1], UI.ACCENT[2], UI.ACCENT[3], 0.1)
	f.icon = bar:CreateTexture(nil, "ARTWORK")
	f.icon:SetSize(20, 20); f.icon:SetPoint("LEFT", 8, 0)
	f.icon:SetTexture("Interface\\Icons\\INV_Misc_Note_01"); f.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	f.title = UI.Text(bar, "GameFontNormal", title)
	f.title:SetPoint("LEFT", f.icon, "RIGHT", 8, 0)
	f.title:SetTextColor(T.title[1], T.title[2], T.title[3])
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
	f:HookScript("OnShow", function(self) UI.FadeIn(self, 0.15) end)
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
	-- mismo texto: no tocar nada (así no vuelve arriba cuando la sección se refresca por datos nuevos)
	function sf:SetText(t)
		t = t or ""
		if t == self.lastText then return end
		local keep = self.lastText ~= nil and self.keepScroll
		self.lastText = t
		local pos = self:GetVerticalScroll()
		fs:SetText(t); Layout()
		if keep then
			self:SetVerticalScroll(H.Clamp(pos, 0, math.max(0, child:GetHeight() - self:GetHeight())))
		else
			self:SetVerticalScroll(0)
		end
	end
	sf.fs = fs
	return sf
end

-- Panel con secciones apiladas que se recorre con la rueda del mouse. Cada sección es un
-- marco propio (sus recuadros se anclan arriba de él) y su alto se ajusta solo al contenido.
function UI.ScrollPane(parent)
	local sf = CreateFrame("ScrollFrame", nil, parent)
	local child = CreateFrame("Frame", nil, sf)
	child:SetSize(10, 10)
	sf:SetScrollChild(child)
	sf.child, sf.sections = child, {}
	-- barrita que indica dónde se está
	local track = sf:CreateTexture(nil, "OVERLAY"); track:SetPoint("TOPRIGHT", 0, 0); track:SetPoint("BOTTOMRIGHT", 0, 0); track:SetWidth(3)
	track:SetColorTexture(1, 1, 1, 0.05)
	local thumb = sf:CreateTexture(nil, "OVERLAY", nil, 1); thumb:SetWidth(3); thumb:SetColorTexture(UI.ACCENT[1], UI.ACCENT[2], UI.ACCENT[3], 0.6)
	local function Thumb()
		local h, ch = sf:GetHeight(), child:GetHeight()
		local show = ch > h + 2
		track:SetShown(show); thumb:SetShown(show)
		if not show then return end
		local th = math.max(20, h * h / ch)
		local pos = sf:GetVerticalScroll() / math.max(1, ch - h)
		thumb:SetHeight(th)
		thumb:ClearAllPoints(); thumb:SetPoint("TOPRIGHT", sf, "TOPRIGHT", 0, -pos * (h - th))
	end
	function sf:Section()
		local s = CreateFrame("Frame", nil, child)
		local prev = self.sections[#self.sections]
		if prev then s:SetPoint("TOPLEFT", prev, "BOTTOMLEFT", 0, -6) else s:SetPoint("TOPLEFT") end
		s:SetPoint("RIGHT", child, "RIGHT", -6, 0)
		s:SetHeight(100)
		self.sections[#self.sections + 1] = s
		return s
	end
	-- alto de cada sección = hasta el recuadro más bajo
	function sf:Fit()
		local total = 0
		for _, s in ipairs(self.sections) do
			local top, low = s:GetTop(), nil
			if top then
				for _, k in ipairs({ s:GetChildren() }) do
					local b = k:IsShown() and k:GetBottom()
					if b and (not low or b < low) then low = b end
				end
			end
			if top and low then s:SetHeight(math.max(10, top - low + 4)) end
			total = total + s:GetHeight() + 6
		end
		child:SetHeight(math.max(1, total))
		Thumb()
	end
	sf:EnableMouseWheel(true)
	sf:SetScript("OnMouseWheel", function(self, delta)
		local max = math.max(0, child:GetHeight() - self:GetHeight())
		self:SetVerticalScroll(H.Clamp(self:GetVerticalScroll() - delta * 60, 0, max))
		Thumb()
	end)
	sf:SetScript("OnSizeChanged", function(self)
		child:SetWidth(math.max(10, self:GetWidth()))
		C_Timer.After(0, function() self:Fit() end)
	end)
	sf:HookScript("OnShow", function(self) C_Timer.After(0, function() self:Fit() end) end)
	return sf
end

-- Pestaña activa: texto en el color del tema, fondo teñido y una raya de acento abajo.
function UI.TabState(b, on)
	if not b.tabBar then
		b.tabTint = b:CreateTexture(nil, "BACKGROUND", nil, 3)
		b.tabTint:SetPoint("TOPLEFT", 1, -1); b.tabTint:SetPoint("BOTTOMRIGHT", -1, 1)
		b.tabBar = b:CreateTexture(nil, "OVERLAY")
		b.tabBar:SetPoint("BOTTOMLEFT", 1, 1); b.tabBar:SetPoint("BOTTOMRIGHT", -1, 1); b.tabBar:SetHeight(2)
	end
	local a, s = UI.ACCENT, UI.T.sel
	b.tabTint:SetColorTexture(a[1], a[2], a[3], 0.14)
	b.tabBar:SetColorTexture(a[1], a[2], a[3], 1)
	b.tabTint:SetShown(on); b.tabBar:SetShown(on)
	if on then b.text:SetTextColor(s[1], s[2], s[3]) else b.text:SetTextColor(0.7, 0.7, 0.7) end
end

-- Aviso flotante arriba de la pantalla, con una raya del color del tipo, que se desvanece solo.
-- kind: "ok", "warn", "error" o nada (informativo).
local toast
function UI.Toast(text, kind, secs)
	if not toast then
		toast = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
		toast:SetSize(340, 34)
		toast:SetPoint("TOP", 0, -120)
		toast:SetFrameStrata("FULLSCREEN_DIALOG")
		UI.Backdrop(toast, 0.95, 0.3, true)
		toast.bar = toast:CreateTexture(nil, "ARTWORK"); toast.bar:SetWidth(3)
		toast.bar:SetPoint("TOPLEFT", 4, -4); toast.bar:SetPoint("BOTTOMLEFT", 4, 4)
		toast.text = toast:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
		toast.text:SetPoint("LEFT", 14, 0); toast.text:SetPoint("RIGHT", -10, 0); toast.text:SetJustifyH("LEFT")
		local ag = toast:CreateAnimationGroup()
		local a = ag:CreateAnimation("Alpha"); a:SetFromAlpha(1); a:SetToAlpha(0); a:SetDuration(0.5)
		ag:SetScript("OnFinished", function() toast:Hide() end)
		toast.out = ag
	end
	local c = ({ ok = { 0.3, 0.9, 0.35 }, warn = { 1, 0.75, 0.2 }, error = { 1, 0.3, 0.3 } })[kind or ""] or UI.ACCENT
	toast.bar:SetColorTexture(c[1], c[2], c[3], 1)
	toast.text:SetText(text)
	toast:SetWidth(math.min(560, math.max(240, toast.text:GetUnboundedStringWidth() + 32)))
	toast.out:Stop(); toast:SetAlpha(1); toast:Show()
	UI.FadeIn(toast, 0.15)
	toast.seq = (toast.seq or 0) + 1
	local seq = toast.seq
	C_Timer.After(secs or 3, function() if toast.seq == seq then toast.out:Play() end end)
end

-- Etiquetas de estado: pastillas de color en fila («BiS», «Mejora», «Reservó»...).
-- row:Set({ { text, "rrggbb" }, ... }) las acomoda de izquierda a derecha; las que no entran se ocultan.
UI.BADGE = { green = "40ff40", blue = "80c0ff", gold = "ffd100", orange = "ff9933", red = "ff4040", grey = "999999", pink = "ff80ff" }
function UI.BadgeRow(parent, h)
	local row = CreateFrame("Frame", nil, parent)
	row:SetHeight(h or 14)
	row.pills = {}
	function row:Set(list)
		local x, W = 0, self:GetWidth()
		for i, b in ipairs(list or {}) do
			local p = self.pills[i]
			if not p then
				p = CreateFrame("Frame", nil, self, "BackdropTemplate")
				p:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
				p.text = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
				p.text:SetPoint("CENTER", 0, 0)
				self.pills[i] = p
			end
			local hex = b[2] or "cccccc"
			local r, g, bl = tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255
			p:SetBackdropColor(r, g, bl, 0.16)
			p:SetBackdropBorderColor(r, g, bl, 0.55)
			p.text:SetText(b[1]); p.text:SetTextColor(r, g, bl)
			local w = math.ceil(p.text:GetStringWidth()) + 10
			p:SetSize(w, self:GetHeight())
			p:ClearAllPoints(); p:SetPoint("LEFT", x, 0)
			p:SetShown(W <= 0 or x + w <= W)
			x = x + w + 4
		end
		for i = #(list or {}) + 1, #self.pills do self.pills[i]:Hide() end
	end
	return row
end

-- Deslizador con título arriba y el valor a la derecha. Con opts.autoAt, ese valor se
-- muestra como «Auto» y se guarda como nil. :Refresh() lo pone en el valor guardado.
function UI.Slider(parent, width, label, minV, maxV, step, get, set, opts)
	opts = opts or {}
	local h = CreateFrame("Frame", nil, parent)
	h:SetSize(width, 34)
	h.label = UI.Text(h, "GameFontHighlightSmall", label)
	h.label:SetPoint("TOPLEFT", 0, 0)
	h.value = UI.Text(h, "GameFontNormalSmall", "", "RIGHT")
	h.value:SetPoint("TOPRIGHT", 0, 0)
	local s = CreateFrame("Slider", nil, h, "BackdropTemplate")
	s:SetOrientation("HORIZONTAL")
	s:SetHeight(10)
	s:SetPoint("BOTTOMLEFT", 0, 4); s:SetPoint("BOTTOMRIGHT", 0, 4)
	UI.Backdrop(s, 0.6, 0.25)
	local thumb = s:CreateTexture(nil, "OVERLAY")
	thumb:SetSize(8, 14)
	thumb:SetColorTexture(UI.ACCENT[1], UI.ACCENT[2], UI.ACCENT[3], 0.95)
	s:SetThumbTexture(thumb)
	s:SetMinMaxValues(minV, maxV)
	s:SetValueStep(step)
	s:SetObeyStepOnDrag(true)
	h.slider = s
	local function Show(v)
		if opts.autoAt and v == opts.autoAt then h.value:SetText(L("Auto"))
		else h.value:SetText(opts.fmt and opts.fmt(v) or tostring(v)) end
	end
	s:SetScript("OnValueChanged", function(_, v)
		v = math.floor(v / step + 0.5) * step
		Show(v)
		if h.lock then return end
		set((opts.autoAt and v == opts.autoAt) and nil or v)
	end)
	s:EnableMouseWheel(true)
	s:SetScript("OnMouseWheel", function(self, d) self:SetValue(H.Clamp(self:GetValue() + d * step, minV, maxV)) end)
	function h:Refresh()
		local v = get()
		if v == nil then v = opts.autoAt or minV end
		self.lock = true
		s:SetValue(H.Clamp(v, minV, maxV))
		self.lock = nil
		Show(math.floor(H.Clamp(v, minV, maxV) / step + 0.5) * step)
	end
	h:Refresh()
	return h
end

-- Fuente del juego en otro tamaño (se crea una vez por base y tamaño).
local sizedFonts = {}
function UI.SizedFont(base, size)
	if not size then return base end
	local key = base .. size
	if not sizedFonts[key] then
		local src = _G[base]
		local f = CreateFont("GuildHubFont_" .. key)
		if src then f:CopyFontObject(src) end
		local file, _, flags = f:GetFont()
		if file then f:SetFont(file, size, flags or "") end
		sizedFonts[key] = f
	end
	return sizedFonts[key]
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

