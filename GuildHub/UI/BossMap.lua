-- GuildHub :: mapa del jefe
-- Un dibujo de posiciones por jefe dentro del plan del core (Cores → Asignaciones → Mapa):
-- marcas de banda, grupos, tanques, sanadores y textos sobre el mapa de la zona.
-- Se guarda en el plan (plan.map = { id = mapa, m = { {k, v, x, y}, ... } }) y lo ve todo el core.
local _, H = ...
local L = H.L
local UI = H.UI
local Plain = H.Plain

local M = {}
H.BossMap = M

local W, HH = 640, 440
local MAX = 60
local win

local PALETTE = {
	{ k = "i", v = 8 }, { k = "i", v = 7 }, { k = "i", v = 6 }, { k = "i", v = 5 },
	{ k = "i", v = 4 }, { k = "i", v = 3 }, { k = "i", v = 2 }, { k = "i", v = 1 },
	{ k = "g", v = "G1" }, { k = "g", v = "G2" }, { k = "g", v = "G3" }, { k = "g", v = "G4" },
	{ k = "g", v = "G5" }, { k = "g", v = "G6" }, { k = "g", v = "G7" }, { k = "g", v = "G8" },
	{ k = "r", v = "TANK" }, { k = "r", v = "HEALER" }, { k = "r", v = "MELEE" }, { k = "r", v = "RANGED" },
	{ k = "b", v = "BOSS" },
	-- flecha (v = grados, se gira con la rueda) y zonas de color (v = color + tamaño en px)
	{ k = "a", v = 0 }, { k = "z", v = "r60" }, { k = "z", v = "g60" }, { k = "z", v = "b60" },
}

local ARROW = "Interface\\Minimap\\MiniMap-QuestArrow"
local CIRCLE = "Interface\\CHARACTERFRAME\\TempPortraitAlphaMask"
local ZONE_COLOR = { r = { 1, 0.15, 0.1 }, g = { 0.2, 1, 0.3 }, b = { 0.25, 0.55, 1 } }

local function IconOf(k, v)
	if k == "i" then return "Interface\\TargetingFrame\\UI-RaidTargetingIcon_" .. v end
	if k == "r" then return H.Data.ROLE_ICON[v] end
	if k == "b" then return "Interface\\TargetingFrame\\UI-TargetingFrame-Skull" end
	if k == "a" then return ARROW end
	if k == "z" then return CIRCLE end
end

-- Zona: "r60" -> color, diámetro
local function ZoneOf(v)
	local c, n = tostring(v or ""):match("^(%a)(%d+)$")
	return ZONE_COLOR[c] or ZONE_COLOR.r, tonumber(n) or 60
end

