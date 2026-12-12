-- GuildHub :: Inicio (tablón de anuncios, próximos eventos, resumen)
local _, H = ...
local L = H.L
local UI = H.UI

-- Evento al que apunta un anuncio (los anuncios automáticos tienen id "ev-<evento>").
function H.PostEvent(post)
	if not post then return nil end
	if post.ev then return post.ev end
	local id = type(post.id) == "string" and post.id:match("^ev%-(.+)$")
	return id
end
local D = H.Data

-------------------------------------------------------------------------------
-- Editor / visor de anuncios
-------------------------------------------------------------------------------
local editor
local function OpenPost(post)
	if not editor then
		editor = UI.Window("GuildHubPostEditor", L("Anuncio"), 520, 400)
		editor:SetFrameStrata("DIALOG")
		local t = UI.Text(editor, "GameFontNormal", L("Título"))
		t:SetPoint("TOPLEFT", 12, -36)
		editor.titleEdit = UI.Edit(editor, 496, 24, { max = 120 })
		editor.titleEdit:SetPoint("TOPLEFT", 12, -52)
		local b = UI.Text(editor, "GameFontNormal", L("Texto"))
		b:SetPoint("TOPLEFT", 12, -84)
		editor.body = UI.Edit(editor, 496, 230, { multi = true, max = 3000 })
		editor.body:SetPoint("TOPLEFT", 12, -100)
		editor.pinned = UI.Check(editor, L("Fijado arriba"), function() return editor.pin end, function(v) editor.pin = v end)
		editor.pinned:SetPoint("BOTTOMLEFT", 14, 14)
		editor.urgentCheck = UI.Check(editor, L("Aviso importante (se abre solo a cada miembro)"), function() return editor.urg end, function(v) editor.urg = v end)
		editor.urgentCheck:SetPoint("BOTTOMLEFT", 14, 38)
		editor.save = UI.Button(editor, L("Guardar"), 100, 24, function()
			local title = H.Trim(editor.titleEdit:GetText())
			if title == "" then H.Print(L("El anuncio necesita título.")) return end
			local id = editor.post and editor.post.id or H.NewID()
			H.Sync:Publish("board", id, {
				id = id, title = title, body = editor.body:GetText(), pinned = editor.pin or nil, urgent = editor.urg or nil,
				author = editor.post and editor.post.author or H.Me(), created = editor.post and editor.post.created or H.Now(),
				ev = editor.post and H.PostEvent(editor.post) or nil,
			})
			editor:Hide()
		end)
		editor.save:SetPoint("BOTTOMRIGHT", -12, 10)
		editor.delete = UI.Button(editor, L("Borrar"), 90, 24, function()
			if not editor.post then return end
			UI.Confirm(L("¿Borrar este anuncio para todo el gremio?"), function()
				H.Sync:Delete("board", editor.post.id)
				editor:Hide()
			end)
		end)
		editor.delete:SetPoint("RIGHT", editor.save, "LEFT", -8, 0)
		editor.openEv = UI.Button(editor, L("Ver evento"), 100, 24, function()
			local ev = editor.post and H.PostEvent(editor.post) and H.G().events[H.PostEvent(editor.post)]
			if ev and not ev.del and H.OpenEvent then editor:Hide(); H.OpenEvent(ev) end
		end)
		editor.openEv:SetPoint("BOTTOMRIGHT", -12, 40)
		editor.meta = UI.Text(editor, "GameFontDisableSmall")
		editor.meta:SetPoint("BOTTOMLEFT", 130, 18)
	end
	local canEdit = H.CanEdit()
	editor.post = post
	editor.pin = post and post.pinned or false
	editor.urg = post and post.urgent or false
	editor.titleEdit:SetText(post and post.title or "")
	editor.body:SetText(post and post.body or "")
	editor.titleEdit.edit:SetEnabled(canEdit)
	editor.body.edit:SetEnabled(canEdit)
	editor.save:SetShown(canEdit)
	editor.delete:SetShown(canEdit and post ~= nil)
	editor.pinned:SetShown(canEdit)
	editor.pinned:Refresh()
	editor.urgentCheck:SetShown(canEdit)
	editor.urgentCheck:Refresh()
	local pev = post and H.PostEvent(post) and H.G().events[H.PostEvent(post)]
	editor.openEv:SetShown(pev ~= nil and not pev.del)
	editor.meta:SetText(post and (L("Por %s · %s")):format(H.Short(post.author or post.by), H.Date(post.created or post.ts)) or "")
	editor.title:SetText(post and (canEdit and L("Editar anuncio") or L("Anuncio")) or L("Nuevo anuncio"))
	editor:Show()
