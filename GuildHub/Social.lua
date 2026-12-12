-- GuildHub :: módulos activables, expulsar, aviso de versión, cumpleaños, ausencias y
-- bloqueos de banda de la semana.
--
-- Cumpleaños: se guarda una vez por cuenta (lo comparten todos tus personajes) y viaja en
-- el perfil de cada personaje. Ausencias: colección "away" (cada uno edita las suyas).
-- Bloqueos: cada jugador lee los suyos (el juego sólo da los propios) y los comparte en su
-- perfil al salir de la banda.
local _, H = ...
local L = H.L
local Plain = H.Plain

-------------------------------------------------------------------------------
-- Módulos (secciones) que cada uno puede desactivar
-------------------------------------------------------------------------------
-- Inicio, Miembros, Mi perfil y Ajustes no se pueden apagar.
H.FIXED_PAGES = { home = true, members = true, profile = true, settings = true }

function H.ModuleOn(key)
	return not (H.db and H.db.modsOff and H.db.modsOff[key])
end

function H.SetModule(key, on)
	if H.FIXED_PAGES[key] then return end
	H.db.modsOff = H.db.modsOff or {}
	H.db.modsOff[key] = (not on) or nil
	H:Fire("GH_MODULES")
end

-------------------------------------------------------------------------------
-- Expulsar del gremio (sólo con el permiso del rango y a rangos inferiores)
-------------------------------------------------------------------------------
function H.CanKick(name)
	if not name or name == H.Me() or not H.roster[name] then return false end
	local fn = CanGuildRemove or (C_GuildInfo and C_GuildInfo.CanGuildRemove)
	if not fn then return false end
	local ok, can = pcall(fn)
	if not ok or not Plain(can) then return false end
	local mine = H.MyRank()
	return mine ~= nil and (H.roster[name].rank or 0) > mine
end

function H.Kick(name)
	if not H.CanKick(name) then
		H.Print(L("Tu rango no puede expulsar a %s."), H.Short(name or "?"))
		return
	end
	H.UI.Confirm((L("¿Expulsar a %s del gremio?\nNo se puede deshacer.")):format(H.Short(name)), function()
		if not H.CanKick(name) then return end
		-- en el mismo reino el juego espera el nombre sin reino
		local target = name
		local short, realm = name:match("^(.-)%-(.+)$")
		if realm and realm == H.Realm() then target = short end
		if C_GuildInfo and C_GuildInfo.RemoveFromGuild then C_GuildInfo.RemoveFromGuild(target)
		elseif GuildUninvite then GuildUninvite(target) end
		H.Print(L("Expulsaste a %s del gremio."), H.Short(name))
		C_Timer.After(1, H.RequestRoster)
	end)
end

-------------------------------------------------------------------------------
-- Aviso de versión nueva
-------------------------------------------------------------------------------
local function VerNum(v)
	local a, b, c = tostring(v or ""):match("^(%d+)%.?(%d*)%.?(%d*)")
	if not a then return nil end
	return tonumber(a) * 1000000 + (tonumber(b) or 0) * 1000 + (tonumber(c) or 0)
end

local warned = false
function H.NoteVersion(v)
	local theirs, mine = VerNum(v), VerNum(H.version)
	if not theirs or not mine or theirs <= mine then return end
	if H.newerVersion and (VerNum(H.newerVersion) or 0) >= theirs then return end
	H.newerVersion = tostring(v)
	if warned then return end
	warned = true
	C_Timer.After(6, function()
		H.Print(L("Hay una versión nueva de GuildHub (%s; tenés %s). Actualizala desde CurseForge."), H.newerVersion, H.version)
	end)
end

-- También por los perfiles recientes del gremio (por si nadie saluda en esta sesión).
H:On("GH_READY", function()
	C_Timer.After(40, function()
		if not IsInGuild() then return end
		local recent = H.Now() - 30 * 86400
		for name, p in pairs(H.G().profiles) do
			if type(p) == "table" and p.ver and (p.ts or 0) > recent and H.roster[name] then H.NoteVersion(p.ver) end
		end
	end)
end)

-------------------------------------------------------------------------------
-- Personas: un personaje y sus alters cuentan como una sola
-------------------------------------------------------------------------------
-- (H.MainOf ya guarda el resultado; ver History.lua)
local bdayIndex       -- [persona] = código mmdd (se arma una vez por cambio)
local function Person(name) return name and (H.MainOf(name) or name) end
H.PersonOf = Person
local function ForgetPeople() bdayIndex = nil end
H:On("GH_ROSTER_UPDATED", ForgetPeople)
H:On("GH_DATA_CHANGED", function(coll) if coll == "profiles" or not coll then ForgetPeople() end end)

-------------------------------------------------------------------------------
-- Cumpleaños (por cuenta)
-------------------------------------------------------------------------------
local Bday = {}
H.Birthday = Bday

