-- GuildHub :: núcleo (eventos, base de datos, nombres, permisos, utilidades)
local ADDON, H = ...
local L = H.L
_G.GuildHub = H
H.bootT0, H.bootM0 = debugprofilestop(), collectgarbage("count")   -- para /gh cpu inicio
H.name = ADDON
H.version = (C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(ADDON, "Version")) or "1.3.9"

local floor, format, tinsert, tremove, wipe = math.floor, string.format, table.insert, table.remove, wipe

-------------------------------------------------------------------------------
-- Valores secretos (restricciones de combate del cliente moderno)
-------------------------------------------------------------------------------
local issecret = issecretvalue or function() return false end
H.issecret = issecret
function H.Plain(v)
	if v == nil or issecret(v) then return nil end
	return v
end
local Plain = H.Plain

-- Cantidad de un objeto en las bolsas (y en el banco si includeBank). El cliente nuevo
-- lo tiene en C_Item; la función global vieja puede no existir.
function H.ItemCount(id, includeBank)
	local fn = (C_Item and C_Item.GetItemCount) or GetItemCount
	if not fn or not id then return 0 end
	local ok, n = pcall(fn, id, includeBank)
	return ok and tonumber(Plain(n)) or 0
end

function H.MessagingLocked()
	if C_ChatInfo and C_ChatInfo.InChatMessagingLockdown then
		local ok, locked = pcall(C_ChatInfo.InChatMessagingLockdown)
		return ok and locked == true
	end
	return false
end

function H.AurasSecret()
	if C_Secrets and C_Secrets.ShouldAurasBeSecret then
		local ok, s = pcall(C_Secrets.ShouldAurasBeSecret)
		return ok and s == true
	end
	return InCombatLockdown()
end

-- ¿Hay alguna restricción de combate/encuentro activa? (los datos del medidor
-- de daño y las auras se vuelven legibles cuando todas se levantan)
function H.CombatRestricted()
	if InCombatLockdown() then return true end
	local RA, T = C_RestrictedActions, Enum and Enum.AddOnRestrictionType
	if RA and RA.IsAddOnRestrictionActive and T then
		local ok1, a = pcall(RA.IsAddOnRestrictionActive, T.Combat)
		local ok2, b = pcall(RA.IsAddOnRestrictionActive, T.Encounter)
		return (ok1 and a == true) or (ok2 and b == true)
	end
	return false
end

-------------------------------------------------------------------------------
-- Eventos del juego y mensajes internos
-------------------------------------------------------------------------------
local eventFrame = CreateFrame("Frame")
local handlers = {}
local labels = {}   -- [fn] = "archivo:línea" (sólo para el medidor /gh cpu)

-------------------------------------------------------------------------------
-- Medidor de CPU (/gh cpu): cuánto tarda cada parte de GuildHub
-------------------------------------------------------------------------------
local prof, profStart
local function Site(level)
	local st = debugstack and debugstack(level, 1, 0) or ""
	local file, line = st:match("([%w_]+)%.lua\"?%]?:(%d+)")
	return file and (file .. ":" .. line) or "?"
end
-- kb: memoria que pidió (aproximada: lo que creció la memoria de Lua durante la llamada)
function H.ProfAdd(label, ms, kb)
	local r = prof and prof[label]
	if not prof then return end
	if not r then r = { n = 0, total = 0, max = 0, kb = 0 }; prof[label] = r end
	r.n, r.total = r.n + 1, r.total + ms
	if kb and kb > 0 then r.kb = r.kb + kb end
	if ms > r.max then r.max = ms end
end
-- Llama a fn midiendo cuánto tarda (y cuánta memoria pide) si el medidor está encendido.
function H.ProfCall(label, fn, ...)
	if not prof then return fn(...) end
	local t0, m0 = debugprofilestop(), collectgarbage("count")
	local a, b, c = fn(...)
	H.ProfAdd(label, debugprofilestop() - t0, collectgarbage("count") - m0)
	return a, b, c
end
function H.ProfOn() return prof ~= nil end
function H.ProfStart()
	prof, profStart = {}, GetTime()
end
local function AddonMemory()
	if UpdateAddOnMemoryUsage and GetAddOnMemoryUsage then
		pcall(UpdateAddOnMemoryUsage)
		local ok, kb = pcall(GetAddOnMemoryUsage, ADDON)
		if ok and tonumber(kb) then return tonumber(kb) end
	end