end
H.OpenPost = OpenPost

-------------------------------------------------------------------------------
-- Avisos importantes: se abren solos una vez por jugador (al entrar o al llegar)
-------------------------------------------------------------------------------
local function ShowUrgent()
	if InCombatLockdown() or not IsInGuild() then return end
	local seen = H.db.seenUrgent
	local best
	for _, p in ipairs(H.Live("board")) do
		local k = p._key .. ":" .. (p.ts or 0)
		if p.urgent and not seen[k] and (not best or (p.ts or 0) > (best.ts or 0)) then best = p end
	end
	if not best then return end
	seen[best._key .. ":" .. (best.ts or 0)] = H.Now()
	OpenPost(best)
	PlaySound(SOUNDKIT and SOUNDKIT.RAID_WARNING or 8959)
end
H:On("GH_READY", function() C_Timer.After(6, ShowUrgent) end)
H:On("GH_DATA_CHANGED", H.Debounce(3, function() ShowUrgent() end))
H:On("PLAYER_REGEN_ENABLED", function() C_Timer.After(2, ShowUrgent) end)

-------------------------------------------------------------------------------
-- Página
-------------------------------------------------------------------------------
local function Build(f)
	local hdr = UI.Header(f, L("Tablón del gremio"))
	hdr:SetPoint("TOPLEFT", 4, -4)
	f.newPost = UI.Button(f, L("+ Nuevo anuncio"), 130, 22, function() OpenPost(nil) end)
	f.newPost:SetPoint("TOPRIGHT", f, "TOPRIGHT", -320, -2)
	f.pollBtn = UI.Button(f, L("Encuestas"), 110, 22, function() H.Polls.Show() end, L("Encuestas del gremio: votá y mirá el resultado en vivo. También con /gh encuestas."))
	f.pollBtn:SetPoint("RIGHT", f.newPost, "LEFT", -6, 0)

	f.catchup = CreateFrame("Button", nil, f, "BackdropTemplate")
	UI.Backdrop(f.catchup, 0.5, 0.2)
	f.catchup:SetPoint("TOPLEFT", 0, -30); f.catchup:SetPoint("TOPRIGHT", -312, -30); f.catchup:SetHeight(24)
	f.catchup.text = UI.Text(f.catchup, "GameFontHighlightSmall"); f.catchup.text:SetPoint("LEFT", 8, 0); f.catchup.text:SetPoint("RIGHT", -8, 0)
	f.catchup.text:SetWordWrap(false)
	f.catchup:SetScript("OnClick", function() UI.ShowPage("registry") end)
	UI.Tooltip(f.catchup, L("Desde tu última visita"), L("Clic para abrir el registro del gremio."))

	local left = UI.Panel(f)
	left:SetPoint("TOPLEFT", 0, -58); left:SetPoint("BOTTOMRIGHT", -312, 0)
	f.posts = UI.List(left, 70, function(row)
		-- foto del evento (anuncios creados desde el calendario)
		row.thumbBg = row:CreateTexture(nil, "BORDER"); row.thumbBg:SetSize(106, 62); row.thumbBg:SetPoint("LEFT", 8, 0)
		row.thumbBg:SetColorTexture(0.35, 0.3, 0.2, 0.9)
		row.thumb = row:CreateTexture(nil, "ARTWORK"); row.thumb:SetSize(104, 60); row.thumb:SetPoint("CENTER", row.thumbBg, "CENTER")
		row.title = UI.Text(row, "GameFontNormal")
		row.title:SetPoint("TOPLEFT", 10, -6); row.title:SetPoint("RIGHT", -10, 0)
		row.title:SetWordWrap(false)
		row.meta = UI.Text(row, "GameFontDisableSmall")
		row.meta:SetPoint("TOPLEFT", row.title, "BOTTOMLEFT", 0, -2)
		row.body = UI.Text(row, "GameFontHighlightSmall")
		row.body:SetPoint("TOPLEFT", row.meta, "BOTTOMLEFT", 0, -3); row.body:SetPoint("RIGHT", -10, 0)
		row.body:SetHeight(26); row.body:SetJustifyV("TOP")
		row.pin = row:CreateTexture(nil, "OVERLAY")
		row.pin:SetSize(3, 62); row.pin:SetPoint("LEFT", 2, 0)
		row.pin:SetColorTexture(UI.ACCENT[1], UI.ACCENT[2], UI.ACCENT[3], 1)
		local sep = row:CreateTexture(nil, "BORDER")
		sep:SetPoint("BOTTOMLEFT", 8, 0); sep:SetPoint("BOTTOMRIGHT", -8, 0); sep:SetHeight(1)
		sep:SetColorTexture(1, 1, 1, 0.06)
		row:SetScript("OnClick", function(self)
			if not self.item then return end
			if self.item.poll then if H.Polls then H.Polls.Show(self.item.poll) end return end
			OpenPost(self.item)
		end)
	end, function(row, post)
		row.title:SetText((post.urgent and "|cffff6040[!]|r " or "") .. (post.title or "?"))
		row.meta:SetText(("%s · %s"):format(H.Short(post.author or post.by), H.Date(post.created or post.ts)))
		row.body:SetText(((post.body or ""):gsub("\n", "  ")))
		row.pin:SetShown((post.pinned or post.poll) and true or false)
		local ev = not post.poll and H.PostEvent(post) and H.G().events[H.PostEvent(post)]
		local pic = (ev and not ev.del and H.SetBanner(row.thumb, H.EventBanner(ev))) and true or false
		if not pic then row.thumb:Hide() end
		row.thumbBg:SetShown(pic)
		row.title:SetPoint("TOPLEFT", pic and 124 or 10, -6)
	end)
	f.posts:SetPoint("TOPLEFT", 4, -4); f.posts:SetPoint("BOTTOMRIGHT", -4, 4)
	f.emptyPosts = UI.Text(left, "GameFontDisable", L("No hay anuncios todavía."), "CENTER")
	f.emptyPosts:SetPoint("CENTER")

	-- Enlaces rápidos (arriba de la columna derecha)

	f.discordBtn = UI.Button(f, L("Discord"), 92, 22, H.CopyGuildDiscord, L("Copiar el enlace del Discord del gremio."))
	f.signBtn = UI.Button(f, L("Raid planner"), 110, 22, function(self)
		if self.ev then H.CopyEventLink(self.ev, H.EVENT_LINKS[1]) end
	end)
	f.signBtn:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
		GameTooltip:AddLine(L("Raid planner del próximo evento"), 1, 0.82, 0)
		GameTooltip:AddLine(self.ev and self.ev.title or "", 1, 1, 1)
		GameTooltip:AddLine(L("Clic para copiar el enlace."), 0.8, 0.8, 0.8, true)
		GameTooltip:Show()
	end)
	f.signBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)

	-- Columna derecha
	local right = UI.Panel(f)
	right:SetPoint("TOPRIGHT", 0, -30); right:SetPoint("BOTTOMRIGHT", 0, 0); right:SetWidth(304)

	local ev = UI.Text(right, "GameFontNormal", L("Próximos eventos"))
	ev:SetPoint("TOPLEFT", 10, -10)
	f.events = {}
	for i = 1, 3 do
		local b = CreateFrame("Button", nil, right)
		b:SetSize(284, 58)
		b:SetPoint("TOPLEFT", 10, -30 - (i - 1) * 62)
		-- foto a la izquierda; a la derecha: título / fecha + inscripción / cuenta regresiva
		b.title = UI.Text(b, "GameFontNormal")
		b.title:SetPoint("TOPLEFT", 0, -3); b.title:SetPoint("RIGHT", -2, 0); b.title:SetWordWrap(false)
		b.when = UI.Text(b, "GameFontHighlightSmall")
		b.when:SetPoint("TOPLEFT", b.title, "BOTTOMLEFT", 0, -4)
		b.status = UI.Text(b, "GameFontHighlightSmall", nil, "RIGHT")
		b.status:SetPoint("TOPRIGHT", b.title, "BOTTOMRIGHT", 0, -4)
		b.timer = UI.Text(b, "GameFontHighlightSmall")
		b.timer:SetPoint("TOPLEFT", b.when, "BOTTOMLEFT", 0, -4)
		-- miniatura de la foto del evento
		b.thumbBg = b:CreateTexture(nil, "BORDER"); b.thumbBg:SetSize(100, 58); b.thumbBg:SetPoint("LEFT", 0, 0)
		b.thumbBg:SetColorTexture(0.35, 0.3, 0.2, 0.9)
		b.thumb = b:CreateTexture(nil, "ARTWORK"); b.thumb:SetSize(98, 56); b.thumb:SetPoint("CENTER", b.thumbBg, "CENTER")
		local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); hl:SetColorTexture(1, 1, 1, 0.06)
		b:SetScript("OnClick", function(self) if self.ev and H.OpenEvent then H.OpenEvent(self.ev) end end)
		f.events[i] = b
	end
	f.noEvents = UI.Text(right, "GameFontDisableSmall", L("Sin eventos programados."))
	f.noEvents:SetPoint("TOPLEFT", 10, -32)

	local me = UI.Text(right, "GameFontNormal", L("Tu perfil"))
	me:SetPoint("TOPLEFT", 10, -218)
	f.meText = UI.Text(right, "GameFontHighlightSmall")
	f.meText:SetPoint("TOPLEFT", 10, -238); f.meText:SetWidth(284)
	f.meBtn = UI.Button(right, L("Editar mi perfil"), 130, 22, function() UI.ShowPage("profile") end)
	f.meBtn:SetPoint("TOPLEFT", 10, -290)

	local comp = UI.Text(right, "GameFontNormal", L("Conectados por rol"))
	comp:SetPoint("TOPLEFT", 10, -326)
	f.roleText = UI.Text(right, "GameFontHighlightSmall")
	f.roleText:SetPoint("TOPLEFT", 10, -346); f.roleText:SetWidth(284)

	local motd = UI.Text(right, "GameFontNormal", L("Mensaje del día"))
	motd:SetPoint("TOPLEFT", 10, -420)
	f.motd = UI.Text(right, "GameFontHighlightSmall")
	f.motd:SetPoint("TOPLEFT", 10, -440); f.motd:SetWidth(284)

	-- cuentas regresivas de los próximos eventos, cada segundo
	local acc = 0
	f:SetScript("OnUpdate", function(_, e)
		acc = acc + e
		if acc < 1 then return end
		acc = 0
		for _, b in ipairs(f.events) do
			if b:IsShown() and b.ev then b.timer:SetText(H.EventCountdown(b.ev, true)) end
		end
	end)

	local open = UI.Check(right, L("Abrir GuildHub al entrar al juego"), function() return H.db.ui.openOnLogin end, function(v) H.db.ui.openOnLogin = v end)
	open:SetPoint("BOTTOMLEFT", 10, 10)
	-- cumpleaños próximos y ausencias de hoy (crece hacia arriba desde el pie)
	f.social = UI.Text(right, "GameFontHighlightSmall")
	f.social:SetPoint("BOTTOMLEFT", 10, 34); f.social:SetWidth(284); f.social:SetJustifyH("LEFT")
	f.socialHdr = UI.Text(right, "GameFontNormal", L("Cumpleaños y ausencias"))
	f.socialHdr:SetPoint("BOTTOMLEFT", f.social, "TOPLEFT", 0, 6)