-------------------------------------------------------------------------------
-- Mapas propios de cada jefe (Media\Maps, 1024x512 recortados a la proporción del lienzo).
-- «words»: palabras que reconocen al jefe en su nombre, en inglés o en castellano.
-------------------------------------------------------------------------------
local MAP_DIR = "Interface\\AddOns\\GuildHub\\Media\\Maps\\"
local MAPS = {
	{ raid = "La Cima Hyjal", list = {
		{ "hyjal_01", "Bandalar", { "bandalar" } },
		{ "hyjal_02", "Old Gloomlurker", { "gloomlurker" } },
		{ "hyjal_03", "Batallón Perdido en el Tiempo", { "batallon", "battalion", "time lost", "vaelorian", "basaltus", "astraea" } },
		{ "hyjal_04", "Sylvestris Dusksong", { "sylvestris", "dusksong", "stormwraith" } },
		{ "hyjal_05", "Anara Chillwind", { "anara", "chillwind" } },
		{ "hyjal_06", "Elder Minderel", { "minderel", "sylandris", "aelandra" } },
		{ "hyjal_07", "Rastreador Stillwind", { "stillwind" } },
		{ "hyjal_08", "Antiguo de la decadencia", { "decadencia", "ancient of decay" } },
		{ "hyjal_09", "Gharalis el Abisal", { "gharalis" } },
		{ "hyjal_10", "Kathris la Embrujada", { "kathris" } },
		{ "hyjal_11", "Consejo de Espinas", { "espinas", "thorns", "sendariel", "baelin", "starsong" } },
		{ "hyjal_12", "Nythus el Enredado en los Sueños", { "nythus" } },
		{ "hyjal_13", "El Rey Salvaje", { "rey salvaje", "wild king", "valdrus" } },
	} },
	{ raid = "Barrow Deeps", list = {
		{ "barrow_01", "Chillhowl", { "chillhowl" } },
		{ "barrow_02", "Pozo del Dolor", { "pozo del dolor", "well of sorrow" } },
		{ "barrow_03", "Amethrax", { "amethrax" } },
		{ "barrow_04", "Khalith la Tejedora de Rasgos", { "khalith", "arrax" } },
		{ "barrow_05", "Elder Tangleclaw", { "tangleclaw" } },
		{ "barrow_06", "Ravus y Darlissa", { "ravus", "darlissa" } },
		{ "barrow_07", "Del'lynar Songwood", { "del lynar", "dellynar", "songwood" } },
		{ "barrow_08", "Sonya Darkhallow", { "sonya", "darkhallow" } },
		{ "barrow_09", "Umbrinoth", { "umbrinoth" } },
	} },
	{ raid = "Guarida de Onyxia", list = {
		{ "ony_01", "Onyxia", { "onyxia" } },
	} },
}
M.BOSSES = MAPS   -- lista fija de jefes por banda (el planificador la usa)
local MAP_BY_KEY = {}
for _, z in ipairs(MAPS) do for _, m in ipairs(z.list) do MAP_BY_KEY[m[1]] = m end end

-- minúsculas, sin tildes y sin signos (para comparar nombres de jefes)
local ACCENTS = { ["á"] = "a", ["é"] = "e", ["í"] = "i", ["ó"] = "o", ["ú"] = "u", ["ü"] = "u", ["ñ"] = "n",
	["Á"] = "a", ["É"] = "e", ["Í"] = "i", ["Ó"] = "o", ["Ú"] = "u", ["Ü"] = "u", ["Ñ"] = "n" }
local function Norm(s)
	s = tostring(s or "")
	for k, v in pairs(ACCENTS) do s = s:gsub(k, v) end
	return " " .. s:lower():gsub("[^a-z0-9]+", " ") .. " "
end

-- Mapa propio que corresponde a un jefe por su nombre (o nil).
function M.MapFor(bossName)
	local n = Norm(bossName)
	for _, z in ipairs(MAPS) do
		for _, m in ipairs(z.list) do
			for _, w in ipairs(m[3]) do
				if n:find(Norm(w), 1, true) then return m[1] end
			end
		end
	end
end

