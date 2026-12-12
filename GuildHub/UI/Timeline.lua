-- GuildHub :: línea de tiempo de un jugador (datos de GuildHub Logs)
--
-- Carriles: casteos (con barra de lanzamiento y fallidos), daño, sanación y escudos,
-- daño recibido, recurso (maná/energía), procs y beneficios, perjuicios sobre enemigos.
-- Abajo, la lista completa de eventos del tramo visible. Rueda: mover; Ctrl+rueda: zoom.
local _, H = ...
local L = H.L
local UI = H.UI

local TL = {}
H.Timeline = TL

local LABEL_W = 150
local ROW_BUFF = 13
local SPANS = {
	{ value = 20, text = "20 s" }, { value = 45, text = "45 s" }, { value = 90, text = "1:30" },
	{ value = 180, text = "3:00" }, { value = 0, text = "Todo el combate" },
}
H.LT(SPANS)

local KINDS = {
	C = { "Casteo", "ffd100" }, S = { "Empieza a castear", "bbaa66" }, F = { "Casteo fallido", "ff6060" },
	D = { "Daño", "ff9040" }, M = { "Fallo", "ff6060" }, H = { "Sanación", "50e070" }, A = { "Escudo", "70c8ff" },
	B = { "Gana", "80b0ff" }, b = { "Pierde", "6080a0" }, G = { "Aplica", "c080ff" }, g = { "Expira", "806090" },
	T = { "Recibe", "ff5050" }, I = { "Interrumpe", "ffffff" }, X = { "Disipa", "ffffff" }, E = { "Recurso", "60a0ff" },
	K = { "Muere", "ff2020" },
}
H.LT(KINDS)

local FILTERS = {
	{ value = "all", text = "Todos los eventos" },
	{ value = "cast", text = "Casteos" },
	{ value = "dmg", text = "Daño hecho" },
	{ value = "heal", text = "Sanación y escudos" },
	{ value = "aura", text = "Procs y beneficios" },
	{ value = "debuff", text = "Perjuicios" },
	{ value = "taken", text = "Daño recibido" },
}
H.LT(FILTERS)
local FILTER_KINDS = {
	cast = { C = true, S = true, F = true, I = true, X = true, K = true }, dmg = { D = true, M = true, K = true },
	heal = { H = true, A = true, K = true }, aura = { B = true, b = true, K = true }, debuff = { G = true, g = true, K = true },
	taken = { T = true, E = true, K = true },
}

local function FmtTime(s)
	s = math.max(0, s or 0)
	local m = math.floor(s / 60)
	return ("%d:%04.1f"):format(m, s - m * 60)
end

local function Icon(id)
	return id and id > 0 and C_Spell and C_Spell.GetSpellTexture and H.Plain(C_Spell.GetSpellTexture(id)) or "Interface\\Icons\\INV_Misc_QuestionMark"
end

