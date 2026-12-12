-- GuildHub :: registro del gremio (altas, bajas, ascensos, niveles, notas),
-- inactividad, alters y lista negra compartida.
--
-- Fuentes:
--   * diferencias entre dos lecturas de la lista del gremio (se guarda una foto);
--   * el registro de eventos del servidor (invitaciones, expulsiones, ascensos),
--     que aporta quién invitó/expulsó/ascendió. El historial propio no tiene
--     el límite de entradas del servidor.
local _, H = ...
local L = H.L
local Plain = H.Plain

local Hist = {}
H.History = Hist

local MAX_ENTRIES = 3000
Hist.KIND = {
	join   = { text = "Ingreso",       color = "40ff40" },
	leave  = { text = "Baja",          color = "ff4040" },
	kick   = { text = "Expulsión",     color = "ff4040" },
	promo  = { text = "Ascenso",       color = "40c0ff" },
	demo   = { text = "Descenso",      color = "ffa040" },
	level  = { text = "Nivel",         color = "ffd100" },
	note   = { text = "Nota",          color = "c0c0c0" },
	onote  = { text = "Nota oficial",  color = "c0a0ff" },
	back   = { text = "Regreso",       color = "80ff80" },
	ban    = { text = "Lista negra",   color = "ff40ff" },
}

local function Log(kind, name, extra, actor, t)
	local g = H.G()
	local h = g.history
	h[#h + 1] = { t = t or H.Now(), k = kind, n = name, x = extra, a = actor,
		c = H.roster[name] and H.roster[name].class or (g.members[name] and g.members[name].c) }
	if #h > MAX_ENTRIES then
		local cut = #h - MAX_ENTRIES
		for i = 1, #h - cut do h[i] = h[i + cut] end
		for i = #h, #h - cut + 1, -1 do h[i] = nil end
	end
	H:Fire("GH_HISTORY", kind, name)
end
Hist.Log = Log

-------------------------------------------------------------------------------
-- Alters: perfil declarado o nota pública/oficial ("alt de X", "alt X", "X alt")
-------------------------------------------------------------------------------
local shortIndex = {}
local function ResolveShort(short)
	if not short or short == "" then return nil end
	short = short:lower()
	return shortIndex[short]
end

local ALT_PATTERNS = {
	"^%s*alt[%s:%-]+de%s+([^%s%p]+)", "^%s*alt[%s:%-]+of%s+([^%s%p]+)", "^%s*alt[%s:%-]+([^%s%p]+)",
	"^%s*([^%s%p]+)[%s']+s?%s*alt%s*$", "alter%s+de%s+([^%s%p]+)",
}

local function RawMainOf(name)
	local p = H.G().profiles[name]
	if p and type(p.alt) == "string" and p.alt ~= "" then
		local full = ResolveShort(p.alt:gsub("%-.*$", "")) or H.FullName(p.alt)
		if full and full ~= name then return full end
	end
	local r = H.roster[name]
	if r then
		for _, note in ipairs({ r.note or "", r.onote or "" }) do
			local low = note:lower()
			for _, pat in ipairs(ALT_PATTERNS) do
				local m = low:match(pat)
				local full = m and ResolveShort(m)
				if full and full ~= name then return full end
			end
		end
	end
	return nil
end

-- Guardado: se pide miles de veces seguidas (cumpleaños, ausencias, alters) y cada vez
-- pasaba las notas a minúsculas y probaba los patrones. Se vacía cuando cambia la lista
-- del gremio o llegan perfiles.
local mainCache = {}
function H.MainOf(name)
	if not name then return nil end
	local m = mainCache[name]
	if m == nil then
		m = RawMainOf(name) or false
		mainCache[name] = m
	end
	return m or nil
end
H:On("GH_ROSTER_UPDATED", function() wipe(mainCache) end)
H:On("GH_DATA_CHANGED", function(coll) if coll == "profiles" or not coll then wipe(mainCache) end end)

