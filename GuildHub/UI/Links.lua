-- GuildHub :: enlaces: Discord general del gremio (sólo Maestro/administradores)
-- y enlaces de cada evento (raid planner y soft reserve, los carga quien crea el evento).
local _, H = ...
local L = H.L
local UI = H.UI

-- Limpia un enlace: sin espacios a los costados, sin códigos de color, largo máximo.
function H.CleanURL(s)
	s = H.Trim((tostring(s or ""):gsub("|", "")))
	if #s > 200 then s = s:sub(1, 200) end
	return s
end

-- Enlaces generales del gremio (ajuste compartido "links").
function H.GuildLinks()
	local s = H.GuildKey() and H.G().settings.links
	if type(s) == "table" and not s.del then return s end
	return {}
end

function H.SetGuildLink(field, url)
	if not H.IsGM() then H.Print(L("Sólo el Maestro del gremio y los administradores pueden cambiar el Discord del gremio.")) return end
	local cur = H.CopyTable(H.GuildLinks())
	cur.ts, cur.by, cur._key = nil, nil, nil
	url = H.CleanURL(url)
	cur[field] = url ~= "" and url or nil
	H.Sync:Publish("settings", "links", cur)
	H.Print(url ~= "" and L("Enlace guardado y compartido con el gremio.") or L("Enlace borrado."))
end

-- Tipos de enlace de un evento: campo en el evento, texto del botón y título de la ventana.
H.EVENT_LINKS = {
	{ key = "planner", label = "Raid planner", title = "Raid planner" },
	{ key = "sr", label = "Soft reserve", title = "Soft reserve" },
}

function H.EventHasLinks(ev)
	if not ev then return false end
	for _, kind in ipairs(H.EVENT_LINKS) do
		if (ev[kind.key] or "") ~= "" then return true end
	end
	return false
end

function H.CopyEventLink(ev, kind)
	local url = ev and ev[kind.key]
	if not url or url == "" then return end
	UI.CopyLink(("%s · %s"):format(ev.title or "?", L(kind.title)), url)
end

-- Eventos que todavía no terminaron, del más próximo al más lejano.
function H.UpcomingEvents()
	local now, out = H.Now(), {}
	for _, e in ipairs(H.Live("events")) do
		if e.when and e.when + (e.dur or 3) * 3600 > now then out[#out + 1] = e end
	end
	table.sort(out, function(a, b) return a.when < b.when end)
	return out
end

function H.CopyGuildDiscord()
	local url = H.GuildLinks().discord
	if url and url ~= "" then UI.CopyLink(L("Discord del gremio"), url) end
end

-------------------------------------------------------------------------------
-- Ventana con todos los enlaces
-------------------------------------------------------------------------------
local win
local function BuildWindow()
	win = UI.Window("GuildHubLinksFrame", L("Enlaces del gremio"), 560, 400)
	win.icon:SetTexture("Interface\\Icons\\INV_Letter_15")
	local g = UI.Text(win, "GameFontNormal", L("Discord del gremio"))
	g:SetPoint("TOPLEFT", 14, -44)
	win.discord = UI.Button(win, L("Copiar enlace"), 120, 22, H.CopyGuildDiscord)
	win.discord:SetPoint("TOPRIGHT", -14, -40)
	win.noDiscord = UI.Text(win, "GameFontDisableSmall", L("Sin configurar"))
	win.noDiscord:SetPoint("RIGHT", win.discord, "RIGHT", 0, 0)

	local sep = win:CreateTexture(nil, "BORDER")
	sep:SetPoint("TOPLEFT", 12, -72); sep:SetPoint("TOPRIGHT", -12, -72); sep:SetHeight(1)
	sep:SetColorTexture(1, 1, 1, 0.08)
	local c = UI.Text(win, "GameFontNormal", L("Próximos eventos"))
	c:SetPoint("TOPLEFT", 14, -82)

	win.list = UI.List(win, 30, function(row)
		row.name = UI.Text(row, "GameFontHighlight")
		row.name:SetPoint("LEFT", 6, 0); row.name:SetWidth(310); row.name:SetWordWrap(false)
		row.btns = {}
		local prev
		for i = #H.EVENT_LINKS, 1, -1 do
			local kind = H.EVENT_LINKS[i]
			local b = UI.Button(row, L(kind.label), 96, 22, function(self)
				local ev = self:GetParent().item
				if ev then H.CopyEventLink(ev, kind) end
			end)
			if prev then b:SetPoint("RIGHT", prev, "LEFT", -4, 0) else b:SetPoint("RIGHT", -4, 0) end
			prev = b
			row.btns[i] = b
		end
		row:SetScript("OnClick", function(self)
			if self.item and H.OpenEvent then H.OpenEvent(self.item) end
		end)
	end, function(row, ev)
		row.name:SetText(("|cffaaaaaa%s %s|r  %s"):format(H.DayName(ev.when), date("%d/%m %H:%M", ev.when), ev.title or "?"))
		for i, kind in ipairs(H.EVENT_LINKS) do
			row.btns[i]:SetEnabled((ev[kind.key] or "") ~= "")
		end
	end)
	win.list:SetPoint("TOPLEFT", 10, -102); win.list:SetPoint("BOTTOMRIGHT", -10, 34)
	win.empty = UI.Text(win, "GameFontDisableSmall", L("Ningún evento próximo tiene enlaces cargados."), "CENTER")
	win.empty:SetPoint("CENTER", win.list, "CENTER")
	local hint = UI.Text(win, "GameFontDisableSmall", L("Clic en el evento para verlo en el calendario."))
	hint:SetPoint("BOTTOMLEFT", 14, 12)
end

local function RefreshWindow()
	if not win or not win:IsShown() then return end
	local d = H.GuildLinks().discord
	local has = d ~= nil and d ~= ""
	win.discord:SetShown(has); win.noDiscord:SetShown(not has)
	local items = {}
	for _, ev in ipairs(H.UpcomingEvents()) do
		if H.EventHasLinks(ev) then items[#items + 1] = ev end
	end
	win.list:SetItems(items)
	win.empty:SetShown(#items == 0)
end

function UI.ShowLinks()
	if not H.GuildKey() then H.Print(L("No estás en un gremio.")) return end
	if not win then BuildWindow() end
	win:Show()
	RefreshWindow()
end

-- Abre la página de cores con uno seleccionado.
function H.ShowCore(id)
	H.selectCore = id
	UI.ShowPage("rosters")
end

H:On("GH_DATA_CHANGED", H.Debounce(0.5, RefreshWindow))