-------------------------------------------------------------------------------
-- Lectura de la línea de tiempo guardada (se arma una vez por jugador)
-------------------------------------------------------------------------------
function TL.Parse(pull, name)
	pull._tl = pull._tl or {}
	local cached = pull._tl[name]
	if cached ~= nil then return cached or nil end
	local list = H.Logs.Events(pull, name)
	if not list or #list == 0 then pull._tl[name] = false return nil end
	local dur = pull.dur or 0
	local d = { ev = {}, power = {}, dur = dur, hasD = false, hasH = false, hasT = false }
	local buffs, debuffs = {}, {}
	local function Track(map, id, t, start, refresh)
		local b = map[id]
		if not b then b = { id = id, iv = {}, n = 0, up = 0, cnt = 0 }; map[id] = b end
		if start then
			b.n = b.n + 1
			if not refresh then
				b.cnt = b.cnt + 1
				if b.cnt == 1 then b.open = t end
			elseif b.cnt == 0 then
				b.cnt, b.open = 1, t
			end
		else
			if b.cnt > 0 then b.cnt = b.cnt - 1 end
			if b.cnt == 0 then
				local s = b.open or 0
				b.iv[#b.iv + 1] = { s, t }
				b.up = b.up + (t - s)
				b.open = nil
			end
		end
	end
	d.ev = list
	for _, e in ipairs(list) do
		local k = e.k
		if k == "D" then d.hasD = true
		elseif k == "H" or k == "A" then d.hasH = true
		elseif k == "T" then d.hasT = true
		elseif k == "C" and e.y then d.power[#d.power + 1] = e
		elseif k == "B" or k == "b" then Track(buffs, e.id, e.t, k == "B", e.ref or e.dose)
		elseif k == "G" or k == "g" then Track(debuffs, e.id, e.t, k == "G", e.ref or e.dose) end
	end
	local function Rows(map)
		local out = {}
		for _, b in pairs(map) do
			if b.open then b.iv[#b.iv + 1] = { b.open, dur }; b.up = b.up + (dur - b.open); b.open = nil end
			if #b.iv > 0 then out[#out + 1] = b end
		end
		-- primero lo que más veces se activó (los procs), después lo que más duró
		table.sort(out, function(x, y) if x.n ~= y.n then return x.n > y.n end return x.up > y.up end)
		return out
	end
	d.buffs, d.debuffs = Rows(buffs), Rows(debuffs)
	pull._tl[name] = d
	return d
end

-------------------------------------------------------------------------------
-- Texto de un evento (lista y descripción emergente)
-------------------------------------------------------------------------------
local function EventText(pull, e)
	local kind = KINDS[e.k] or { e.k, "ffffff" }
	local spell = e.id > 0 and H.Logs.SpellName(pull, e.id) or ""
	local amount, other = "", ""
	if e.k == "D" or e.k == "H" or e.k == "A" or e.k == "T" or e.k == "E" then
		amount = ((e.k == "T") and "-" or "+") .. H.Abbrev(e.a) .. (e.crit and " |cffffd100*|r" or "")
	end
	local tags = {}
	local stacks = (type(e.dose) == "number") and (" " .. (L("(%s acumulaciones)")):format(e.dose)) or ""
	if e.k == "D" or e.k == "H" or e.k == "A" then
		if e.per then tags[#tags + 1] = L("periódico") end
		if e.pet then tags[#tags + 1] = L("mascota") end
		if e.abs and e.k == "D" then tags[#tags + 1] = L("absorbido") end
		if e.k == "H" and e.y then tags[#tags + 1] = (L("sobresan. %s")):format(H.Abbrev(e.y)) end
		other = (e.x and ("» " .. e.x) or "")
	elseif e.k == "M" then
		other = (e.s or "") .. (e.x and (" » " .. e.x) or "")
		if e.pet then tags[#tags + 1] = L("mascota") end
	elseif e.k == "T" then
		other = (e.x and (L("de ") .. e.x) or "") .. (e.y and ("  " .. (L("vida %d%%")):format(e.y)) or "")
	elseif e.k == "C" then
		other = (e.x and ("» " .. e.x) or "") .. (e.y and ("  " .. (L("recurso %d%%")):format(e.y)) or "")
	elseif e.k == "F" then
		other = e.s or ""
	elseif e.k == "B" or e.k == "b" then
		other = (e.x and (L("de ") .. e.x) or "") .. (e.ref and (" " .. L("(renovado)")) or stacks)
	elseif e.k == "G" or e.k == "g" then
		other = (e.x and ("» " .. e.x) or "") .. (e.ref and (" " .. L("(renovado)")) or stacks)
	elseif e.k == "I" or e.k == "X" then
		other = (e.x and ("» " .. e.x) or "") .. (e.y and ("  " .. L("con ") .. H.Logs.SpellName(pull, e.y)) or "")
	elseif e.k == "E" then
		other = e.x and (L("de ") .. e.x) or ""
	end
	if #tags > 0 then other = other .. "  |cff999999(" .. table.concat(tags, ", ") .. ")|r" end
	return ("|cff%s%s|r"):format(kind[2], kind[1]), spell, amount, other
end

-------------------------------------------------------------------------------
-- Construcción
-------------------------------------------------------------------------------
function TL.Create(parent)
	local f = CreateFrame("Frame", nil, parent)
	f:SetAllPoints()
	f.span, f.t0, f.filter = 45, 0, "all"

	-- barra superior: ventana visible, desplazamiento y filtro de la lista
	local spanLabel = UI.Text(f, "GameFontNormalSmall", L("Ventana:"))
	spanLabel:SetPoint("TOPLEFT", 4, -6)
	f.spanD = UI.Dropdown(f, 130, function() return SPANS end, function() return f.span end, function(v) f.span = v; f:Draw() end)
	f.spanD:SetPoint("LEFT", spanLabel, "RIGHT", 6, 0)
	local bar = CreateFrame("Slider", nil, f, "BackdropTemplate")
	bar:SetOrientation("HORIZONTAL")
	bar:SetHeight(10)
	bar:SetPoint("LEFT", f.spanD, "RIGHT", 14, 0); bar:SetWidth(360)
	UI.Backdrop(bar, 0.6, 0.15)
	local thumb = bar:CreateTexture(nil, "OVERLAY")
	thumb:SetColorTexture(UI.ACCENT[1], UI.ACCENT[2], UI.ACCENT[3], 0.9); thumb:SetSize(30, 10)
	bar:SetThumbTexture(thumb)
	bar:SetMinMaxValues(0, 0); bar:SetValue(0)
	bar:SetScript("OnValueChanged", function(_, v) if not f.lockBar then f.t0 = v; f:Draw(true) end end)
	f.bar = bar
	f.help = UI.Text(f, "GameFontDisableSmall", L("Rueda: mover · Ctrl+rueda: zoom"))
	f.help:SetPoint("LEFT", bar, "RIGHT", 12, 0)

	-- zona del gráfico
	local graph = CreateFrame("Frame", nil, f)
	graph:SetPoint("TOPLEFT", 0, -26); graph:SetPoint("RIGHT")
	graph:SetHeight(320)
	f.graph = graph
	local labels = CreateFrame("Frame", nil, graph)
	labels:SetPoint("TOPLEFT"); labels:SetPoint("BOTTOMLEFT"); labels:SetWidth(LABEL_W)
	f.labels = labels
	local plot = CreateFrame("Frame", nil, graph)
	plot:SetPoint("TOPLEFT", LABEL_W, 0); plot:SetPoint("BOTTOMRIGHT", -6, 0)
	local bg = plot:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints(); bg:SetColorTexture(0, 0, 0, 0.25)
	f.plot = plot
	f.tex, f.texN, f.fs, f.fsN, f.lfs, f.lfsN = {}, 0, {}, 0, {}, 0

	-- cursor y descripción emergente
	local over = CreateFrame("Frame", nil, plot)
	over:SetAllPoints()
	over:EnableMouse(true)
	over:EnableMouseWheel(true)
	local cursor = over:CreateTexture(nil, "OVERLAY")
	cursor:SetColorTexture(1, 1, 1, 0.5); cursor:SetWidth(1)
	cursor:SetPoint("TOP"); cursor:SetPoint("BOTTOM"); cursor:Hide()
	f.cursor = cursor
	over:SetScript("OnLeave", function() cursor:Hide(); GameTooltip:Hide(); f.hoverX = nil end)
	over:SetScript("OnUpdate", function(self)
		if not self:IsMouseOver() or not f.data then return end
		local x = GetCursorPosition() / self:GetEffectiveScale() - self:GetLeft()
		if f.hoverX and math.abs(f.hoverX - x) < 1 then return end
		f.hoverX = x
		cursor:ClearAllPoints(); cursor:SetPoint("TOPLEFT", x, 0); cursor:SetPoint("BOTTOMLEFT", x, 0); cursor:Show()
		f:Tooltip(self, x)
	end)
	over:SetScript("OnMouseWheel", function(_, delta)
		if not f.data then return end
		local span = f:Span()
		if IsControlKeyDown() then
			local order = { 20, 45, 90, 180, 0 }
			local idx = 5
			for i, v in ipairs(order) do if v == f.span then idx = i end end
			idx = H.Clamp(idx - delta, 1, #order)
			f.span = order[idx]
			f.spanD:Refresh()
		else
			f.t0 = f.t0 - delta * span * 0.25
		end
		f:Draw()
	end)

	-- lista de eventos del tramo visible
	local listTop = UI.Text(f, "GameFontNormalSmall", L("Eventos del tramo visible"))
	listTop:SetPoint("TOPLEFT", graph, "BOTTOMLEFT", 4, -8)
	f.filterD = UI.Dropdown(f, 190, function() return FILTERS end, function() return f.filter end, function(v) f.filter = v; f:FillList() end)
	f.filterD:SetPoint("TOPRIGHT", graph, "BOTTOMRIGHT", -6, -2)
	f.count = UI.Text(f, "GameFontDisableSmall")
	f.count:SetPoint("RIGHT", f.filterD, "LEFT", -10, 0)
	local cols = { { "t", 50, "RIGHT" }, { "k", 110 }, { "s", 230 }, { "a", 80, "RIGHT" }, { "o", 380 } }
	f.list = UI.List(f, 16, function(row)
		row.cells = {}
		local x = 4
		for i, c in ipairs(cols) do
			local fs = UI.Text(row, "GameFontHighlightSmall", nil, c[3] or "LEFT")
			fs:SetPoint("LEFT", x, 0); fs:SetWidth(c[2]); fs:SetWordWrap(false)
			row.cells[i] = fs
			x = x + c[2] + 8
		end
		row:SetScript("OnClick", function(self)
			local e = self.item and self.item.e
			if not e then return end
			local span = f:Span()
			f.t0 = e.t - span / 2
			f:Draw()
		end)
	end, function(row, it)
		local e = it.e
		local kind, spell, amount, other = EventText(f.pull, e)
		row.cells[1]:SetText(FmtTime(e.t))
		row.cells[2]:SetText(kind)
		row.cells[3]:SetText(e.id > 0 and ("|T%s:12|t %s"):format(Icon(e.id), spell) or spell)
		row.cells[4]:SetText(amount)
		row.cells[5]:SetText(other)
	end)
	f.list:SetPoint("TOPLEFT", graph, "BOTTOMLEFT", 0, -26); f.list:SetPoint("BOTTOMRIGHT")

	f.empty = UI.Text(f, "GameFontDisable", "", "CENTER")
	f.empty:SetPoint("CENTER"); f.empty:SetWidth(640)

	f:SetScript("OnSizeChanged", function() if f:IsVisible() then f:Draw() end end)

	---------------------------------------------------------------------------
	-- Piezas reutilizables
	---------------------------------------------------------------------------
	function f:Tex(layer)
		self.texN = self.texN + 1
		local t = self.tex[self.texN]
		if not t then t = self.plot:CreateTexture(nil, "ARTWORK"); self.tex[self.texN] = t end
		t:SetDrawLayer(layer or "ARTWORK")
		t:ClearAllPoints(); t:SetTexCoord(0, 1, 0, 1); t:SetVertexColor(1, 1, 1, 1); t:SetAlpha(1); t:Show()
		return t
	end
	function f:Bar(x, y, w, h, r, g, b, a)
		local t = self:Tex()
		t:SetColorTexture(r, g, b, a or 1)
		t:SetPoint("TOPLEFT", self.plot, "TOPLEFT", x, -y)
		t:SetSize(math.max(1, w), math.max(1, h))
		return t
	end
	function f:IconAt(id, x, y, size)
		local t = self:Tex("OVERLAY")
		t:SetTexture(Icon(id))
		t:SetTexCoord(0.08, 0.92, 0.08, 0.92)
		t:SetPoint("TOPLEFT", self.plot, "TOPLEFT", x - size / 2, -y)
		t:SetSize(size, size)
		return t
	end
	function f:Text(parent, x, y, text, justify, pool)
		local key, nKey = pool or "fs", (pool or "fs") .. "N"
		self[nKey] = self[nKey] + 1
		local fs = self[key][self[nKey]]
		if not fs then fs = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); self[key][self[nKey]] = fs end
		fs:ClearAllPoints()
		fs:SetJustifyH(justify or "LEFT")
		fs:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y)
		fs:SetText(text); fs:SetWordWrap(false); fs:SetWidth(0)
		fs:Show()
		return fs
	end

	function f:Span()
		local dur = self.data and self.data.dur or 0
		local span = (self.span and self.span > 0) and math.min(self.span, dur) or dur
		return math.max(span, 1)
	end

	function f:SetSource(pull, name)
		if self.pull ~= pull or self.name ~= name then self.t0 = 0 end
		self.pull, self.name = pull, name
		self.data = pull and name and TL.Parse(pull, name) or nil
		self:Draw()
	end

	---------------------------------------------------------------------------
	-- Dibujo
	---------------------------------------------------------------------------
	function f:Draw(fromSlider)
		self.texN, self.fsN, self.lfsN = 0, 0, 0
		local d = self.data
		self.empty:SetShown(not d)
		self.graph:SetShown(d ~= nil); self.list:SetShown(d ~= nil); self.filterD:SetShown(d ~= nil)
		if not d then
			if self.pull and self.pull.shared then
				self.empty:SetText((L("Este intento lo compartió %s: al gremio llega el resumen, sin la línea de tiempo.\nLa línea de tiempo y la rotación quedan sólo en la PC de quien procesó el registro.")):format(H.Short(self.pull.by or "?")))
			else
				self.empty:SetText(L("Este intento no tiene la línea de tiempo completa de este jugador.\nProcesá el registro con la versión nueva de GuildHub Logs (o aumentá «Con línea de tiempo completa») y guardá de nuevo."))
			end
			for _, t in ipairs(self.tex) do t:Hide() end
			for _, s in ipairs(self.fs) do s:Hide() end
			for _, s in ipairs(self.lfs) do s:Hide() end
			return
		end
		local W, Hh = self.plot:GetWidth(), self.graph:GetHeight()
		if not W or W < 50 then return end
		local span = self:Span()
		self.t0 = H.Clamp(self.t0 or 0, 0, math.max(0, d.dur - span))
		local t0, t1 = self.t0, self.t0 + span
		if not fromSlider then
			self.lockBar = true
			self.bar:SetMinMaxValues(0, math.max(0, d.dur - span))
			self.bar:SetValue(t0)
			self.lockBar = false
		end
		self.hoverX = nil
		self.bar:SetShown(d.dur > span)
		local function X(t) return (t - t0) / span * W end

		-- regla de tiempo
		local step = 1
		for _, s in ipairs({ 1, 2, 5, 10, 15, 30, 60, 120 }) do step = s if span / s <= 12 then break end end
		for tick = math.ceil(t0 / step) * step, t1, step do
			local x = X(tick)
			self:Bar(x, 0, 1, Hh, 1, 1, 1, 0.07)
			local m = math.floor(tick / 60)
			self:Text(self.plot, x + 2, 1, ("|cff888888%d:%02d|r"):format(m, tick % 60))
		end
		local y = 14

		-- carriles fijos
		local lanes = { { key = "cast", h = 40, label = L("Casteos") } }
		if d.hasD then lanes[#lanes + 1] = { key = "dmg", h = 52, label = L("Daño hecho") } end
		if d.hasH then lanes[#lanes + 1] = { key = "heal", h = 40, label = L("Sanación y escudos") } end
		if d.hasT then lanes[#lanes + 1] = { key = "taken", h = 30, label = L("Daño recibido") } end
		if #d.power > 0 then lanes[#lanes + 1] = { key = "power", h = 22, label = L("Recurso") } end
		local used = y
		for _, ln in ipairs(lanes) do used = used + ln.h + 4 end
		-- filas de efectos: cada sección lleva un título de 16 px; si no entran todas, se achican
		local secs = (#d.buffs > 0 and 1 or 0) + (#d.debuffs > 0 and 1 or 0)
		local function RowsFor(h) return math.max(0, math.floor((Hh - 2 - used - secs * 16) / h)) end
		local rowH = ROW_BUFF
		if RowsFor(rowH) < #d.buffs + #d.debuffs then rowH = ROW_BUFF - 2 end
		local rowsLeft = RowsFor(rowH)
		local nDeb = math.min(#d.debuffs, 5, math.floor(rowsLeft / 3))
		local nBuff = math.min(#d.buffs, rowsLeft - nDeb)
		nDeb = math.min(#d.debuffs, rowsLeft - nBuff)

		local function LaneLabel(text, yy, h)
			self:Text(self.labels, 6, yy + h / 2 - 6, "|cffffd100" .. text .. "|r", "LEFT", "lfs")
			self:Bar(0, yy + h + 1, W, 1, 1, 1, 1, 0.06)
		end

		local BW = 3
		local nb = math.max(1, math.ceil(W / BW))
		for _, ln in ipairs(lanes) do
			ln.y = y
			LaneLabel(ln.label, y, ln.h)
			if ln.key == "cast" then
				local lastX, starts = { -100, -100 }, {}
				for _, e in ipairs(d.ev) do
					if e.k == "S" then starts[e.id] = e.t
					elseif e.t >= t0 - 1 and e.t <= t1 + 1 then
						if e.k == "C" or e.k == "I" or e.k == "X" then
							local x = X(e.t)
							local s = starts[e.id]
							if e.k == "C" and s and e.t - s < 10 and e.t > s then
								local x1 = X(s)
								self:Bar(x1, y + 34, x - x1, 4, 1, 0.82, 0.3, 0.5)
							end
							starts[e.id] = nil
							local row = (x - lastX[1] >= 17) and 1 or ((x - lastX[2] >= 17) and 2 or 1)
							lastX[row] = x
							self:IconAt(e.id, x, y + 1 + (row - 1) * 17, 16)
							if e.k ~= "C" then self:Bar(x - 8, y + 1 + (row - 1) * 17 + 16, 16, 2, 1, 1, 1, 1) end
						elseif e.k == "F" then
							self:Bar(X(e.t) - 1, y + 30, 3, 8, 1, 0.25, 0.25, 1)
						end
					end
				end
			elseif ln.key == "dmg" or ln.key == "heal" or ln.key == "taken" then
				local sum, alt, crit, miss = {}, {}, {}, {}
				local maxV = 0
				for _, e in ipairs(d.ev) do
					if e.t >= t0 and e.t <= t1 then
						local i = math.floor(X(e.t) / BW) + 1
						if i >= 1 and i <= nb then
							if (ln.key == "dmg" and e.k == "D") or (ln.key == "heal" and e.k == "H") or (ln.key == "taken" and e.k == "T") then
								sum[i] = (sum[i] or 0) + e.a
								if e.crit then crit[i] = true end
							elseif ln.key == "heal" and e.k == "A" then
								alt[i] = (alt[i] or 0) + e.a
							elseif ln.key == "dmg" and e.k == "M" then
								miss[i] = true
							end
							local v = (sum[i] or 0) + (alt[i] or 0)
							if v > maxV then maxV = v end
						end
					end
				end
				local inner = ln.h - 4
				for i = 1, nb do
					local v, a2 = sum[i] or 0, alt[i] or 0
					local x = (i - 1) * BW
					if v > 0 and maxV > 0 then
						local h = math.max(1, v / maxV * inner)
						local r, g, b = 0.95, 0.5, 0.2
						if ln.key == "heal" then r, g, b = 0.3, 0.85, 0.4
						elseif ln.key == "taken" then r, g, b = 0.9, 0.25, 0.25 end
						if crit[i] then r, g, b = 1, 0.85, 0.25 end
						self:Bar(x, y + ln.h - h, BW - 1, h, r, g, b, 0.9)
						if a2 > 0 then
							local h2 = math.max(1, a2 / maxV * inner)
							self:Bar(x, y + ln.h - h - h2, BW - 1, h2, 0.45, 0.75, 1, 0.9)
						end
					elseif a2 > 0 and maxV > 0 then
						local h2 = math.max(1, a2 / maxV * inner)
						self:Bar(x, y + ln.h - h2, BW - 1, h2, 0.45, 0.75, 1, 0.9)
					end
					if miss[i] then self:Bar(x, y + ln.h - 2, BW - 1, 2, 1, 0.2, 0.2, 1) end
				end
				ln.max = maxV
			elseif ln.key == "power" then
				local last
				for _, e in ipairs(d.power) do
					if e.t <= t0 then last = e.y end
				end
				local val, idx = last, 1
				for i = 1, nb do
					local tt = t0 + (i - 0.5) * BW / W * span
					while d.power[idx] and d.power[idx].t <= tt do val = d.power[idx].y; idx = idx + 1 end
					if val then
						local h = math.max(1, val / 100 * (ln.h - 2))
						self:Bar((i - 1) * BW, y + ln.h - h, BW, h, 0.3, 0.5, 1, 0.55)
					end
				end
			end
			y = y + ln.h + 4
		end

		-- procs / beneficios y perjuicios (una fila por efecto)
		local function AuraRows(list, n, r, g, b, title)
			if n <= 0 then return end
			local hidden = #list - n
			self:Text(self.labels, 6, y - 1, "|cffffd100" .. title .. "|r" .. (hidden > 0 and (" |cff888888(+%d)|r"):format(hidden) or ""), "LEFT", "lfs")
			for i = 1, n do
				local a = list[i]
				local yy = y + 12 + (i - 1) * rowH
				local name = H.Logs.SpellName(self.pull, a.id)
				self:Text(self.labels, 6, yy, ("|T%s:%d|t %s%s"):format(Icon(a.id), rowH - 2, name, a.n > 0 and (" |cff888888×%d|r"):format(a.n) or ""), "LEFT", "lfs"):SetWidth(LABEL_W - 8)
				for _, iv in ipairs(a.iv) do
					if iv[2] >= t0 and iv[1] <= t1 then
						local x1, x2 = X(math.max(iv[1], t0)), X(math.min(iv[2], t1))
						self:Bar(x1, yy + 1, math.max(2, x2 - x1), rowH - 3, r, g, b, 0.75)
					end
				end
			end
			y = y + 12 + n * rowH + 4
		end
		AuraRows(d.buffs, nBuff, 0.35, 0.6, 1, L("Procs y beneficios"))
		AuraRows(d.debuffs, nDeb, 0.7, 0.4, 0.95, L("Perjuicios"))
		self.shownBuffs, self.shownDebuffs = nBuff, nDeb

		-- muertes: línea roja a toda altura
		for _, e in ipairs(d.ev) do
			if e.k == "K" and e.t >= t0 and e.t <= t1 then self:Bar(X(e.t), 0, 2, Hh, 1, 0.1, 0.1, 0.9) end
		end

		for i = self.texN + 1, #self.tex do self.tex[i]:Hide() end
		for i = self.fsN + 1, #self.fs do self.fs[i]:Hide() end
		for i = self.lfsN + 1, #self.lfs do self.lfs[i]:Hide() end
		self.lanes = lanes
		self:FillList()
	end

	function f:FillList()
		local d = self.data
		if not d then return end
		local span = self:Span()
		local t0, t1 = self.t0, self.t0 + span
		local allow = FILTER_KINDS[self.filter]
		local items = {}
		for _, e in ipairs(d.ev) do
			if e.t >= t0 and e.t <= t1 and (not allow or allow[e.k]) then items[#items + 1] = { e = e } end
		end
		self.list.offset = 0
		self.list:SetItems(items)
		self.count:SetText((L("%d eventos")):format(#items))
	end

	-- descripción emergente: lo que pasó cerca del cursor
	function f:Tooltip(owner, x)
		local d = self.data
		local span = self:Span()
		local W = self.plot:GetWidth()
		local t = self.t0 + x / W * span
		local tol = math.max(0.15, 4 / W * span)
		GameTooltip:SetOwner(owner, "ANCHOR_CURSOR")
		GameTooltip:SetText(FmtTime(t), 1, 0.82, 0)
		local n, dmg, heal, taken = 0, 0, 0, 0
		for _, e in ipairs(d.ev) do
			if math.abs(e.t - t) <= tol then
				if e.k == "D" then dmg = dmg + e.a elseif e.k == "H" or e.k == "A" then heal = heal + e.a elseif e.k == "T" then taken = taken + e.a end
				if n < 14 and e.k ~= "S" then
					local kind, spell, amount, other = EventText(self.pull, e)
					GameTooltip:AddDoubleLine(("|cff888888%s|r %s  %s"):format(FmtTime(e.t), kind, spell), amount .. (other ~= "" and ("  " .. other) or ""), 1, 1, 1, 1, 1, 1)
				end
				n = n + 1
			end
		end
		if n > 14 then GameTooltip:AddLine((L("… y %d más (ver la lista de abajo)")):format(n - 14), 0.6, 0.6, 0.6) end
		if n == 0 then GameTooltip:AddLine(L("Sin eventos en este momento."), 0.6, 0.6, 0.6) end
		-- efectos activos en ese instante
		local active = {}
		for _, list in ipairs({ d.buffs, d.debuffs }) do
			for _, a in ipairs(list) do
				for _, iv in ipairs(a.iv) do
					if t >= iv[1] and t <= iv[2] then active[#active + 1] = H.Logs.SpellName(self.pull, a.id) break end
				end
				if #active >= 12 then break end
			end
		end
		if #active > 0 then
			GameTooltip:AddLine(" ")
			GameTooltip:AddLine(L("Activos: ") .. table.concat(active, ", "), 0.55, 0.75, 1, true)
		end
		GameTooltip:Show()
	end

	return f
end