-- Grupo de personajes de una persona: { main, alt1, alt2... }
function Hist.Groups()
	local groups, mainOf = {}, {}
	for name in pairs(H.roster) do
		local main = H.MainOf(name) or name
		if not H.roster[main] then main = name end
		mainOf[name] = main
		local gr = groups[main]
		if not gr then gr = { main = main, chars = {} }; groups[main] = gr end
		gr.chars[#gr.chars + 1] = name
	end
	return groups, mainOf
end

-------------------------------------------------------------------------------
-- Lista negra
-------------------------------------------------------------------------------
function H.IsBanned(name)
	if not name then return nil end
	local short = H.Short(name):lower()
	for key, b in pairs(H.G().bans) do
		if type(b) == "table" and not b.del and H.Short(key):lower() == short then return b end
	end
	return nil
end

local warned = {}
local function WarnBan(name, where)
	if not H.db.warnBans then return end
	local b = H.IsBanned(name)
	if not b then return end
	local k = name .. where
	if warned[k] and GetTime() - warned[k] < 600 then return end
	warned[k] = GetTime()
	local msg = (L("|cffff40ffLista negra:|r %s %s. Motivo: %s")):format(H.Short(name), where, b.reason or "?")
	H.Print(msg)
	if RaidNotice_AddMessage and RaidWarningFrame then
		RaidNotice_AddMessage(RaidWarningFrame, msg, { r = 1, g = 0.25, b = 1 })
	end
	PlaySound(SOUNDKIT and SOUNDKIT.RAID_WARNING or 8959)
end
H.WarnBan = WarnBan

H:On("GROUP_ROSTER_UPDATE", H.Debounce(2, function()
	if not IsInGroup() then return end
	local n = GetNumGroupMembers()
	for i = 1, n do
		local unit = IsInRaid() and ("raid" .. i) or (i == 1 and "player" or ("party" .. (i - 1)))
		local name = UnitExists(unit) and H.UnitFullName(unit)
		if name and name ~= H.Me() then WarnBan(name, L("está en tu grupo")) end
	end
end))
H:On("PARTY_INVITE_REQUEST", function(sender)
	sender = Plain(sender)
	if sender then WarnBan(H.FullName(sender), L("te invita a su grupo")) end
end)
H:On("TRADE_SHOW", function()
	local name = H.UnitFullName("npc")
	if name then WarnBan(name, L("abrió un comercio contigo")) end
end)

-------------------------------------------------------------------------------
-- Diferencias entre lecturas de la lista del gremio
-------------------------------------------------------------------------------
local function ShowsOffline()
	if GetGuildRosterShowOffline then
		local ok, v = pcall(GetGuildRosterShowOffline)
		if ok and v == false then return false end
	end
	return true
end

H:On("GH_ROSTER_UPDATED", function()
	if not IsInGuild() or not H.rosterReady then return end
	local g = H.G()
	local snap = g.members
	local now = H.Now()
	wipe(shortIndex)
	local count = 0
	for name in pairs(H.roster) do shortIndex[H.Short(name):lower()] = name; count = count + 1 end
	wipe(mainCache)   -- con el índice nuevo, recalcular los principales
	local firstScan = next(snap) == nil
	local active = 0
	for _, s in pairs(snap) do if not s.gone then active = active + 1 end end

	for name, r in pairs(H.roster) do
		local s = snap[name]
		if not s then
			s = { rk = r.rank, rn = r.rankName, lv = r.level, n = r.note, o = r.onote }
			snap[name] = s
			if not firstScan then
				s.first = now
				Log("join", name, nil, nil)
				WarnBan(name, L("entró al gremio"))
			end
		else
			if s.gone then
				s.gone = nil; s.first = now
				Log("join", name, "reingreso")
				WarnBan(name, L("volvió al gremio"))
			end
			if s.rk and r.rank ~= s.rk then
				Log(r.rank < s.rk and "promo" or "demo", name, ("%s » %s"):format(s.rn or "?", r.rankName or "?"))
			end
			if s.lv and r.level > s.lv and (r.level >= 60 or math.floor(r.level / 10) > math.floor(s.lv / 10)) then
				Log("level", name, (L("nivel %d")):format(r.level))
			end
			if s.n ~= nil and r.note ~= nil and r.note ~= s.n then
				Log("note", name, ("\"%s\" » \"%s\""):format(s.n, r.note))
			end
			if s.o ~= nil and r.onote ~= nil and r.onote ~= s.o then
				Log("onote", name, ("\"%s\" » \"%s\""):format(s.o, r.onote))
			end
			-- regreso tras una ausencia larga
			if r.online and s.lastOn and now - s.lastOn > 30 * 86400 then
				Log("back", name, (L("tras %d días")):format(math.floor((now - s.lastOn) / 86400)))
			end
			s.rk, s.rn, s.lv = r.rank, r.rankName, r.level
			if r.note ~= nil then s.n = r.note end
			if r.onote ~= nil then s.o = r.onote end
		end
		s.c = r.class
		s.seen = now
		if r.online then s.lastOn = now
		elseif r.off then
			local est = now - math.floor(r.off * 86400)
			if not s.lastOn or est > s.lastOn then s.lastOn = est end
		end
	end

	-- Bajas: sólo con la lista completa (incluye desconectados) y sin caídas bruscas.
	if not firstScan and ShowsOffline() and count >= active * 0.7 then
		for name, s in pairs(snap) do
			if not s.gone and not H.roster[name] then
				s.gone = now
				Log("leave", name)
			end
		end
	end
	if C_GuildInfo and C_GuildInfo.QueryGuildEventLog then pcall(C_GuildInfo.QueryGuildEventLog)
	elseif QueryGuildEventLog then pcall(QueryGuildEventLog) end
end)

-------------------------------------------------------------------------------
-- Registro del servidor: agrega autor (quién invitó/expulsó/ascendió)
-------------------------------------------------------------------------------
local SRV_KIND = { invite = "join", join = "join", promote = "promo", demote = "demo", remove = "kick", quit = "leave" }

H:On("GUILD_EVENT_LOG_UPDATE", function()
	local num = GetNumGuildEvents and GetNumGuildEvents() or 0
	if num == 0 or not GetGuildEventInfo then return end
	local g = H.G()
	local h = g.history
	local now = H.Now()
	for i = 1, num do
		local ok, typ, p1, p2, rank, y, mo, d, hr = pcall(GetGuildEventInfo, i)
		typ, p1, p2 = ok and Plain(typ), ok and Plain(p1), ok and Plain(p2)
		local kind = typ and SRV_KIND[typ]
		if kind and p1 then
			local t = now - ((((Plain(y) or 0) * 365 + (Plain(mo) or 0) * 30 + (Plain(d) or 0)) * 24 + (Plain(hr) or 0)) * 3600)
			-- el sujeto es p2 en invitaciones/ascensos/expulsiones; p1 en ingreso/abandono
			local subject, actor = p1, nil
			if typ == "invite" or typ == "promote" or typ == "demote" or typ == "remove" then subject, actor = p2 or p1, p1 end
			subject = H.FullName(subject); actor = actor and H.FullName(actor)
			if typ == "invite" then kind = "invite" end
			-- buscar una entrada propia equivalente (±2 días) para enriquecerla
			local found
			for j = #h, math.max(1, #h - 400), -1 do
				local e = h[j]
				if e.n == subject and math.abs(e.t - t) < 2 * 86400
					and (e.k == kind or (kind == "invite" and e.k == "join") or (kind == "kick" and e.k == "leave")) then
					found = e
					break
				end
			end
			if found then
				if actor and not found.a then found.a = actor end
				if kind == "kick" then found.k = "kick" end
				found.srv = true
			elseif kind ~= "invite" and kind ~= "join" or typ == "join" then
				-- sólo agregamos lo que no vimos nosotros y es reciente (≤ 30 días)
				if now - t < 30 * 86400 then
					local exists
					for j = #h, math.max(1, #h - 400), -1 do
						local e = h[j]
						if e.srv and e.n == subject and e.k == kind and math.abs(e.t - t) < 2 * 86400 then exists = true break end
					end
					if not exists then
						h[#h + 1] = { t = t, k = kind, n = subject, a = actor, srv = true,
							x = (kind == "promo" or kind == "demo") and Plain(rank) and ("a " .. Plain(rank)) or nil }
					end
				end
			end
		end
	end
	table.sort(h, function(a, b) return a.t < b.t end)
end)

-------------------------------------------------------------------------------
-- Última visita (para el resumen "desde tu última visita")
-------------------------------------------------------------------------------
H:On("GH_READY", function(isInitialLogin)
	if not IsInGuild() then return end
	local g = H.G()
	if isInitialLogin or not H.prevVisit then H.prevVisit = g.lastVisit or 0 end
end)
H:On("PLAYER_LOGOUT", function()
	if IsInGuild() and H.db then H.G().lastVisit = H.Now() end
end)

-- Resumen de lo ocurrido desde una fecha
function Hist.Since(ts)
	local out = {}
	for _, e in ipairs(H.G().history) do
		if e.t > ts then out[e.k] = (out[e.k] or 0) + 1 end
	end
	return out
end

-- Fecha de ingreso conocida (o primera vez visto por el addon)
function Hist.JoinDate(name)
	local s = H.G().members[name]
	return s and s.first, s and s.lastOn
end
H.LT(Hist.KIND)
