-- GuildHub :: sincronización de datos compartidos del gremio
--
-- Colecciones:
--   oficiales (sólo editan rangos <= editRank): board, events, rosters, raids, loot, settings
--   del dueño (cada jugador edita lo suyo):      profiles, signups, recipes, away
-- Cada elemento lleva ts (hora del servidor) y by (autor). Gana el más reciente;
-- los borrados son "lápidas" (del = true) para que se propaguen.
--
-- Seguridad: quien recibe valida al remitente contra SU PROPIA lista del gremio.
-- Datos oficiales sólo se aceptan si el remitente tiene rango de editor; perfiles
-- e inscripciones, sólo de su dueño (o reenviados por un editor).
local _, H = ...
local L = H.L
local Sync = {}
H.Sync = Sync
local Comm = H.Comm

local OFFICER = { board = true, events = true, rosters = true, raids = true, loot = true, settings = true, bans = true, sr = true, bank = true, polls = true, ach = true }
local OWNER = {
	profiles = function(key) return key end,
	signups = function(key) return key:match("|(.+)$") end,
	away = function(key) return key:match("|(.+)$") end,
	votes = function(key) return key:match("|(.+)$") end,
	recipes = function(key) return key end,
	bis = function(key) return key end,
}
-- Equipo y talentos leídos al inspeccionar a quien no usa GuildHub: los comparte cualquier
-- miembro del gremio, pero nunca sobre alguien que comparte sus propios datos.
local ANY_MEMBER = { insp = true }
-- Pedidos de fabricación: los crea cualquiera y los toma cualquier artesano del gremio.
local GUILD_ANY = { orders = true }
-- Datos que aporta cualquier miembro: resúmenes del registro de combate, precios de la
-- subasta y materiales de las recetas.
-- El número es cuántos elementos van por mensaje al reenviarlos (los resúmenes son pesados).
local MEMBER_DATA = { logs = 1, ah = 150, mats = 150 }
local DELTA_ONLY = { raids = true, loot = true, recipes = true, bank = true, insp = true, logs = true, ah = true, mats = true }   -- nunca reenviar completas (pesadas)
local COLLECTIONS = { "settings", "board", "events", "rosters", "profiles", "signups", "raids", "loot", "bans", "sr", "recipes", "bank", "insp", "logs", "ah", "mats", "away", "polls", "votes", "orders", "ach", "bis" }
-- Sólo locales: se guardan pero no se comparten (los resúmenes del registro de combate
-- se arman con lo que ve cada uno en el juego; compartirlos llenaba la cola).
local LOCAL_ONLY = { logs = true }
local LOG_DETAIL_DAYS = 60   -- resúmenes de registro más viejos: sólo la ficha
local AH_DAYS = 30           -- precios de subasta más viejos se descartan
local MAX_STR = 4000

-------------------------------------------------------------------------------
-- Resúmenes
-------------------------------------------------------------------------------
-- Resúmenes y huellas guardados: se recalculan sólo si la colección cambió o pasó un minuto
-- (cada saludo de otro miembro los pide; antes se recorría todo cada vez).
local CACHE_SECS = 60
local sumCache, bucketCache = {}, {}
local function Dirty(coll)
	if coll then sumCache[coll], bucketCache[coll] = nil, nil
	else wipe(sumCache); wipe(bucketCache) end
end
H:On("GH_DATA_CHANGED", function(coll) Dirty(coll) end)