-- Opciones del selector de fondo.
local function BgItems()
	local items = {
		{ value = false, text = L("Automático (según el jefe)") },
		{ value = "none", text = L("Mapa de la zona o cuadrícula") },
	}
	for _, z in ipairs(MAPS) do
		items[#items + 1] = { header = true, text = L(z.raid), value = "#" .. z.raid }
		for _, m in ipairs(z.list) do items[#items + 1] = { value = m[1], text = L(m[2]), indent = true } end
	end
	return items
end

-------------------------------------------------------------------------------
-- Fondo: el mapa propio del jefe, el mapa de la zona (si el cliente lo da) o una cuadrícula.
-------------------------------------------------------------------------------
local function DrawBackground(c, mapID, img)
	c.tiles = c.tiles or {}
	for _, t in ipairs(c.tiles) do t:Hide() end
	if c.img then c.img:Hide() end
	c.grid:SetShown(true)
	if img and MAP_BY_KEY[img] then
		if not c.img then
			c.img = c:CreateTexture(nil, "BACKGROUND", nil, 1)
			c.img:SetAllPoints()
		end
		c.img:SetTexture(MAP_DIR .. img)
		c.img:Show()
		c.grid:SetShown(false)
		return true
	end
	if not mapID or not (C_Map and C_Map.GetMapArtLayers and C_Map.GetMapArtLayerTextures) then return false end
	local ok, layers = pcall(C_Map.GetMapArtLayers, mapID)
	local layer = ok and type(layers) == "table" and layers[1]
	if type(layer) ~= "table" then return false end
	local ok2, textures = pcall(C_Map.GetMapArtLayerTextures, mapID, 1)
	if not ok2 or type(textures) ~= "table" or #textures == 0 then return false end
	local lw, lh = Plain(layer.layerWidth), Plain(layer.layerHeight)
	local tw, th = Plain(layer.tileWidth), Plain(layer.tileHeight)
	if not (lw and lh and tw and th) or lw <= 0 or lh <= 0 then return false end
	local cols = math.ceil(lw / tw)
	local sx, sy = W / lw, HH / lh
	for i, tex in ipairs(textures) do
		local t = c.tiles[i]
		if not t then t = c:CreateTexture(nil, "BACKGROUND", nil, 1); c.tiles[i] = t end
		local col, row = (i - 1) % cols, math.floor((i - 1) / cols)
		t:ClearAllPoints()
		t:SetPoint("TOPLEFT", col * tw * sx, -row * th * sy)
		t:SetSize(tw * sx, th * sy)
		t:SetTexture(tex)
		t:Show()
	end
	c.grid:SetShown(false)
	return true
end

-------------------------------------------------------------------------------
-- Marcadores
-------------------------------------------------------------------------------
local function Place(m, mk)
	m:ClearAllPoints()
	m:SetPoint("CENTER", win.canvas, "TOPLEFT", mk[3] * W, -mk[4] * HH)
end

local function MarkerFrame(i)
	local c = win.canvas
	c.marks = c.marks or {}
	local m = c.marks[i]
	if m then return m end
	m = CreateFrame("Button", nil, c)
	m:SetSize(26, 26)
	m:SetFrameLevel(c:GetFrameLevel() + 5)
	m.icon = m:CreateTexture(nil, "ARTWORK"); m.icon:SetAllPoints()
	m.text = m:CreateFontString(nil, "OVERLAY", "GameFontNormal"); m.text:SetPoint("CENTER")
	m.text:SetShadowOffset(1, -1)
	m:RegisterForClicks("RightButtonUp")
	m:RegisterForDrag("LeftButton")
	m:SetScript("OnDragStart", function(self)
		if not win.editable then return end
		self.dragging = true
		self:SetScript("OnUpdate", function(s)
			local x, y = GetCursorPosition()
			local scale = c:GetEffectiveScale()
			local left, top = c:GetLeft(), c:GetTop()
			local nx = H.Clamp((x / scale - left) / W, 0, 1)
			local ny = H.Clamp((top - y / scale) / HH, 0, 1)
			s.mk[3], s.mk[4] = nx, ny
			Place(s, s.mk)
		end)
	end)
	m:SetScript("OnDragStop", function(self)
		self:SetScript("OnUpdate", nil)
		self.dragging = false
		win.dirty = true
	end)
	m:SetScript("OnClick", function(self)
		if not win.editable then return end
		for j, mk in ipairs(win.map.m) do
			if mk == self.mk then table.remove(win.map.m, j) break end
		end
		win.dirty = true
		M.Redraw()
	end)
	m:SetScript("OnEnter", function(self)
		if not win.editable then return end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText(L("Arrastrá para mover · Clic derecho: quitar"))
		if self.mk and self.mk[1] == "a" then GameTooltip:AddLine(L("Rueda del ratón: girar la flecha"), 0.7, 0.7, 0.7)
		elseif self.mk and self.mk[1] == "z" then GameTooltip:AddLine(L("Rueda del ratón: agrandar o achicar la zona"), 0.7, 0.7, 0.7) end
		GameTooltip:Show()
	end)
	m:SetScript("OnLeave", function() GameTooltip:Hide() end)
	-- rueda: girar flechas de a 45° y cambiar el tamaño de las zonas
	m:EnableMouseWheel(true)
	m:SetScript("OnMouseWheel", function(self, delta)
		if not win.editable or not self.mk then return end
		local mk = self.mk
		if mk[1] == "a" then
			mk[2] = ((tonumber(mk[2]) or 0) + (delta > 0 and 45 or -45)) % 360
		elseif mk[1] == "z" then
			local c = tostring(mk[2]):match("^(%a)") or "r"
			local _, d = ZoneOf(mk[2])
			mk[2] = c .. math.max(20, math.min(300, d + (delta > 0 and 10 or -10)))
		else
			return
		end
		win.dirty = true
		M.Redraw()
	end)
	c.marks[i] = m
	return m
end

function M.Redraw()
	if not win then return end
	local c = win.canvas
	for _, m in ipairs(c.marks or {}) do m:Hide() end
	for i, mk in ipairs(win.map.m) do
		local m = MarkerFrame(i)
		m.mk = mk
		local icon = IconOf(mk[1], mk[2])
		m.icon:SetRotation(0); m.icon:SetVertexColor(1, 1, 1, 1)
		m:SetFrameLevel(c:GetFrameLevel() + (mk[1] == "z" and 3 or 5))   -- las zonas quedan debajo
		if mk[1] == "z" then
			local col, d = ZoneOf(mk[2])
			m.icon:SetTexture(icon); m.icon:Show(); m.text:SetText("")
			m.icon:SetVertexColor(col[1], col[2], col[3], 0.35)
			m:SetSize(d, d)
		elseif mk[1] == "a" then
			m.icon:SetTexture(icon); m.icon:Show(); m.text:SetText("")
			m.icon:SetRotation(-math.rad(tonumber(mk[2]) or 0))
			m:SetSize(34, 34)
		elseif icon then
			m.icon:SetTexture(icon); m.icon:Show(); m.text:SetText("")
			m:SetSize(mk[1] == "b" and 34 or 26, mk[1] == "b" and 34 or 26)
		else
			m.icon:Hide()
			m.text:SetText(mk[1] == "g" and ("|cffffd100" .. tostring(mk[2]) .. "|r") or ("|cffffffff" .. tostring(mk[2]) .. "|r"))
			m:SetSize(math.max(26, m.text:GetStringWidth() + 6), 20)
		end
		Place(m, mk)
		m:Show()
	end
	win.count:SetText(("%d/%d"):format(#win.map.m, MAX))
	win.save:SetEnabled(win.editable and win.dirty and true or false)
end

local function Add(k, v)
	if not win.editable then return end
	if #win.map.m >= MAX then H.Print(L("Máximo %d marcas por mapa."), MAX) return end
	-- cada uno aparece un poco corrido para que no queden encimados
	local n = #win.map.m
	table.insert(win.map.m, { k, v, 0.5 + ((n % 5) - 2) * 0.04, 0.5 + (math.floor(n / 5) % 5 - 2) * 0.05 })
	win.dirty = true
	M.Redraw()
end

-------------------------------------------------------------------------------
-- Ventana
-------------------------------------------------------------------------------
local function Build()
	local w = UI.Window("GuildHubBossMap", L("Mapa del jefe"), W + 196, HH + 92)
	w.icon:SetTexture("Interface\\Icons\\INV_Misc_Map_01")
	-- pestaña «Mapa»: todo lo del dibujo va en este contenedor
	local mp = CreateFrame("Frame", nil, w)
	mp:SetAllPoints()
	w.mapPane = mp
	local c = CreateFrame("Frame", nil, mp, "BackdropTemplate")
	c:SetSize(W, HH)
	c:SetPoint("TOPLEFT", 10, -36)
	UI.Backdrop(c, 0.9, 0.3)
	c.grid = CreateFrame("Frame", nil, c)
	c.grid:SetAllPoints()
	for i = 1, 15 do
		local t = c.grid:CreateTexture(nil, "BACKGROUND", nil, 2)
		t:SetColorTexture(1, 1, 1, 0.05)
		t:SetPoint("TOPLEFT", i * W / 16, 0); t:SetSize(1, HH)
	end
	for i = 1, 10 do
		local t = c.grid:CreateTexture(nil, "BACKGROUND", nil, 2)
		t:SetColorTexture(1, 1, 1, 0.05)
		t:SetPoint("TOPLEFT", 0, -i * HH / 11); t:SetSize(W, 1)
	end
	w.canvas = c

	-- paleta
	local px = W + 22
	local pt = UI.Text(mp, "GameFontNormal", L("Agregar")); pt:SetPoint("TOPLEFT", px, -38)
	w.pal = {}
	for i, p in ipairs(PALETTE) do
		local b = CreateFrame("Button", nil, mp, "BackdropTemplate")
		b:SetSize(36, 30)
		UI.Backdrop(b, 0.6, 0.2)
		local col, row = (i - 1) % 4, math.floor((i - 1) / 4)
		b:SetPoint("TOPLEFT", px + col * 40, -58 - row * 34)
		local icon = IconOf(p.k, p.v)
		if icon then
			local t = b:CreateTexture(nil, "ARTWORK"); t:SetSize(22, 22); t:SetPoint("CENTER"); t:SetTexture(icon)
			if p.k == "z" then local col = ZoneOf(p.v); t:SetVertexColor(col[1], col[2], col[3], 0.7) end
			if p.k == "a" or p.k == "z" then
				b:SetScript("OnEnter", function(self)
					GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
					GameTooltip:SetText(p.k == "a" and L("Flecha (rueda del ratón para girarla)") or L("Zona (rueda del ratón para el tamaño)"))
					GameTooltip:Show()
				end)
				b:SetScript("OnLeave", function() GameTooltip:Hide() end)
			end
		else
			local t = b:CreateFontString(nil, "OVERLAY", "GameFontNormal"); t:SetPoint("CENTER"); t:SetText(p.v)
		end
		b:SetScript("OnClick", function() Add(p.k, p.v) end)
		w.pal[i] = b
	end
	local ly = -58 - math.ceil(#PALETTE / 4) * 34
	w.txt = UI.Edit(mp, 120, 22, { max = 24, onEnter = function(t) t = H.Trim(t); if t ~= "" then Add("t", t); w.txt:SetText("") end end })
	w.txt:SetPoint("TOPLEFT", px, ly)
	w.txtAdd = UI.Button(mp, "+", 30, 22, function() local t = H.Trim(w.txt:GetText()); if t ~= "" then Add("t", t); w.txt:SetText("") end end, L("Agrega un texto al mapa (por ejemplo «Fuego acá» o un nombre)."))
	w.txtAdd:SetPoint("LEFT", w.txt, "RIGHT", 4, 0)
	w.here = UI.Button(mp, L("Usar el mapa donde estoy"), 160, 22, function()
		local id = C_Map and C_Map.GetBestMapForUnit and Plain(C_Map.GetBestMapForUnit("player"))
		if not id then H.Print(L("El juego no da el mapa de esta zona.")) return end
		w.map.id = id
		w.map.img = "none"   -- elegir la zona deja de lado el mapa propio del jefe
		w.dirty = true
		w.bg:Refresh()
		if not M.DrawCurrent() then H.Print(L("Este mapa no tiene dibujo: queda la cuadrícula.")) end
		M.Redraw()
	end, L("Pone de fondo el mapa de la zona en la que estás parado (entrá a la banda y párate en la sala del jefe)."))
	w.here:SetPoint("TOPLEFT", px, ly - 32)
	w.clear = UI.Button(mp, L("Borrar todo"), 160, 22, function()
		UI.Confirm(L("¿Borrar todas las marcas del mapa?"), function() wipe(w.map.m); w.dirty = true; M.Redraw() end)
	end)
	w.clear:SetPoint("TOPLEFT", px, ly - 58)
	w.count = UI.Text(mp, "GameFontDisableSmall"); w.count:SetPoint("TOPLEFT", px, ly - 88)

	-- fondo: el mapa propio del jefe (automático por su nombre) u otro elegido a mano
	local bt = UI.Text(mp, "GameFontNormal", L("Fondo")); bt:SetPoint("TOPLEFT", px, ly - 110)
	w.bg = UI.Dropdown(mp, 160, BgItems, function() return w.map and w.map.img or false end, function(v)
		if not w.editable then return end
		w.map.img = v or nil
		w.dirty = true
		M.DrawCurrent()
		M.Redraw()
	end)
	w.bg:SetPoint("TOPLEFT", px, ly - 128)

	w.save = UI.Button(mp, L("Guardar mapa"), 120, 24, function()
		if w.onSave then w.onSave(w.map) end
		w.dirty = false
		M.Redraw()
	end)
	w.save:SetPoint("BOTTOMRIGHT", -10, 10)
	w.hint = UI.Text(mp, "GameFontDisableSmall")
	w.hint:SetPoint("BOTTOMLEFT", 12, 16); w.hint:SetPoint("RIGHT", w.save, "LEFT", -10, 0); w.hint:SetJustifyH("LEFT")
	w:HookScript("OnHide", function()
		if w.dirty and w.editable then H.Print(L("El mapa tiene cambios sin guardar.")) end
	end)
	return w
end

-- Dibuja el fondo que corresponde: el elegido, o el del jefe si está en automático.
function M.DrawCurrent()
	if not win then return false end
	local img = win.map.img
	if img == "none" then img = nil elseif not img then img = M.MapFor(win.boss) end
	return DrawBackground(win.canvas, win.map.id, img)
end

-- plan: el plan del jefe; editable: si puede cambiarlo; onSave(map): guarda el plan.
function M.Show(plan, title, editable, onSave)
	win = win or Build()
	local src = plan and plan.map or {}
	win.map = { id = src.id, img = src.img, m = {} }
	win.boss = title
	for _, mk in ipairs(src.m or {}) do win.map.m[#win.map.m + 1] = { mk[1], mk[2], tonumber(mk[3]) or 0.5, tonumber(mk[4]) or 0.5 } end
	win.editable = editable and true or false
	win.onSave = onSave
	win.dirty = false
	win.title:SetText((L("Mapa: %s")):format(title or "?"))
	M.DrawCurrent()
	win.bg:Refresh(); win.bg:SetEnabled(win.editable)
	for _, b in ipairs(win.pal) do b:SetEnabled(win.editable); b:SetAlpha(win.editable and 1 or 0.4) end
	win.txt:SetShown(win.editable); win.txtAdd:SetShown(win.editable); win.here:SetShown(win.editable); win.clear:SetShown(win.editable)
	win.save:SetShown(win.editable)
	win.hint:SetText(win.editable and L("Clic en la paleta para agregar, arrastrá para ubicar y clic derecho para quitar. Guardá para compartirlo con el core.")
		or L("Sólo lectura: lo editan los oficiales del core."))
	win:Show()
	M.Redraw()
end

-- Las guías tienen su propia sección; esto queda por compatibilidad.
function M.OpenGuide(key, tab)
	if H.BossGuide and H.BossGuide.Open then H.BossGuide.Open(key, tab) end
end
