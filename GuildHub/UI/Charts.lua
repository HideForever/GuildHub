-- GuildHub :: gráficos (barras horizontales, barras verticales y líneas)
local _, H = ...
local L = H.L
local UI = H.UI
local WHITE = UI.WHITE
local floor, max, min = math.floor, math.max, math.min

-------------------------------------------------------------------------------
-- Barras horizontales (ranking). data = { {label, value, r,g,b, text, key}, ... }
-------------------------------------------------------------------------------
function UI.BarChart(parent, rowHeight, onClick)
	local chart = UI.List(parent, rowHeight or 18, function(row)
		row.bar = row:CreateTexture(nil, "ARTWORK")
		row.bar:SetTexture(WHITE)
		row.bar:SetPoint("LEFT", 120, 0)
		row.bar:SetHeight((rowHeight or 18) - 5)
		row.label = UI.Text(row, "GameFontHighlightSmall")
		row.label:SetPoint("LEFT", 4, 0); row.label:SetWidth(112)
		row.label:SetWordWrap(false)
		row.value = UI.Text(row, "GameFontHighlightSmall", nil, "RIGHT")
		row.value:SetPoint("RIGHT", -6, 0)
		row.mark = row:CreateTexture(nil, "OVERLAY")
		row.mark:SetSize(3, (rowHeight or 18) - 4); row.mark:SetPoint("LEFT", 0, 0)
		row.mark:SetColorTexture(UI.ACCENT[1], UI.ACCENT[2], UI.ACCENT[3], 1)
		if onClick then row:SetScript("OnClick", function(self) if self.item then onClick(self.item) end end) end
	end, function(row, item)
		local chartSelf = row:GetParent()
		local width = max(10, row:GetWidth() - 120 - 70)
		local frac = chartSelf.maxValue > 0 and (item.value or 0) / chartSelf.maxValue or 0
		row.bar:SetWidth(max(1, width * frac))
		row.bar:SetVertexColor(item.r or 0.6, item.g or 0.6, item.b or 0.6, 0.85)
		row.label:SetText(item.label)
		row.value:SetText(item.text or H.Abbrev(item.value))
		row.mark:SetShown(item.selected and true or false)
	end)
	chart.maxValue = 0
	function chart:SetData(data)
		local m = 0
		for _, d in ipairs(data) do if (d.value or 0) > m then m = d.value end end
		self.maxValue = m
		self:SetItems(data)
	end
	return chart
end