end
function H.ProfReport()
	if not prof then return end
	local list, sum, kbSum = {}, 0, 0
	for label, r in pairs(prof) do list[#list + 1] = { label = label, r = r }; sum = sum + r.total; kbSum = kbSum + r.kb end
	table.sort(list, function(a, b) return a.r.total > b.r.total end)
	local secs = math.max(1, GetTime() - profStart)
	H.Print(L("Medidor de CPU: %d s medidos; GuildHub usó %d ms en total (%.1f ms por segundo) y pidió %.1f MB de memoria."), secs, sum, sum / secs, kbSum / 1024)
	local mem = AddonMemory()
	if mem then print(string.format(L("  Memoria de GuildHub ahora: %.1f MB"), mem / 1024)) end
	for i = 1, math.min(15, #list) do
		local e = list[i]
		print(string.format("  %2d. %s  |cffffffff%d ms|r  (x%d, max %.1f ms, %.1f MB)", i, e.label, e.r.total, e.r.n, e.r.max, e.r.kb / 1024))
	end
	-- lo que más memoria pidió (no siempre coincide con lo que más tarda)
	table.sort(list, function(a, b) return a.r.kb > b.r.kb end)
	local top = {}
	for i = 1, math.min(5, #list) do
		if list[i].r.kb >= 512 then top[#top + 1] = string.format("%s %.1f MB", list[i].label, list[i].r.kb / 1024) end
	end
	if #top > 0 then print(L("  Más memoria: ") .. table.concat(top, " · ")) end
	prof = nil
end
function H.ProfToggle(arg)
	if arg == "inicio" or arg == "start" or arg == "login" then
		H.db.profBoot = true
		H.Print(L("Al recargar (/reload) o entrar, GuildHub va a medir el arranque y mostrar el resultado solo a los 90 segundos."))
		return
	end
	if not prof then
		H.ProfStart()
		H.Print(L("Medidor de CPU encendido. Jugá normalmente un rato (ideal: donde notás los tirones) y escribí /gh cpu de nuevo para ver el resultado."))
		return
	end
	H.ProfReport()
end

function H:On(event, fn)
	if not labels[fn] then labels[fn] = Site(3) end
	local list = handlers[event]
	if not list then
		list = {}
		handlers[event] = list
		if not event:find("^GH_") then
			local ok = pcall(eventFrame.RegisterEvent, eventFrame, event)
			if not ok then handlers[event] = nil return end
		end
	end
	list[#list + 1] = fn
end
function H:Fire(event, ...)
	local list = handlers[event]
	if not list then return end
	for i = 1, #list do
		local t0, m0 = prof and debugprofilestop(), prof and collectgarbage("count")
		local ok, err = pcall(list[i], ...)
		if t0 then H.ProfAdd(event .. " " .. (labels[list[i]] or "?"), debugprofilestop() - t0, collectgarbage("count") - m0) end
		if not ok then geterrorhandler()(err) end
	end
end
eventFrame:SetScript("OnEvent", function(_, event, ...) H:Fire(event, ...) end)

-- Agrupa llamadas repetidas en una sola, "delay" segundos después.
function H.Debounce(delay, fn)
	local pending = false
	local label = "espera " .. Site(3)
	return function()
		if pending then return end
		pending = true
		C_Timer.After(delay, function() pending = false; H.ProfCall(label, fn) end)
	end
end

-- Como C_Timer.NewTicker, pero visible en el medidor /gh cpu.
function H.Ticker(secs, fn)
	local label = "reloj " .. Site(3)
	return C_Timer.NewTicker(secs, function(...) return H.ProfCall(label, fn, ...) end)
end

-------------------------------------------------------------------------------
-- Impresión y utilidades
-------------------------------------------------------------------------------
H.COLOR = "|cffd4a017"
function H.Print(msg, ...)
	if select("#", ...) > 0 then msg = format(msg, ...) end
	print(H.COLOR .. "GuildHub|r: " .. tostring(msg))
end

function H.Now() return GetServerTime() end

-- Envío de chat (sólo como respuesta a un clic del jugador).
function H.SendChat(msg, chatType, language, target)
	local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
	if not send then return false end
	local ok = pcall(send, msg, chatType, language, target)
	return ok
end

local idCounter = 0
function H.NewID()
	idCounter = (idCounter + 1) % 1000
	return format("%x%03d%s", GetServerTime(), idCounter, (H.Me() or "?"):sub(1, 3))
end

function H.Trim(s) return (s or ""):match("^%s*(.-)%s*$") end
function H.Clamp(v, lo, hi) if v < lo then return lo elseif v > hi then return hi end return v end
function H.Round(v, d) local m = 10 ^ (d or 0) return floor(v * m + 0.5) / m end

function H.Abbrev(n)
	if not n then return "-" end
	if n >= 1e6 then return format("%.2fM", n / 1e6) end
	if n >= 1e4 then return format("%.1fk", n / 1e3) end
	return tostring(floor(n + 0.5))
end

function H.Date(ts, fmt)
	return date(fmt or "%d/%m %H:%M", ts)
end

-- Cuenta regresiva: semanas:días:horas:minutos:segundos (sin las unidades grandes en cero).
function H.FormatCountdown(secs)
	secs = math.max(0, floor(secs or 0))
	local w = floor(secs / 604800); secs = secs % 604800
	local d = floor(secs / 86400); secs = secs % 86400
	local h = floor(secs / 3600); secs = secs % 3600
	local m = floor(secs / 60); local s = secs % 60
	local parts = {}
	if w > 0 then parts[#parts + 1] = w .. L("sem") end
	if w > 0 or d > 0 then parts[#parts + 1] = d .. L("d") end
	parts[#parts + 1] = ("%02dh:%02dm:%02ds"):format(h, m, s)
	return table.concat(parts, ":")
end

-- Estado de un evento con cuenta regresiva (texto coloreado), según la hora del servidor.
function H.EventCountdown(ev, short)
	if not ev or not ev.when then return "" end
	local now = H.Now()
	local left = ev.when - now
	if left > 0 then
		local color = left < 3600 and "|cffff7030" or left < 86400 and "|cffffd100" or "|cffaaaaaa"
		return color .. (short and H.FormatCountdown(left) or (L("Empieza en %s")):format(H.FormatCountdown(left))) .. "|r"
	end
	local finish = ev.when + (ev.dur or 3) * 3600
	if now < finish then
		return "|cff40ff40" .. (short and L("En curso") or (L("En curso · termina en %s")):format(H.FormatCountdown(finish - now))) .. "|r"
	end
	return "|cff888888" .. L("Terminado") .. "|r"
end

local DAYS = { "Dom", "Lun", "Mar", "Mié", "Jue", "Vie", "Sáb" }
function H.DayName(ts) return DAYS[tonumber(date("%w", ts)) + 1] end

function H.CopyTable(t)
	if type(t) ~= "table" then return t end
	local c = {}
	for k, v in pairs(t) do c[k] = H.CopyTable(v) end
	return c
end

function H.MergeDefaults(dst, src)
	for k, v in pairs(src) do
		if type(v) == "table" then
			if type(dst[k]) ~= "table" then dst[k] = {} end
			H.MergeDefaults(dst[k], v)
		elseif dst[k] == nil then
			dst[k] = v
		end
	end
	return dst
end

-- Convierte un formato de GlobalStrings ("%s receives loot: %s.") en patrón Lua.
function H.FormatToPattern(fmt)
	if type(fmt) ~= "string" then return nil end
	local p = fmt:gsub("%%%d%$", "%%")                       -- "%1$s" -> "%s"
	p = p:gsub("([%(%)%.%+%-%*%?%[%]%^%$])", "%%%1")         -- escapar todo menos %
	p = p:gsub("%%s", "(.+)"):gsub("%%d", "(%%d+)")
	return "^" .. p .. "$"
end

-------------------------------------------------------------------------------
-- Nombres de personajes: siempre "Nombre-Reino" internamente.
-------------------------------------------------------------------------------
local myRealm
function H.Realm()
	if not myRealm or myRealm == "" then
		myRealm = GetNormalizedRealmName and GetNormalizedRealmName() or (GetRealmName() or ""):gsub("[%s%-]", "")
	end
	return myRealm
end

function H.FullName(name)
	name = Plain(name)
	if type(name) ~= "string" or name == "" then return nil end
	local base, realm = name:match("^(.-)%-(.+)$")
	if base then
		-- En este servidor el apellido del personaje a veces llega como si fuera el reino
		-- ("Beer-Wizard"): si el gremio lo conoce como "Beer Wizard", usar ese nombre.
		local spaced = base .. " " .. realm
		local myRealmName = H.Realm()
		if (H.roster and H.roster[spaced]) or not myRealmName or myRealmName == "" then return spaced end
		-- mismo formato siempre: reino sin espacios ni guiones (como GetNormalizedRealmName)
		realm = realm:gsub("[%s%-]", "")
		if realm == "" then return base end
		return base .. "-" .. realm
	end
	local realm = H.Realm()
	if not realm or realm == "" then return name end
	return name .. "-" .. realm
end

function H.Short(name)
	if not name then return "?" end
	return (name:gsub("%-.*$", ""))
end

local me, meOverride
function H.Me()
	if meOverride then return meOverride end
	if not me then
		local n, r = UnitName("player")
		n, r = Plain(n), Plain(r)
		if n and n ~= "" and n ~= UNKNOWNOBJECT then
			me = H.FullName((r and r ~= "") and (n .. "-" .. r) or n)
		end
	end
	return me
end

-- La lista del gremio dice cómo se llama este personaje para los demás: usar ese
-- nombre exacto como clave propia (y mudar lo guardado con otro formato).
function H.SetMe(name)
	if not name or name == meOverride then return end
	local old = H.Me()
	meOverride = name
	if not H.db or old == name or not old then return end
	local g = H.G()
	for _, coll in ipairs({ "profiles", "recipes" }) do
		local store = g[coll]
		if store and store[old] and not store[name] then
			store[name] = store[old]
			store[old] = nil
			local it = store[name]
			if type(it) == "table" then it.ts = H.Now(); it.by = name end
			if H.Sync then pcall(H.Sync.Publish, H.Sync, coll, name, it) end
		end
	end
	H:Fire("GH_DATA_CHANGED")
end

function H.UnitFullName(unit)
	local n, r = UnitName(unit)
	n, r = Plain(n), Plain(r)
	if not n or n == "" then return nil end
	if r and r ~= "" then
		-- el apellido llega separado como "reino": unirlo con espacio si así figura en el gremio
		-- (o si el servidor no usa reinos)
		local spaced = n .. " " .. r
		local realm = H.Realm()
		if (H.roster and H.roster[spaced]) or not realm or realm == "" then return spaced end
		return n .. "-" .. r
	end
	return H.FullName(n)
end

-------------------------------------------------------------------------------
-- Colores de clase
-------------------------------------------------------------------------------
function H.ClassColor(class)
	local c = class and (RAID_CLASS_COLORS and RAID_CLASS_COLORS[class])
	if c then return c.r, c.g, c.b end
	return 0.7, 0.7, 0.7
end

function H.ClassHex(class)
	local r, g, b = H.ClassColor(class)
	return format("ff%02x%02x%02x", r * 255, g * 255, b * 255)
end

function H.ColorName(name, class)
	return "|c" .. H.ClassHex(class) .. H.Short(name) .. "|r"
end

-------------------------------------------------------------------------------
-- Base de datos. Cada gremio tiene su propia partición.
-------------------------------------------------------------------------------
local DB_DEFAULTS = {
	guilds = {},
	ui = { scale = 1, openOnLogin = true, page = "home", minimap = { hide = false, angle = 220 } },
	autoinv = {
		enabled = false, keywords = "inv, 123", exact = true, who = "guild",
		autoRaid = true, maxSize = 40, onlyLeader = true,
	},
	trackers = { cd = { shown = false }, buffs = { shown = false }, mana = { shown = false }, auras = { shown = false }, summon = { shown = false }, ss = { shown = false }, pala = { shown = false }, readyCheck = true },
	lootMinQuality = 3,
	keepDays = 180,
	seenUrgent = {},
	warnBans = true,
	lang = "auto",
}

local GUILD_DEFAULTS = {
	board = {}, events = {}, rosters = {}, profiles = {}, signups = {},
	raids = {}, loot = {}, settings = {},
	bans = {}, sr = {}, recipes = {}, bank = {}, insp = {},
	dfeed = {}, gearlog = {}, logs = {}, ah = {}, mats = {}, away = {}, polls = {}, votes = {}, orders = {}, ach = {}, ahHist = {}, bis = {},
	history = {}, members = {},
	sync = {},
}

function H.GuildKey()
	if not IsInGuild() then return nil end
	local gname, _, _, grealm = GetGuildInfo("player")
	gname = Plain(gname)
	if not gname then return nil end
	return gname .. "-" .. (Plain(grealm) or H.Realm() or "")
end

local guildData, guildKeyCache
-- Datos del gremio actual (o una partición "sin gremio").
function H.G()
	local key = H.GuildKey() or guildKeyCache or "_sin_gremio_"
	if key ~= "_sin_gremio_" then guildKeyCache = key end
	local db = H.db
	-- se llama muy seguido: completar los valores por defecto sólo al cambiar de gremio
	if guildData and guildData == db.guilds[key] then return guildData end
	if not db.guilds[key] then db.guilds[key] = H.CopyTable(GUILD_DEFAULTS) end
	guildData = H.MergeDefaults(db.guilds[key], GUILD_DEFAULTS)
	return guildData
end

H:On("ADDON_LOADED", function(name)
	if name ~= ADDON then return end
	GuildHubDB = GuildHubDB or {}
	-- /gh cpu inicio: medir el arranque (una sola vez) y mostrarlo solo
	local boot = GuildHubDB.profBoot
	GuildHubDB.profBoot = nil
	if boot then
		H.ProfStart()
		if H.bootT0 then H.ProfAdd(L("leer archivos y datos guardados"), debugprofilestop() - H.bootT0, collectgarbage("count") - (H.bootM0 or 0)) end
	end
	local t0, m0 = debugprofilestop(), collectgarbage("count")
	H.db = H.MergeDefaults(GuildHubDB, DB_DEFAULTS)
	H.SetupLocale(H.db.lang)
	if H.UI and H.UI.ApplyTheme then H.UI.ApplyTheme() end
	if boot then H.ProfAdd(L("preparar datos"), debugprofilestop() - t0, collectgarbage("count") - m0) end
	H:Fire("GH_DB_READY")
	if boot then
		H:On("GH_READY", function()
			C_Timer.After(90, function() if H.ProfOn() then H.ProfReport() end end)
		end)
	end
end)

-------------------------------------------------------------------------------
-- Permisos: rango del gremio (0 = Maestro). Editores = rango <= editRank.
-------------------------------------------------------------------------------
H.roster = {}          -- [fullName] = { rank, rankName, level, class, online, zone, note }
H.rosterCount = 0
H.rosterReady = false

function H.EditRank()
	local s = H.G().settings.main
	local r = type(s) == "table" and not s.del and tonumber(s.editRank)
	return r or 1
end

function H.RankOf(name)
	local r = name and H.roster[name]
	return r and r.rank
end

function H.MyRank()
	local _, _, rankIndex = GetGuildInfo("player")
	return Plain(rankIndex)
end

-- Administradores de GuildHub: pueden configurar todo sin importar su rango.
-- Se comparan sin reino, sin espacios y sin mayúsculas.
-- Se acepta "Nombre Apellido", "Nombre-Reino" o "Nombre Apellido-Reino".
local ADMINS = { ["indrathunderhoof"] = true }
local function Squash(s) return (s:gsub("[%s%-']", ""):lower()) end
local function MatchAdmin(name)
	if type(name) ~= "string" or name == "" then return false end
	if ADMINS[Squash(name)] then return true end                       -- nombre completo (con reino)
	return ADMINS[Squash((name:gsub("%-.*$", "")))] == true             -- sólo el nombre
end
function H.IsAdmin(name)
	if not name then
		local n, r = UnitName("player")
		n, r = Plain(n), Plain(r)
		if n and (MatchAdmin(n) or MatchAdmin(n .. "-" .. (r and r ~= "" and r or (GetRealmName and GetRealmName() or "")))) then return true end
		name = H.Me()
	end
	return MatchAdmin(name)
end

function H.IsGM(name)
	if H.IsAdmin(name) then return true end
	if not name or name == H.Me() then return H.MyRank() == 0 end
	return H.RankOf(name) == 0
end

function H.CanEdit(name)
	if H.IsAdmin(name) then return true end
	local rank
	if not name or name == H.Me() then rank = H.MyRank() else rank = H.RankOf(name) end
	return rank ~= nil and rank <= H.EditRank()
end

function H.InMyGuild(name)
	return name ~= nil and H.roster[name] ~= nil
end

function H.RankNames()
	local out = {}
	local n = GuildControlGetNumRanks and GuildControlGetNumRanks() or 0
	for i = 1, n do
		out[i - 1] = GuildControlGetRankName and GuildControlGetRankName(i) or (L("Rango ") .. (i - 1))
	end
	return out, n
end

-------------------------------------------------------------------------------
-- Arranque
-------------------------------------------------------------------------------
H:On("PLAYER_ENTERING_WORLD", function(isInitialLogin, isReload)
	me = nil
	H.Me()
	if isInitialLogin or isReload then
		C_Timer.After(1, function() H:Fire("GH_READY", isInitialLogin) end)
	end
end)

SLASH_GUILDHUB1 = "/gh"
SLASH_GUILDHUB2 = "/guildhub"
SlashCmdList.GUILDHUB = function(msg)
	local cmd, rest = (msg or ""):match("^(%S*)%s*(.-)$")
	cmd = (cmd or ""):lower()
	if cmd == "cd" then H:Fire("GH_TOGGLE_TRACKER", "cd")
	elseif cmd == "buffs" then H:Fire("GH_TOGGLE_TRACKER", "buffs")
	elseif cmd == "mana" or cmd == "healers" or cmd == "sanadores" then H:Fire("GH_TOGGLE_TRACKER", "mana")
	elseif cmd == "auras" or cmd == "aura" then H:Fire("GH_TOGGLE_TRACKER", "auras")
	elseif cmd == "pre" or cmd == "consumibles" or cmd == "cons" or cmd == "consumables" or cmd == "prepull" then if H.PrePull then H.PrePull.Show() end
	elseif cmd == "consejo" or cmd == "council" or cmd == "lc" then if H.CouncilUI then H.CouncilUI.Toggle() end
	elseif cmd == "dados" or cmd == "roll" or cmd == "rolls" or cmd == "dice" or cmd == "tiradas" then if H.Rolls then H.Rolls.Show() end
	elseif cmd == "abalorios" or cmd == "trinkets" or cmd == "trinket" then if H.Trinkets then H.Trinkets.Toggle() end
	elseif cmd == "guia" or cmd == "guía" or cmd == "guide" or cmd == "guides" or cmd == "jefes" or cmd == "bosses" then if H.BossGuide then H.BossGuide.Open(nil, "guide") end
	elseif cmd == "encuestas" or cmd == "polls" or cmd == "encuesta" then if H.Polls then H.Polls.Show() end
	elseif cmd == "pedidos" or cmd == "orders" then if H.Orders then H.Orders.Show() end
	elseif cmd == "reclutar" or cmd == "recruit" then if H.Recruit then H.Recruit.Show() end
	elseif cmd == "noche" or cmd == "night" then if H.Summary then H.Summary.ShowNight() end
	elseif cmd == "progreso" or cmd == "me" or cmd == "progress" then if H.Summary then H.Summary.ShowMine() end
	elseif cmd == "logros" or cmd == "medallas" or cmd == "achievements" or cmd == "medals" then if H.ShowAchievements then H.ShowAchievements() end
	elseif cmd == "cpu" then H.ProfToggle((rest or ""):lower())
	elseif cmd == "sync" then H:Fire("GH_FORCE_SYNC")
	elseif cmd == "inv" or cmd == "invite" or cmd == "autoinvite" then
		H.db.autoinv.enabled = not H.db.autoinv.enabled
		H.Print(L("Auto-invitar: %s"), H.db.autoinv.enabled and L("|cff40ff40activado|r") or L("|cffff4040desactivado|r"))
	elseif cmd == "invocar" or cmd == "summon" or cmd == "summons" or cmd == "invocaciones" then H:Fire("GH_TOGGLE_TRACKER", "summon")
	elseif cmd == "piedras" or cmd == "soulstones" or cmd == "ss" then H:Fire("GH_TOGGLE_TRACKER", "ss")
	elseif cmd == "equipo" or cmd == "gear" or cmd == "encantamientos" or cmd == "enchants" then
		if H.Trackers then H.Trackers.ShowBuffs(true); if H.Trackers.buffFrame.SetMode then H.Trackers.buffFrame.SetMode("gear") end end
	elseif cmd == "paladin" or cmd == "paladín" or cmd == "auraspala" or cmd == "paladinauras" then H:Fire("GH_TOGGLE_TRACKER", "pala")
	elseif cmd == "prueba" or cmd == "test" then if H.Trackers then H.Trackers.SetTest() end
	elseif cmd == "novedades" or cmd == "whatsnew" or cmd == "nuevo" then if H.WhatsNew then H.WhatsNew.Show() end
	elseif cmd == "tutorial" or cmd == "bienvenida" or cmd == "welcome" then
		if H.Welcome then H.Welcome.Open(1) end
	elseif cmd == "links" or cmd == "enlaces" or cmd == "link" then
		H.UI.ShowLinks()
	elseif cmd == "config" or cmd == "options" or cmd == "opciones" then
		H.OpenOptions()
	elseif cmd == "debug" then
		local p = H.MyProfile and H.MyProfile()
		H.Print("me=%s  guild=%s  admin=%s  edit=%s  lang=%s", tostring(H.Me()), tostring(H.GuildKey()), tostring(H.IsAdmin()), tostring(H.CanEdit()), tostring(H.lang))
		if p then
			H.Print("profile: main=%s off=%s profs=%d ts=%s", tostring(p.main), tostring(p.off), p.profs and #p.profs or 0, tostring(p.ts))
		end
		local list = H.ReadMyProfessions and H.ReadMyProfessions() or {}
		local names = {}
		for _, pr in ipairs(list) do names[#names + 1] = pr.id .. ":" .. tostring(pr.rank) end
		H.Print("detected profs: %s", #names > 0 and table.concat(names, ", ") or "none")
		local inRoster = H.Me() and H.roster[H.Me()]
		H.Print("in roster as me: %s", inRoster and "yes" or "no")
	elseif cmd == "sondeo" or cmd == "probe" then
		if H.Char and H.Char.Probe then H.Char.Probe() end
	elseif cmd == "help" or cmd == "ayuda" or cmd == "?" then
		H.Print(L("/gh (abrir), /gh cd (cooldowns de banda), /gh buffs (control de beneficios), /gh equipo (equipo sin encantar), /gh mana (maná de sanadores), /gh auras (rastreador de auras), /gh paladin (auras de paladín), /gh invocar (invocaciones), /gh piedras (piedras de alma), /gh prueba (modo de prueba), /gh novedades (qué hay de nuevo), /gh pre (consumibles antes del pull), /gh dados (tiradas), /gh abalorios (ventana de abalorios), /gh guia (guías de jefes), /gh consejo (consejo de botín), /gh noche (resumen de la noche), /gh progreso (mi progreso), /gh logros (logros y medallas), /gh encuestas, /gh pedidos (pedidos de fabricación), /gh reclutar, /gh inv (auto-invitar on/off), /gh sync (forzar sincronización), /gh links (enlaces del gremio), /gh config (opciones)"))
	else
		H:Fire("GH_TOGGLE_MAIN", cmd ~= "" and cmd or nil)
	end
end

function GuildHub_OnCompartmentClick() H:Fire("GH_TOGGLE_MAIN") end
H.LT(DAYS)

-------------------------------------------------------------------------------
-- Acciones que el cliente le bloquea a GuildHub: se anotan (por función) y las
-- funciones automáticas que las usan dejan de intentarlo, así no vuelve a
-- aparecer el aviso de "acción bloqueada".
-------------------------------------------------------------------------------
local function OnBlocked(addon, func)
	addon, func = Plain(addon), Plain(func)
	if addon ~= ADDON or type(func) ~= "string" or not H.db then return end
	local key = func:match("^([%w_%.:]+)") or func
	H.db.blocked = H.db.blocked or {}
	if H.db.blocked[key] then return end
	H.db.blocked[key] = H.Now and H.Now() or time()
	H.Print(L("El juego no deja que los addons usen «%s»: GuildHub deja de intentarlo automáticamente."), key)
end
H:On("ADDON_ACTION_BLOCKED", OnBlocked)
H:On("ADDON_ACTION_FORBIDDEN", OnBlocked)

-- ¿El cliente ya le bloqueó esta función a GuildHub?
function H.IsBlocked(name)
	return H.db and H.db.blocked and H.db.blocked[name] and true or false
end