local function RawSummary(coll)
	local items = H.G()[coll]
	local n, maxTs, hash = 0, 0, 0
	for key, it in pairs(items) do
		if type(it) == "table" then
			n = n + 1
			local ts = tonumber(it.ts) or 0
			if ts > maxTs then maxTs = ts end
			hash = (hash + (ts % 65521) * 7 + #key) % 2147483647
		end
	end
	return n, maxTs, hash
end

local function Summary(coll)
	local c = sumCache[coll]
	if not c or GetTime() - c[4] > CACHE_SECS then
		local n, m, h = RawSummary(coll)
		c = { n, m, h, GetTime() }
		sumCache[coll] = c
	end
	return c[1], c[2], c[3]
end

local function AllSummaries()
	local s = {}
	for _, c in ipairs(COLLECTIONS) do
		if not LOCAL_ONLY[c] then
			local n, m, h = Summary(c)
			s[c] = { n, m, h }
		end
	end
	return s
end

-------------------------------------------------------------------------------
-- Huellas por grupo (colecciones que sólo se mandan por diferencias)
--
-- Pedir sólo "lo más nuevo que mi último dato" deja huecos: si alguien publicó algo
-- mientras estaba desconectado y después llegó otro dato más nuevo, el del medio no se
-- pediría nunca. Por eso cada colección se reparte en BUCKETS grupos con una huella cada
-- uno; si un grupo no coincide se intercambia la lista de claves de ese grupo y se piden
-- sólo las que faltan (o están viejas).
-------------------------------------------------------------------------------
local BUCKETS = 16

local keyHashes = {}   -- las claves no cambian: calcular cada una una sola vez
local function KeyHash(key)
	local h = keyHashes[key]
	if h then return h end
	h = 5381
	for i = 1, #key do h = (h * 33 + key:byte(i)) % 2147483647 end
	keyHashes[key] = h
	return h
end

-- Versión de un elemento: hora de publicación; en los registros, cantidad de eventos y si
-- trae el detalle (porque gana el más completo, no el más nuevo).
local function Version(coll, it)
	if coll == "logs" and not it.del then return (tonumber(it.ev) or 0) * 2 + (type(it.d) == "table" and 1 or 0) end
	return tonumber(it.ts) or 0
end

local function RawBuckets(coll)
	local out = {}
	for i = 1, BUCKETS do out[i] = { 0, 0 } end
	for key, it in pairs(H.G()[coll]) do
		if type(it) == "table" then
			local kh = KeyHash(key)
			local b = out[kh % BUCKETS + 1]
			b[1] = b[1] + 1
			b[2] = (b[2] + kh % 65521 * 31 + Version(coll, it) % 2147483) % 2147483647
		end
	end
	return out
end

local function Buckets(coll)
	local c = bucketCache[coll]
	if not c or GetTime() - c.at > CACHE_SECS then
		c = { b = RawBuckets(coll), at = GetTime() }
		bucketCache[coll] = c
	end
	return c.b
end

local function AllBuckets()
	local s = {}
	for _, c in ipairs(COLLECTIONS) do
		if DELTA_ONLY[c] and not LOCAL_ONLY[c] then s[c] = Buckets(c) end
	end
	return s
end

-------------------------------------------------------------------------------
-- Validación y fusión
-------------------------------------------------------------------------------
local function Sanitize(v, depth)
	depth = depth or 0
	if depth > 8 then return nil end
	local t = type(v)
	if t == "string" then
		if #v > MAX_STR then return v:sub(1, MAX_STR) end
		return v
	elseif t == "number" or t == "boolean" then
		return v
	elseif t == "table" then
		local out = {}
		for k, val in pairs(v) do
			local kt = type(k)
			if kt == "string" or kt == "number" then
				out[k] = Sanitize(val, depth + 1)
			end
		end
		return out
	end
	return nil
end

local function Allowed(coll, key, item, sender)
	if OFFICER[coll] then
		if not H.CanEdit(sender) then return false end
		if coll == "settings" then
			-- los ajustes del gremio (permisos, Discord) sólo los definen el Maestro y los administradores
			return item.by ~= nil and H.IsGM(item.by)
		end
		return true
	end
	if ANY_MEMBER[coll] then
		local p = H.G().profiles[key]
		if p and not p.del and p.gear and (p.tal or p.tt) and key ~= sender then return false end
		return H.roster[sender] ~= nil
	end
	if MEMBER_DATA[coll] then return H.roster[sender] ~= nil end
	if GUILD_ANY[coll] then return H.roster[sender] ~= nil end
	local owner = OWNER[coll]
	if owner then
		local who = owner(key)
		return who == sender or H.CanEdit(sender)
	end
	return false
end

local pending = {}      -- mensajes que llegaron antes de conocer la lista del gremio

local function Merge(coll, items, sender)
	local store = H.G()[coll]
	if not store then return end
	local changed = false   -- claves que cambiaron (para que nadie tenga que repasar todo)
	for key, item in pairs(items) do
		if type(key) == "string" and type(item) == "table" and type(item.ts) == "number" then
			item = Sanitize(item)
			if item and Allowed(coll, key, item, sender) then
				local cur = store[key]
				local better
				if coll == "logs" and cur and not cur.del then
					-- el mismo intento subido por dos personas: queda el más completo
					local ce, ie = tonumber(cur.ev) or 0, tonumber(item.ev) or 0
					better = ie > ce or (ie == ce and type(item.d) == "table" and type(cur.d) ~= "table")
				else
					better = not cur or (tonumber(cur.ts) or 0) < item.ts
				end
				if better then
					store[key] = item
					changed = changed or {}
					changed[key] = true
				end
			end
		end
	end
	if changed then H:Fire("GH_DATA_CHANGED", coll, nil, changed) end
end

-------------------------------------------------------------------------------
-- Publicación
-------------------------------------------------------------------------------
-- Guarda localmente y difunde un elemento.
-- priority: "HIGH" por defecto; "LOW" para datos pesados que pueden esperar.
function Sync:Publish(coll, key, item, priority)
	item.ts = item.ts and item.ts >= H.Now() - 2 and item.ts or H.Now()
	item.by = item.by or H.Me()
	H.G()[coll][key] = item
	H:Fire("GH_DATA_CHANGED", coll, key)
	if IsInGuild() and not LOCAL_ONLY[coll] then
		Comm:Send("DATA", { c = coll, i = { [key] = item } }, "GUILD", nil, priority == "LOW" and "LOW" or "HIGH")
	end
end

-- Publica varios elementos de una colección en un solo mensaje.
function Sync:PublishMany(coll, items, priority)
	local now, me = H.Now(), H.Me()
	local store = H.G()[coll]
	local n = 0
	for key, item in pairs(items) do
		item.ts = item.ts and item.ts >= now - 2 and item.ts or now
		item.by = item.by or me
		store[key] = item
		n = n + 1
	end
	if n == 0 then return end
	local keys = {}
	for key in pairs(items) do keys[key] = true end
	H:Fire("GH_DATA_CHANGED", coll, nil, keys)
	if IsInGuild() and not LOCAL_ONLY[coll] then Comm:Send("DATA", { c = coll, i = items }, "GUILD", nil, priority == "LOW" and "LOW" or nil) end
end

-- Borra (lápida) un elemento.
function Sync:Delete(coll, key)
	local cur = H.G()[coll][key]
	if not cur then return end
	Sync:Publish(coll, key, { del = true, ts = H.Now(), by = H.Me() })
end

function Sync:CanPublish(coll, key)
	if OFFICER[coll] then
		if coll == "settings" then return H.IsGM() end
		return H.CanEdit()
	end
	if ANY_MEMBER[coll] or MEMBER_DATA[coll] then return IsInGuild() end
	local owner = OWNER[coll]
	return owner and (owner(key) == H.Me() or H.CanEdit()) or false
end

-------------------------------------------------------------------------------
-- Protocolo: HELLO (resúmenes) -> DATA (diferencias)
-------------------------------------------------------------------------------
local scheduled = {}     -- [coll] = token de respuesta programada
local lastWhisperHello = {}

local function ItemsNewerThan(coll, since)
	local out, count = {}, 0
	for key, it in pairs(H.G()[coll]) do
		if type(it) == "table" and (tonumber(it.ts) or 0) > since then
			out[key] = it
			count = count + 1
		end
	end
	return out, count
end

local function CanRespond(coll)
	if OFFICER[coll] then
		if coll == "settings" then return H.CanEdit() end
		return H.CanEdit()
	end
	if MEMBER_DATA[coll] then return true end   -- cualquiera que los tenga ayuda a repartirlos
	return H.CanEdit()   -- reenvío completo de perfiles/inscripciones: sólo editores
end

function Sync:Hello(channel, target)
	if not IsInGuild() then return end
	Comm:Send("HELLO", { s = AllSummaries(), b = AllBuckets(), ver = H.version }, channel or "GUILD", target)
end

-- Envíos grandes: se arman de a una tanda por vez y sólo con la cola casi vacía. Antes se
-- preparaban todas juntas (cientos de resúmenes de registro de una vez): eso trababa el
-- juego un instante y llenaba la cola por minutos, aunque otro ya hubiera respondido.
local jobs = {}            -- { {coll, keys = {...}, pos, full} }
local recentSent = {}      -- [coll .. "\1" .. key] = GetTime() (no repetir lo recién mandado)
local RESEND_AFTER = 900
local BUSY = 40            -- con más trozos en cola, no se arma la tanda siguiente

local jobTicker
local function RunJobs()
	local job = jobs[1]
	if not job then
		if jobTicker then jobTicker:Cancel(); jobTicker = nil end
		return
	end
	if Comm:Pending() > BUSY or H.MessagingLocked() then return end
	local coll = job.coll
	local per = MEMBER_DATA[coll] or 40
	local prio = MEMBER_DATA[coll] and "LOW" or nil
	local store = H.G()[coll]
	local batch, n = {}, 0
	local now = GetTime()
	while job.pos <= #job.keys and n < per do
		local key = job.keys[job.pos]
		job.pos = job.pos + 1
		local it = store[key]
		if type(it) == "table" then
			batch[key] = it; n = n + 1
			recentSent[coll .. "\1" .. key] = now
		end
	end
	if n > 0 then Comm:Send("DATA", { c = coll, i = batch, full = job.full }, "GUILD", nil, prio) end
	if job.pos > #job.keys then table.remove(jobs, 1) end
end

local function SendItems(coll, items, full)
	local keys = {}
	local now = GetTime()
	for key in pairs(items) do
		local t = recentSent[coll .. "\1" .. key]
		if not t or now - t > RESEND_AFTER then keys[#keys + 1] = key end
	end
	if #keys == 0 then return end
	-- lo más nuevo primero (si se corta, al menos llegó lo reciente)
	local store = H.G()[coll]
	table.sort(keys, function(a, b)
		local x, y = store[a], store[b]
		return (type(x) == "table" and tonumber(x.ts) or 0) > (type(y) == "table" and tonumber(y.ts) or 0)
	end)
	jobs[#jobs + 1] = { coll = coll, keys = keys, pos = 1, full = full }
	if not jobTicker then jobTicker = H.Ticker(0.5, RunJobs) end
end

-- Otro ya respondió con la colección completa: descartar lo nuestro que faltaba mandar.
local function DropFullJobs(coll)
	for i = #jobs, 1, -1 do
		if jobs[i].coll == coll and jobs[i].full then table.remove(jobs, i) end
	end
end

-- Para la interfaz: trozos en cola + tandas por armar.
function Sync.Backlog()
	local left = 0
	for _, j in ipairs(jobs) do left = left + (#j.keys - j.pos + 1) end
	return left, #jobs
end

-- INV: lista de claves (y su versión) de los grupos que no coinciden, para quien saludó.
-- Se manda por el canal del gremio: los demás ven que alguien ya respondió y no repiten.
local invScheduled = {}   -- [quien .. coll] = token
local invSent = {}        -- [quien .. coll] = hora (no repetir seguido con la misma persona)
local INV_COOLDOWN = 1800

local function ScheduleInv(sender, coll, theirBuckets)
	if type(theirBuckets) ~= "table" then return end
	local tag = sender .. "\1" .. coll
	if invSent[tag] and GetTime() - invSent[tag] < INV_COOLDOWN then return end
	local mine = Buckets(coll)
	local diff = {}
	for i = 1, BUCKETS do
		local t = type(theirBuckets[i]) == "table" and theirBuckets[i] or { 0, 0 }
		if mine[i][1] > 0 and (mine[i][1] ~= tonumber(t[1]) or mine[i][2] ~= tonumber(t[2])) then diff[i] = true end
	end
	if not next(diff) then return end
	local token = {}
	invScheduled[tag] = token
	C_Timer.After(3 + math.random() * 7, function()
		if invScheduled[tag] ~= token then return end   -- otro ya le mandó la lista
		invScheduled[tag] = nil
		invSent[tag] = GetTime()
		local keys, n = {}, 0
		for key, it in pairs(H.G()[coll]) do
			if type(it) == "table" and diff[KeyHash(key) % BUCKETS + 1] then
				keys[key] = Version(coll, it); n = n + 1
				if n >= 600 then break end
			end
		end
		if n > 0 then Comm:Send("INV", { c = coll, to = sender, k = keys, g = diff }, "GUILD", nil, "LOW") end
	end)
end

Comm:Register("INV", function(sender, data)
	if type(data) ~= "table" or type(data.c) ~= "string" or type(data.k) ~= "table" or not DELTA_ONLY[data.c] or LOCAL_ONLY[data.c] then return end
	if not H.rosterReady or not H.InMyGuild(sender) then return end
	local coll = data.c
	-- otro ya respondió a esa persona: no repetir
	if data.to ~= H.Me() then
		if type(data.to) == "string" then invScheduled[data.to .. "\1" .. coll] = nil end
		return
	end
	local store = H.G()[coll]
	local want, nw = {}, 0
	for key, ver in pairs(data.k) do
		local cur = type(key) == "string" and store[key]
		if type(key) == "string" and (not cur or Version(coll, cur) < (tonumber(ver) or 0)) then
			want[#want + 1] = key; nw = nw + 1
			if nw >= 300 then break end
		end
	end
	if nw > 0 then Comm:Send("REQ", { c = coll, k = want }, "WHISPER", sender) end
	-- y lo que tengo yo y al otro le falta (o tiene viejo), si puedo reenviarlo
	if CanRespond(coll) and type(data.g) == "table" then
		local give, ng = {}, 0
		for key, it in pairs(store) do
			if type(it) == "table" and data.g[KeyHash(key) % BUCKETS + 1] then
				local theirs = tonumber(data.k[key])
				if not theirs or theirs < Version(coll, it) then give[key] = it; ng = ng + 1 end
				if ng >= 300 then break end
			end
		end
		if ng > 0 then SendItems(coll, give) end
	end
end)

-- REQ: alguien pide claves puntuales que le faltan.
Comm:Register("REQ", function(sender, data)
	if type(data) ~= "table" or type(data.c) ~= "string" or type(data.k) ~= "table" or not DELTA_ONLY[data.c] or LOCAL_ONLY[data.c] then return end
	if not H.rosterReady or not H.InMyGuild(sender) or not CanRespond(data.c) then return end
	local store = H.G()[data.c]
	local items, n = {}, 0
	for _, key in ipairs(data.k) do
		local it = type(key) == "string" and store[key]
		if type(it) == "table" then items[key] = it; n = n + 1 end
		if n >= 300 then break end
	end
	if n > 0 then SendItems(data.c, items) end
end)

Comm:Register("HELLO", function(sender, data, channel)
	if not H.rosterReady then pending[#pending + 1] = { "HELLO", sender, data, channel } return end
	if not H.InMyGuild(sender) or type(data) ~= "table" or type(data.s) ~= "table" then return end
	if data.ver and H.NoteVersion then H.NoteVersion(data.ver) end
	local theirNewer = false
	for _, coll in ipairs(COLLECTIONS) do
		local theirs = not LOCAL_ONLY[coll] and data.s[coll]
		if type(theirs) == "table" then
			local tn, tm, th = tonumber(theirs[1]) or 0, tonumber(theirs[2]) or 0, tonumber(theirs[3]) or 0
			local n, m, h = Summary(coll)
			if tm > m then theirNewer = true end
			if CanRespond(coll) and (m > tm or (h ~= th and n > 0 and not DELTA_ONLY[coll])) then
				local token = {}
				scheduled[coll] = token
				local since = (m > tm) and tm or 0
				if DELTA_ONLY[coll] then since = tm end
				C_Timer.After(1.5 + math.random() * 5, function()
					if scheduled[coll] ~= token then return end  -- otro respondió antes
					scheduled[coll] = nil
					-- con la cola cargada mejor que responda otro (si no, todos mandan lo mismo)
					if MEMBER_DATA[coll] and (Comm:Pending() > BUSY or #jobs > 0) then return end
					local items, count = ItemsNewerThan(coll, since)
					if count > 0 and MEMBER_DATA[coll] then
						SendItems(coll, items, true)   -- de a tandas chicas y con baja prioridad
					elseif count > 0 then Comm:Send("DATA", { c = coll, i = items, full = true }, "GUILD") end
				end)
			end
			-- huecos que la fecha no detecta: comparar por grupos
			if DELTA_ONLY[coll] and CanRespond(coll) and type(data.b) == "table" and sender ~= H.Me() then
				ScheduleInv(sender, coll, data.b[coll])
			end
		end
	end
	-- Si el otro tiene datos más nuevos, le mandamos nuestro resumen para que responda.
	if theirNewer and channel == "GUILD" then
		local last = lastWhisperHello[sender] or 0
		if GetTime() - last > 300 then
			lastWhisperHello[sender] = GetTime()
			Sync:Hello("WHISPER", sender)
		end
	end
end)

Comm:Register("DATA", function(sender, data)
	if type(data) ~= "table" or type(data.c) ~= "string" or type(data.i) ~= "table" then return end
	if LOCAL_ONLY[data.c] then return end   -- versiones viejas todavía los mandan: se ignoran
	if not H.rosterReady then pending[#pending + 1] = { "DATA", sender, data } return end
	if not H.InMyGuild(sender) then return end
	if data.full then
		if scheduled[data.c] then scheduled[data.c] = nil end  -- ya respondió otro
		DropFullJobs(data.c)
	end
	Merge(data.c, data.i, sender)
end)

H:On("GH_ROSTER_UPDATED", function()
	if #pending == 0 then return end
	local list = pending
	pending = {}
	for _, p in ipairs(list) do
		if p[1] == "DATA" then
			if H.InMyGuild(p[2]) then Merge(p[3].c, p[3].i, p[2]) end
		end
		-- los HELLO pendientes se responden en el próximo ciclo
	end
end)

-------------------------------------------------------------------------------
-- Mantenimiento y ciclo
-------------------------------------------------------------------------------
local function Purge()
	local g = H.G()
	local now = H.Now()
	local tombstoneAge = 60 * 86400
	local keep = (H.db.keepDays or 180) * 86400
	for _, coll in ipairs(COLLECTIONS) do
		for key, it in pairs(g[coll]) do
			if type(it) ~= "table" then
				g[coll][key] = nil
			elseif it.del and now - (it.ts or 0) > tombstoneAge then
				g[coll][key] = nil
			elseif (coll == "raids" or coll == "loot" or coll == "bank" or coll == "logs") and now - (it.at or (it.h and it.h.at) or it.ts or 0) > keep then
				g[coll][key] = nil
			elseif coll == "logs" and it.d and now - ((it.h and it.h.at) or it.ts or 0) > LOG_DETAIL_DAYS * 86400 then
				it.d = nil   -- viejo: queda sólo la ficha
			elseif coll == "ah" and now - (it.at or it.ts or 0) > AH_DAYS * 86400 then
				g[coll][key] = nil
			elseif coll == "away" and not it.del and (it.to or 0) < now - 7 * 86400 then
				g[coll][key] = nil
			elseif (coll == "polls" or coll == "votes" or coll == "orders") and not it.del and now - (it.ts or 0) > 45 * 86400 then
				g[coll][key] = nil
			end
		end
	end
	-- eventos pasados hace más de 30 días
	for key, ev in pairs(g.events) do
		if ev.when and now - ev.when > 30 * 86400 then g.events[key] = nil end
	end
end
Sync.Purge = Purge

H:On("GH_READY", function()
	if not IsInGuild() then return end
	Purge(); Dirty()
	C_Timer.After(8 + math.random() * 6, function()
		-- difundir el perfil propio y saludar con resúmenes
		local p = H.MyProfile()
		if p and p.ts and p.ts > 0 then Comm:Send("DATA", { c = "profiles", i = { [H.Me()] = p } }, "GUILD") end
		Sync:Hello()
	end)
end)

H.Ticker(900, function()
	if IsInGuild() and not H.MessagingLocked() then Sync:Hello() end
end)

H:On("GH_FORCE_SYNC", function()
	Sync:Hello()
	H.Print(L("Sincronización solicitada al gremio."))
end)

-- Ayudantes para la interfaz: elementos vivos (sin lápidas)
function H.Live(coll)
	local out = {}
	for key, it in pairs(H.G()[coll]) do
		if type(it) == "table" and not it.del then out[#out + 1] = it; it._key = key end
	end
	return out
end