-- Código mmdd (0 = sin cargar).
function Bday.Mine()
	local b = H.db and H.db.bday
	if type(b) == "table" and b.d and b.m then return b.d, b.m end
end

local function Code(d, m) return (d and m) and (m * 100 + d) or 0 end

local function PublishMine()
	if not IsInGuild() or not H.Me() then return end
	local p = H.MyProfile()
	if not p then return end
	local code = Code(Bday.Mine())
	if (p.bday or 0) ~= code then H.UpdateMyProfile({ bday = code }) end
end

function Bday.Set(d, m)
	if d and m then H.db.bday = { d = d, m = m } else H.db.bday = nil end
	PublishMine()
end

H:On("GH_READY", function() C_Timer.After(12, PublishMine) end)

-- Cumpleaños de una persona (cualquiera de sus personajes que lo haya compartido).
function Bday.Of(name)
	local profiles = H.G().profiles
	local function Get(n)
		local p = profiles[n]
		local c = type(p) == "table" and tonumber(p.bday)
		if c and c > 0 then return c % 100, math.floor(c / 100) end
	end
	local d, m = Get(name)
	if d then return d, m end
	-- otro personaje de la misma persona: índice armado de una sola pasada por el gremio
	-- (antes se recorría todo el gremio por cada miembro: cientos de miles de vueltas)
	if not bdayIndex then
		bdayIndex = {}
		for other in pairs(H.roster) do
			local od, om = Get(other)
			if od then
				local person = Person(other)
				if not bdayIndex[person] then bdayIndex[person] = Code(od, om) end
			end
		end
	end
	local c = bdayIndex[Person(name)]
	if c and c > 0 then return c % 100, math.floor(c / 100) end
end