end

local SIGN_TEXT = { yes = "|cff40ff40Asisto|r", late = "|cffffd100Tarde|r", maybe = "|cffffa040Tentativo|r", no = "|cffff4040No voy|r" }
H.SIGN_TEXT = SIGN_TEXT

local function RefreshLinks(f)
	local d = H.GuildLinks().discord
	f.discordBtn:SetShown(d ~= nil and d ~= "")
	f.signBtn.ev = nil
	for _, ev in ipairs(H.UpcomingEvents()) do
		if (ev.planner or "") ~= "" then f.signBtn.ev = ev break end
	end
	f.signBtn:SetShown(f.signBtn.ev ~= nil)
	local prev
	for _, b in ipairs({ f.signBtn, f.discordBtn }) do
		if b:IsShown() then
			b:ClearAllPoints()
			if prev then b:SetPoint("RIGHT", prev, "LEFT", -6, 0) else b:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, -3) end
			prev = b
		end
	end
end

local function Refresh(f)
	RefreshLinks(f)
	f.newPost:SetShown(H.CanEdit())
	local unv = H.Polls and H.Polls.Unvoted() or 0
	f.pollBtn:SetText(unv > 0 and (L("Encuestas (%d)")):format(unv) or L("Encuestas"))
	local since = H.prevVisit or 0
	local c = H.History.Since(since)
	local parts = {}
	local function P(n, label, color) if n and n > 0 then parts[#parts + 1] = ("|cff%s%d %s|r"):format(color, n, label) end end
	P(c.join, L("ingresos"), "40ff40"); P((c.leave or 0) + (c.kick or 0), L("bajas"), "ff4040"); P(c.promo, L("ascensos"), "40c0ff")
	P(c.demo, L("descensos"), "ffa040"); P(c.level, L("subidas de nivel"), "ffd100"); P(c.back, L("regresos"), "80ff80"); P(c.note, L("notas cambiadas"), "c0c0c0")
	f.catchup.text:SetText(since > 0 and ((L("|cffd4a017Desde tu última visita (%s):|r ")):format(H.Date(since)) .. (#parts > 0 and table.concat(parts, " · ") or L("sin novedades en el gremio")))
		or L("|cffd4a017Registro del gremio:|r el historial empieza a llenarse desde hoy."))
	local posts = H.Live("board")
	table.sort(posts, function(a, b)
		if (a.pinned and true or false) ~= (b.pinned and true or false) then return a.pinned and true or false end
		return (a.created or a.ts or 0) > (b.created or b.ts or 0)
	end)
	-- encuestas abiertas: arriba de todo, como anuncios
	if H.Polls then
		local polls = {}
		for _, p in ipairs(H.Polls.List()) do
			if H.Polls.Active(p) then
				local counts, _, total, mine = H.Polls.Results(p._key)
				local opts = {}
				for i, o in ipairs(p.opts or {}) do
					opts[#opts + 1] = (mine == i and "|cff40ff40" or "") .. o .. " (" .. (counts[i] or 0) .. ")" .. (mine == i and "|r" or "")
				end
				polls[#polls + 1] = {
					poll = p._key, author = p.author, created = p.created, ts = p.ts,
					title = L("|cff66c2ffEncuesta:|r ") .. (p.q or "?") .. (mine and L("  |cff40ff40(votaste)|r") or L("  |cffffd100(sin tu voto)|r")),
					body = table.concat(opts, " · ") .. "  |cff888888" .. (L("%d votos · cierra el %s · clic para votar")):format(total, H.Date(p.ends or 0)) .. "|r",
				}
			end
		end
		for i = #polls, 1, -1 do table.insert(posts, 1, polls[i]) end
	end
	f.posts:SetItems(posts)
	f.emptyPosts:SetShown(#posts == 0)

	-- próximos eventos
	local now = H.Now()
	local evs = {}
	for _, e in ipairs(H.Live("events")) do
		if e.when and e.when + (e.dur or 3) * 3600 > now then evs[#evs + 1] = e end
	end
	table.sort(evs, function(a, b) return a.when < b.when end)
	local signups = H.G().signups
	for i, b in ipairs(f.events) do
		local e = evs[i]
		if e then
			b.ev = e
			b.when:SetText(("%s %s"):format(H.DayName(e.when), H.Date(e.when)))
			b.title:SetText(e.title or "?")
			local pic = H.SetBanner(b.thumb, H.EventBanner(e)) and true or false
			b.thumbBg:SetShown(pic)
			b.title:SetPoint("TOPLEFT", pic and 108 or 0, -3)
			b.timer:SetText(H.EventCountdown(e, true))
			local s = signups[e.id .. "|" .. (H.Me() or "")]
			b.status:SetText(s and not s.del and SIGN_TEXT[s.status] or L("|cff888888Sin responder|r"))
			b:Show()
		else
			b:Hide()
		end
	end
	f.noEvents:SetShown(#evs == 0)

	-- perfil propio
	local p = H.MyProfile()
	local class = select(2, UnitClass("player"))
	if p and p.main then
		local ms, os = D.Spec(class, p.main), D.Spec(class, p.off)
		f.meText:SetText((L("Principal: |cffffffff%s|r\nSecundaria: |cffffffff%s|r\nProfesiones: %d registradas")):format(
			ms and ms.name or "?", os and os.name or "—", p.profs and #p.profs or 0))
	else
		f.meText:SetText(L("|cffff8040Todavía no indicaste tu especialización principal y secundaria.|r"))
	end

	-- conectados por rol
	local roles = { TANK = 0, HEALER = 0, MELEE = 0, RANGED = 0 }
	for name, r in pairs(H.roster) do
		if r.online then
			local role = H.RoleOf(name, r.class)
			roles[role] = (roles[role] or 0) + 1
		end
	end
	f.roleText:SetText((L("|T%s:14|t Tanques: %d    |T%s:14|t Sanadores: %d\n|T%s:14|t Cuerpo a cuerpo: %d    |T%s:14|t Distancia: %d")):format(
		D.ROLE_ICON.TANK, roles.TANK, D.ROLE_ICON.HEALER, roles.HEALER, D.ROLE_ICON.MELEE, roles.MELEE, D.ROLE_ICON.RANGED, roles.RANGED))

	local motd
	if C_GuildInfo and C_GuildInfo.GetMOTD then
		local ok, m = pcall(C_GuildInfo.GetMOTD)
		motd = ok and H.Plain(m) or nil
	end
	f.motd:SetText(motd and motd ~= "" and motd or L("|cff888888(sin mensaje)|r"))

	-- cumpleaños (próximos 7 días) y ausentes hoy
	local lines = {}
	for i, it in ipairs(H.Birthday.Upcoming(7)) do
		if i > 4 then break end
		local when = it.inDays == 0 and L("|cff40ff40¡hoy!|r") or it.inDays == 1 and L("mañana") or ("%02d/%02d"):format(it.d, it.m)
		lines[#lines + 1] = ("|TInterface\\Icons\\INV_Misc_Gift_01:14|t %s  %s"):format(H.ColorName(it.name, it.class), when)
	end
	local away = H.Away.OnDay(H.Away.DayStart(time()))
	if #away > 0 then
		local names = {}
		for _, a in ipairs(away) do names[#names + 1] = H.ColorName(a.who, H.roster[a.who] and H.roster[a.who].class) end
		lines[#lines + 1] = L("|cffff8080Ausentes hoy:|r ") .. table.concat(names, ", ")
	end
	f.social:SetText(#lines > 0 and table.concat(lines, "\n") or L("|cff888888Nada en los próximos 7 días. Cargá tu cumpleaños en Mi perfil y tus ausencias en el Calendario.|r"))
end

UI.RegisterPage("home", "Inicio", "Interface\\Icons\\INV_Misc_Note_01", Build, Refresh, 10)
H.LT(SIGN_TEXT)
