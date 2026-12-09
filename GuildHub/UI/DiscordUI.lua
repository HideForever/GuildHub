-- GuildHub :: Discord
-- El juego trae un puente nativo entre el chat del gremio y un canal de Discord
-- (lo vincula el Maestro del gremio desde la interfaz del juego). Un addon no
-- puede conectarse a internet, pero sí:
--   * leer lo que llega desde Discord (CHAT_MSG_GUILD_DISCORD) y guardarlo;
--   * publicar en el chat del gremio (con un clic), que el puente reenvía a Discord.
local _, H = ...
local L = H.L
local UI = H.UI
local Plain = H.Plain

local MAX_FEED = 300
local CHAT_LIMIT = 250

-- Mensajes recibidos desde Discord
H:On("CHAT_MSG_GUILD_DISCORD", function(text, playerName)
	text, playerName = Plain(text), Plain(playerName)
	if not text or not IsInGuild() or not H.db then return end
	local feed = H.G().dfeed
	feed[#feed + 1] = { t = H.Now(), w = playerName or "?", x = text }
	while #feed > MAX_FEED do table.remove(feed, 1) end
	H:Fire("GH_DISCORD_MSG")
end)

local function LinkStatus()
	local D = C_Discord
	if not D then return L("|cff888888El cliente no informa el estado de Discord.|r") end
	local okE, enabled = pcall(D.IsEnabled)
	if okE and enabled == false then return L("|cffff6060La integración con Discord está desactivada en este cliente.|r") end
	local okL, linked = pcall(D.IsGuildChannelLinked)
	if okL and Plain(linked) == true then return L("|cff40ff40El chat del gremio está vinculado a un canal de Discord.|r") end
	if okL and Plain(linked) == false then
		return L("|cffffa040El chat del gremio no está vinculado.|r El Maestro del gremio lo vincula desde la ventana del gremio del juego.")
	end
	return L("|cff888888No se pudo consultar el vínculo (el juego lo reserva a su propia interfaz). Si ves mensajes de Discord en el chat del gremio, está vinculado.|r")
end

-- Envía un texto largo al chat del gremio en varias líneas (máx. 4).
local function SendLong(text)
	if H.MessagingLocked() then H.Print(L("No se puede escribir en el chat durante un encuentro.")) return end
	text = (text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", ""):gsub("%s*\n+%s*", " · ")
	local lines = {}
	while #text > 0 and #lines < 4 do
		if #text <= CHAT_LIMIT then lines[#lines + 1] = text break end
		local cut = text:sub(1, CHAT_LIMIT):match("^.*()%s") or CHAT_LIMIT
		lines[#lines + 1] = text:sub(1, cut - 1)
		text = H.Trim(text:sub(cut))
	end
	for i, l in ipairs(lines) do C_Timer.After((i - 1) * 0.6, function() H.SendChat(l, "GUILD") end) end
end
H.SendGuildLong = SendLong

local function Publishables()
	local items = {}
	for _, p in ipairs(H.Live("board")) do
		items[#items + 1] = { kind = "post", at = p.created or p.ts or 0, title = p.title or "?",
			text = (L("[Anuncio] %s: %s")):format(p.title or "", p.body or "") }
	end
	local now = H.Now()
	for _, e in ipairs(H.Live("events")) do
		if e.when and e.when > now - 3600 then
			local yes = 0
			for k, s in pairs(H.G().signups) do
				if type(s) == "table" and not s.del and k:find("^" .. (e.id or "?"):gsub("%p", "%%%0") .. "|") and (s.status == "yes" or s.status == "late") then yes = yes + 1 end
			end
			items[#items + 1] = { kind = "event", at = e.when, title = e.title or "?",
				text = (L("[Evento] %s · %s %s · %d anotados · inscribite con /gh calendario. %s")):format(e.title or "", H.DayName(e.when), H.Date(e.when, "%d/%m %H:%M"), yes, e.desc or "") }
		end
	end
	table.sort(items, function(a, b) return a.at > b.at end)
	return items
end

local function Build(f)
	local hdr = UI.Header(f, L("Discord"))
	hdr:SetPoint("TOPLEFT", 4, -4)
	f.status = UI.Text(f, "GameFontHighlightSmall"); f.status:SetPoint("TOPLEFT", 4, -28); f.status:SetWidth(760)
	local info = UI.Text(f, "GameFontDisableSmall",
		L("Lo que se escribe en el chat del gremio llega al canal de Discord vinculado, y lo que escriben en Discord aparece en el juego. GuildHub guarda esos mensajes y te deja publicar anuncios y eventos con un clic."))
	info:SetPoint("TOPLEFT", 4, -46); info:SetWidth(760)

	local p1 = UI.Panel(f)
	p1:SetPoint("TOPLEFT", 0, -76); p1:SetPoint("BOTTOMLEFT"); p1:SetWidth(420)
	local t1 = UI.Text(p1, "GameFontNormal", L("Mensajes desde Discord")); t1:SetPoint("TOPLEFT", 8, -6)
	f.feed = UI.List(p1, 32, function(row)
		row.meta = UI.Text(row, "GameFontDisableSmall"); row.meta:SetPoint("TOPLEFT", 6, -2)
		row.text = UI.Text(row, "GameFontHighlightSmall"); row.text:SetPoint("TOPLEFT", 6, -14); row.text:SetPoint("RIGHT", -6, 0)
		row.text:SetWordWrap(false)
		row:SetScript("OnEnter", function(self)
			if not self.item then return end
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:SetText(self.item.w, 0.55, 0.6, 1)
			GameTooltip:AddLine(self.item.x, 1, 1, 1, true); GameTooltip:Show()
		end)
		row:SetScript("OnLeave", function() GameTooltip:Hide() end)
	end, function(row, m)
		row.meta:SetText(("|cff8c9eff%s|r  ·  %s"):format(m.w, H.Date(m.t, "%d/%m %H:%M")))
		row.text:SetText(m.x)
	end)
	f.feed:SetPoint("TOPLEFT", 4, -24); f.feed:SetPoint("BOTTOMRIGHT", -4, 4)
	f.feedEmpty = UI.Text(p1, "GameFontDisable", L("Todavía no llegaron mensajes desde Discord."), "CENTER")
	f.feedEmpty:SetPoint("CENTER")

	local p2 = UI.Panel(f)
	p2:SetPoint("TOPLEFT", p1, "TOPRIGHT", 8, 0); p2:SetPoint("BOTTOMRIGHT")
	local t2 = UI.Text(p2, "GameFontNormal", L("Publicar en el gremio (y en Discord)")); t2:SetPoint("TOPLEFT", 8, -6)
	f.pub = UI.List(p2, 26, function(row)
		row.kind = UI.Text(row, "GameFontHighlightSmall"); row.kind:SetPoint("LEFT", 6, 0); row.kind:SetWidth(60)
		row.title = UI.Text(row, "GameFontHighlightSmall"); row.title:SetPoint("LEFT", 68, 0); row.title:SetPoint("RIGHT", -84, 0); row.title:SetWordWrap(false)
		row.send = UI.Button(row, L("Publicar"), 74, 20, function(self)
			local it = self:GetParent().item
			if it then
				UI.Confirm((L("¿Publicar \"%s\" en el chat del gremio?")):format(it.title), function() SendLong(it.text) end)
			end
		end)
		row.send:SetPoint("RIGHT", -4, 0)
		row:SetScript("OnEnter", function(self)
			if not self.item then return end
			GameTooltip:SetOwner(self, "ANCHOR_LEFT"); GameTooltip:SetText(L("Se publicará:"), 1, 1, 1)
			GameTooltip:AddLine(self.item.text, 0.9, 0.9, 0.9, true); GameTooltip:Show()
		end)
		row:SetScript("OnLeave", function() GameTooltip:Hide() end)
	end, function(row, it)
		row.kind:SetText(it.kind == "event" and L("|cffffd100Evento|r") or L("|cff40c0ffAnuncio|r"))
		row.title:SetText(it.title)
	end)
	f.pub:SetPoint("TOPLEFT", 4, -24); f.pub:SetPoint("BOTTOMRIGHT", -4, 4)
end

local function Refresh(f)
	f.status:SetText(LinkStatus())
	local feed = H.G().dfeed
	local rev = {}
	for i = #feed, 1, -1 do rev[#rev + 1] = feed[i] end
	f.feed:SetItems(rev)
	f.feedEmpty:SetShown(#rev == 0)
	f.pub:SetItems(Publishables())
end

UI.RegisterPage("discord", "Discord", "Interface\\Icons\\INV_Letter_15", Build, Refresh, 85)
H:On("GH_DISCORD_MSG", H.Debounce(1, function() UI.RefreshCurrent() end))