-- Próximos cumpleaños (hoy incluido) en `days` días: { name, d, m, inDays }, uno por persona.
function Bday.Upcoming(days)
	local out, seen = {}, {}
	local now = time()
	local today = date("*t", now)
	local t0 = time({ year = today.year, month = today.month, day = today.day, hour = 12 })
	for name, r in pairs(H.roster) do
		local d, m = Bday.Of(name)
		local person = Person(name)
		if d and (not seen[person] or (r.online and not seen[person].online)) then
			local y = today.year
			local when = time({ year = y, month = m, day = d, hour = 12 })
			if when < t0 then when = time({ year = y + 1, month = m, day = d, hour = 12 }) end
			local inDays = math.floor((when - t0) / 86400 + 0.5)
			if inDays <= days then
				local it = { name = name, d = d, m = m, inDays = inDays, online = r.online, class = r.class }
				if seen[person] then
					for i, o in ipairs(out) do if o == seen[person] then out[i] = it end end
				else
					out[#out + 1] = it
				end
				seen[person] = it
			end
		end
	end
	table.sort(out, function(a, b) if a.inDays ~= b.inDays then return a.inDays < b.inDays end return a.name < b.name end)
	return out
end

-- Aniversarios en el gremio: sólo con una fecha de ingreso registrada de verdad.
function Bday.Anniversaries()
	local out = {}
	local today = date("*t")
	local seen = {}
	for _, e in ipairs(H.G().history) do
		if e.k == "join" and e.n and H.roster[e.n] and not seen[e.n] then
			seen[e.n] = true
			local j = date("*t", e.t)
			local years = today.year - j.year
			if years >= 1 and j.month == today.month and j.day == today.day then
				out[#out + 1] = { name = e.n, years = years, class = H.roster[e.n].class }
			end
		end
	end
	return out
end

-- Aviso al entrar: una vez por día.
H:On("GH_READY", function()
	C_Timer.After(20, function()
		if not IsInGuild() or not H.rosterReady then return end
		local key = date("%Y%m%d")
		local g = H.G()
		if g.bdayShown == key then return end
		g.bdayShown = key
		local names = {}
		for _, it in ipairs(Bday.Upcoming(0)) do names[#names + 1] = H.ColorName(it.name, it.class) end
		if #names > 0 then
			H.Print(L("|TInterface\\Icons\\INV_Misc_Gift_01:14|t Hoy cumple años: %s. ¡Saludalo en el gremio!"), table.concat(names, ", "))
		end
		for _, it in ipairs(Bday.Anniversaries()) do
			H.Print(L("|TInterface\\Icons\\INV_Misc_Gift_01:14|t %s cumple %d año(s) en el gremio."), H.ColorName(it.name, it.class), it.years)
		end
	end)
end)

-------------------------------------------------------------------------------
-- Ausencias avisadas (colección "away": clave id|dueño)
-------------------------------------------------------------------------------
local Away = {}
H.Away = Away

local function DayStart(ts)
	local t = date("*t", ts)
	return time({ year = t.year, month = t.month, day = t.day, hour = 0 })
end
Away.DayStart = DayStart

function Away.Add(from, to, why)
	local me = H.Me()
	if not me or not IsInGuild() then return end
	if to < from then from, to = to, from end
	local id = ("%x%x"):format(H.Now(), math.random(0, 4095))
	H.Sync:Publish("away", id .. "|" .. me, { from = DayStart(from), to = DayStart(to) + 86399, why = why ~= "" and why or nil })
end

function Away.Remove(key) H.Sync:Delete("away", key) end

-- Todas las ausencias vigentes o futuras: { key, who, from, to, why }.
function Away.All()
	local out = {}
	local now = H.Now()
	for key, it in pairs(H.G().away) do
		if type(it) == "table" and not it.del and it.to and it.to >= now - 86400 then
			out[#out + 1] = { key = key, who = key:match("|(.+)$"), from = it.from, to = it.to, why = it.why }
		end
	end
	table.sort(out, function(a, b) return a.from < b.from end)
	return out
end

function Away.Mine()
	local out = {}
	local me = H.Me()
	local person = me and Person(me)
	for _, a in ipairs(Away.All()) do
		if a.who and Person(a.who) == person then out[#out + 1] = a end
	end
	return out
end

-- Ausencia de un jugador (o de otro personaje de la misma persona) en un momento dado.
function Away.At(name, ts)
	local person = Person(name)
	for _, a in ipairs(Away.All()) do
		if ts >= a.from and ts <= a.to and a.who and (a.who == name or Person(a.who) == person) then return a end
	end
end

-- Ausentes un día dado: lista { name, why }, uno por persona.
function Away.OnDay(dayStart)
	local out, seen = {}, {}
	for _, a in ipairs(Away.All()) do
		if a.from <= dayStart + 86399 and a.to >= dayStart and a.who then
			local person = Person(a.who)
			if not seen[person] then seen[person] = true; out[#out + 1] = a end
		end
	end
	return out
end

-- "dd/mm" o "dd/mm/aaaa" -> marca de tiempo (sin año: la próxima vez que llega esa fecha).
function Away.ParseDate(text)
	local d, m, y = (text or ""):match("^%s*(%d%d?)[/%-%.](%d%d?)[/%-%.]?(%d*)%s*$")
	d, m, y = tonumber(d), tonumber(m), tonumber(y)
	if not d or not m or m < 1 or m > 12 or d < 1 or d > 31 then return nil end
	local today = date("*t")
	if y and y < 100 then y = 2000 + y end
	local ts = time({ year = y or today.year, month = m, day = d, hour = 0 })
	if not y and ts < time({ year = today.year, month = today.month, day = today.day, hour = 0 }) - 86400 then
		ts = time({ year = today.year + 1, month = m, day = d, hour = 0 })
	end
	return ts
end

-------------------------------------------------------------------------------
-- Bloqueos de banda de la semana
-------------------------------------------------------------------------------
local Locks = {}
H.Locks = Locks

local function ReadLocks()
	local out = {}
	local n = GetNumSavedInstances and GetNumSavedInstances() or 0
	for i = 1, n do
		local name, _, reset, _, locked, _, _, isRaid, maxPlayers, _, numEnc, encProg = GetSavedInstanceInfo(i)
		name, reset = Plain(name), Plain(reset)
		if name and Plain(locked) and Plain(isRaid) and reset and reset > 0 then
			local killed = {}
			for j = 1, Plain(numEnc) or 0 do
				local boss, _, isKilled = GetSavedInstanceEncounterInfo(i, j)
				if Plain(isKilled) and Plain(boss) then killed[#killed + 1] = Plain(boss) end
			end
			out[#out + 1] = { n = name, r = H.Now() + reset, p = Plain(encProg) or #killed, t = Plain(numEnc) or 0, k = killed, s = Plain(maxPlayers) }
		end
	end
	table.sort(out, function(a, b) return a.n < b.n end)
	return out
end

local function Sig(list)
	local t = {}
	for _, l in ipairs(list or {}) do t[#t + 1] = ("%s:%d:%d"):format(l.n or "?", l.p or 0, math.floor(((l.r or 0) + 1800) / 3600)) end
	return table.concat(t, ",")
end

local function InRaidInstance()
	local inside, kind = IsInInstance()
	return Plain(inside) and Plain(kind) == "raid"
end

local function PublishLocks()
	if not IsInGuild() or not H.Me() then return end
	-- dentro de la banda se espera a salir: el canal queda libre para la raid
	if InRaidInstance() or InCombatLockdown() then return end
	local p = H.MyProfile()
	if not p then return end
	local list = ReadLocks()
	if Sig(list) ~= Sig(p.lock) then H.UpdateMyProfile({ lock = list }) end
end
local QueueLocks = H.Debounce(3, PublishLocks)
H:On("UPDATE_INSTANCE_INFO", QueueLocks)
H:On("GH_READY", function() C_Timer.After(15, function() if RequestRaidInfo then RequestRaidInfo() end end) end)
H:On("PLAYER_ENTERING_WORLD", function() C_Timer.After(5, function() if RequestRaidInfo then RequestRaidInfo() end end) end)
H:On("ENCOUNTER_END", function() C_Timer.After(10, function() if RequestRaidInfo then RequestRaidInfo() end end) end)

-- Bloqueos vigentes de un jugador: lista { n, r, p, t, k }.
function Locks.Of(name)
	local p = H.G().profiles[name]
	local out = {}
	if type(p) ~= "table" or type(p.lock) ~= "table" then return out end
	local now = H.Now()
	for _, l in ipairs(p.lock) do
		if type(l) == "table" and (tonumber(l.r) or 0) > now then out[#out + 1] = l end
	end
	return out
end

function Locks.Text(l)
	local left = (tonumber(l.r) or 0) - H.Now()
	local d, h = math.floor(left / 86400), math.floor((left % 86400) / 3600)
	return (L("%s: %d/%d jefes · reinicio en %s")):format(l.n or "?", l.p or 0, l.t or 0, d > 0 and (L("%dd %dh")):format(d, h) or (L("%dh")):format(h))
end

-- Tooltip con los bloqueos de un jugador.
function Locks.AddToTooltip(tip, name)
	local list = Locks.Of(name)
	if #list == 0 then return end
	tip:AddLine(L("|TInterface\\Buttons\\LockButton-Locked-Up:14|t Bloqueado esta semana:"), 1, 0.82, 0)
	for _, l in ipairs(list) do
		tip:AddLine("  " .. Locks.Text(l), 0.9, 0.9, 0.9)
		if l.k and #l.k > 0 then tip:AddLine("    " .. table.concat(l.k, ", "), 0.6, 0.6, 0.6, true) end
	end
end

-- Resumen para un grupo de jugadores: "Onyxia 3 · Zul'Gurub 2".
function Locks.Summary(names)
	local count = {}
	for _, name in ipairs(names) do
		for _, l in ipairs(Locks.Of(name)) do count[l.n] = (count[l.n] or 0) + 1 end
	end
	local parts = {}
	for n, c in pairs(count) do parts[#parts + 1] = { n = n, c = c } end
	table.sort(parts, function(a, b) if a.c ~= b.c then return a.c > b.c end return a.n < b.n end)
	for i, p in ipairs(parts) do parts[i] = ("%s %d"):format(p.n, p.c) end
	return table.concat(parts, " · ")
end

-------------------------------------------------------------------------------
-- Personajes de esta cuenta: se anotan solos al entrar; eligiendo cuál es el principal,
-- todos los demás se declaran alters de él (cada uno al conectarse).
-------------------------------------------------------------------------------
local Alts = {}
H.Alts = Alts

local function AccountTable()
	local key = H.GuildKey()
	if not key then return nil end
	H.db.accountChars = H.db.accountChars or {}
	H.db.accountChars[key] = H.db.accountChars[key] or {}
	return H.db.accountChars[key], key
end

-- Personajes de esta cuenta en este gremio: lista de { name, class, level }.
function Alts.Mine()
	local t = AccountTable()
	local out = {}
	for name, c in pairs(t or {}) do
		if H.roster[name] or not H.rosterReady then out[#out + 1] = { name = name, class = c.class, level = c.level } end
	end
	table.sort(out, function(a, b) return (a.level or 0) > (b.level or 0) end)
	return out
end

function Alts.Main()
	local _, key = AccountTable()
	return key and H.db.mainChar and H.db.mainChar[key]
end

local function Apply()
	local main = Alts.Main()
	local me = H.Me()
	if not main or not me then return end
	local want = (main ~= me) and H.Short(main) or ""
	local p = H.MyProfile()
	if p and (p.alt or "") ~= want then H.UpdateMyProfile({ alt = want }) end
end

function Alts.SetMain(name)
	local _, key = AccountTable()
	if not key then return end
	H.db.mainChar = H.db.mainChar or {}
	H.db.mainChar[key] = name
	Apply()
	H.Print(L("Principal de esta cuenta: %s. Tus otros personajes se declaran alters al conectarse."), H.Short(name))
end

H:On("GH_READY", function()
	C_Timer.After(14, function()
		local t = AccountTable()
		local me = H.Me()
		if not t or not me then return end
		t[me] = { class = select(2, UnitClass("player")), level = UnitLevel("player"), seen = H.Now() }
		-- olvidar personajes que ya no están en el gremio
		if H.rosterReady then for name in pairs(t) do if not H.roster[name] then t[name] = nil end end end
		Apply()
	end)
end)