-------------------------------------------------------------------------------
-- Barras verticales (composición de clases). data = { {label, value, r,g,b, icon} }
-------------------------------------------------------------------------------
function UI.ColumnChart(parent)
	local f = CreateFrame("Frame", nil, parent)
	f.cols = {}
	local function Col(i)
		local c = f.cols[i]
		if c then return c end
		c = CreateFrame("Frame", nil, f)
		c.bar = c:CreateTexture(nil, "ARTWORK")
		c.bar:SetTexture(WHITE)
		c.bar:SetPoint("BOTTOM", 0, 34)
		c.value = UI.Text(c, "GameFontHighlightSmall", nil, "CENTER")
		c.value:SetPoint("BOTTOM", c.bar, "TOP", 0, 2)
		c.icon = c:CreateTexture(nil, "ARTWORK")
		c.icon:SetSize(18, 18)
		c.icon:SetPoint("BOTTOM", 0, 14)
		c.label = UI.Text(c, "GameFontDisableSmall", nil, "CENTER")
		c.label:SetPoint("BOTTOM", 0, 0)
		c:EnableMouse(true)
		c:SetScript("OnEnter", function(self)
			if not self.data then return end
			GameTooltip:SetOwner(self, "ANCHOR_TOP")
			GameTooltip:SetText(self.data.tip or self.data.label, 1, 1, 1)
			GameTooltip:AddLine(self.data.value .. L(" miembros"), 0.8, 0.8, 0.8)
			GameTooltip:Show()
		end)
		c:SetScript("OnLeave", function() GameTooltip:Hide() end)
		f.cols[i] = c
		return c
	end
	function f:SetData(data)
		local n = #data
		local w, h = self:GetWidth(), self:GetHeight()
		local colW = n > 0 and w / n or w
		local m = 1
		for _, d in ipairs(data) do if d.value > m then m = d.value end end
		for i = 1, max(n, #self.cols) do
			local c = Col(i)
			local d = data[i]
			if d then
				c.data = d
				c:ClearAllPoints()
				c:SetPoint("BOTTOMLEFT", (i - 1) * colW, 0)
				c:SetSize(colW, h)
				c.bar:SetSize(max(6, colW * 0.55), max(1, (h - 52) * d.value / m))
				c.bar:SetVertexColor(d.r or 0.6, d.g or 0.6, d.b or 0.6, 0.9)
				c.value:SetText(d.value)
				c.icon:SetTexture(d.icon)
				c.icon:SetShown(d.icon ~= nil)
				c.label:SetText(d.short or "")
				c:Show()
			else
				c.data = nil
				c:Hide()
			end
		end
	end
	return f
end

-------------------------------------------------------------------------------
-- Gráfico de líneas (línea de tiempo). series = { {name, r,g,b, points = { [xIndex] = y } } }
-- xLabels = { "12/03", "19/03", ... }
-------------------------------------------------------------------------------
function UI.LineChart(parent)
	local f = CreateFrame("Frame", nil, parent, "BackdropTemplate")
	UI.Backdrop(f, 0.35, 0.12)
	f.lines, f.dots, f.grid, f.xl, f.yl, f.legend = {}, {}, {}, {}, {}, {}
	local PADL, PADB, PADT, PADR = 46, 22, 10, 10

	local function Pool(pool, make, i)
		local o = pool[i]
		if not o then o = make(); pool[i] = o end
		return o
	end

	local empty = UI.Text(f, "GameFontDisable", L("Elegí jugadores en el ranking para ver su evolución."), "CENTER")
	empty:SetPoint("CENTER")

	function f:SetSeries(series, xLabels, fmt)
		fmt = fmt or H.Abbrev
		for _, o in ipairs(self.lines) do o:Hide() end
		for _, o in ipairs(self.dots) do o:Hide() end
		for _, o in ipairs(self.grid) do o:Hide() end
		for _, o in ipairs(self.xl) do o:Hide() end
		for _, o in ipairs(self.yl) do o:Hide() end
		for _, o in ipairs(self.legend) do o:Hide() end
		local nx = #xLabels
		empty:SetShown(#series == 0 or nx == 0)
		if #series == 0 or nx == 0 then return end
		local w, h = self:GetWidth() - PADL - PADR, self:GetHeight() - PADB - PADT
		local ymax = 0
		for _, s in ipairs(series) do
			for _, y in pairs(s.points) do if y > ymax then ymax = y end end
		end
		if ymax <= 0 then ymax = 1 end
		ymax = ymax * 1.1
		local function X(i) return PADL + (nx == 1 and w / 2 or (i - 1) * w / (nx - 1)) end
		local function Y(v) return PADB + h * v / ymax end
		-- rejilla horizontal y etiquetas del eje Y
		for g = 0, 4 do
			local yv = ymax * g / 4
			local line = Pool(self.grid, function() local t = self:CreateTexture(nil, "BACKGROUND", nil, 1); t:SetColorTexture(1, 1, 1, 0.06); return t end, g + 1)
			line:ClearAllPoints()
			line:SetPoint("BOTTOMLEFT", PADL, Y(yv)); line:SetSize(w, 1); line:Show()
			local lab = Pool(self.yl, function() return UI.Text(self, "GameFontDisableSmall", nil, "RIGHT") end, g + 1)
			lab:ClearAllPoints()
			lab:SetPoint("RIGHT", self, "BOTTOMLEFT", PADL - 4, Y(yv)); lab:SetText(fmt(yv)); lab:Show()
		end
		-- etiquetas del eje X (como mucho 8)
		local step = max(1, math.ceil(nx / 8))
		local li = 0
		for i = 1, nx, step do
			li = li + 1
			local lab = Pool(self.xl, function() return UI.Text(self, "GameFontDisableSmall", nil, "CENTER") end, li)
			lab:ClearAllPoints()
			lab:SetPoint("TOP", self, "BOTTOMLEFT", X(i), PADB - 4); lab:SetText(xLabels[i]); lab:Show()
		end
		-- series
		local li2, di = 0, 0
		for si, s in ipairs(series) do
			local prevX, prevY
			for i = 1, nx do
				local v = s.points[i]
				if v then
					local x, y = X(i), Y(v)
					di = di + 1
					local dot = Pool(self.dots, function() local t = self:CreateTexture(nil, "OVERLAY"); t:SetTexture("Interface\\AddOns\\GuildHub\\Media\\dot.tga"); t:SetSize(7, 7); return t end, di)
					dot:ClearAllPoints(); dot:SetPoint("CENTER", self, "BOTTOMLEFT", x, y)
					dot:SetVertexColor(s.r, s.g, s.b); dot:Show()
					if prevX then
						li2 = li2 + 1
						local ln = Pool(self.lines, function() local l = self:CreateLine(nil, "ARTWORK"); l:SetTexture(WHITE); l:SetThickness(2); return l end, li2)
						ln:SetStartPoint("BOTTOMLEFT", self, prevX, prevY)
						ln:SetEndPoint("BOTTOMLEFT", self, x, y)
						ln:SetVertexColor(s.r, s.g, s.b, 0.9); ln:Show()
					end
					prevX, prevY = x, y
				end
			end
			local lg = Pool(self.legend, function() return UI.Text(self, "GameFontHighlightSmall") end, si)
			lg:ClearAllPoints()
			lg:SetPoint("TOPLEFT", PADL + 6 + (si - 1) * 100, -4)
			lg:SetText(s.name); lg:SetTextColor(s.r, s.g, s.b); lg:Show()
		end
	end
	return f
end
