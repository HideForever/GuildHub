-- GuildHub :: sincronización de datos compartidos del gremio
--
-- Colecciones:
--   oficiales (sólo editan rangos <= editRank): board, events, rosters, raids, loot, settings
--   del dueño (cada jugador edita lo suyo):      profiles, signups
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

local OFFICER = { board = true, events = true, rosters = true, raids = true, loot = true, settings = true, bans = true, sr = true, bank = true }
local OWNER = {
	profiles = function(key) return key end,
	signups = function(key) return key:match("|(.+)$") end,
	recipes = function(key) return key end,
}
-- Equipo y talentos leídos al inspeccionar a quien no usa GuildHub: los comparte cualquier
-- miembro del gremio, pero nunca sobre alguien que comparte sus propios datos.
local ANY_MEMBER = { insp = true }
local DELTA_ONLY = { raids = true, loot = true, recipes = true, bank = true, insp = true }   -- nunca reenviar completas (pesadas)
local COLLECTIONS = { "settings", "board", "events", "rosters", "profiles", "signups", "raids", "loot", "bans", "sr", "recipes", "bank", "insp" }
local MAX_STR = 4000

-------------------------------------------------------------------------------
-- Resúmenes
-------------------------------------------------------------------------------
local function Summary(coll)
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

local function AllSummaries()
	local s = {}
	for _, c in ipairs(COLLECTIONS) do
		local n, m, h = Summary(c)
		s[c] = { n, m, h }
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
	local changed = false
	for key, item in pairs(items) do
		if type(key) == "string" and type(item) == "table" and type(item.ts) == "number" then
			item = Sanitize(item)
			if item and Allowed(coll, key, item, sender) then
				local cur = store[key]
				if not cur or (tonumber(cur.ts) or 0) < item.ts then
					store[key] = item
					changed = true
				end
			end
		end
	end
	if changed then H:Fire("GH_DATA_CHANGED", coll) end
end

-------------------------------------------------------------------------------
-- Publicación
-------------------------------------------------------------------------------
-- Guarda localmente y difunde un elemento.
function Sync:Publish(coll, key, item)
	item.ts = item.ts and item.ts >= H.Now() - 2 and item.ts or H.Now()
	item.by = item.by or H.Me()
	H.G()[coll][key] = item
	H:Fire("GH_DATA_CHANGED", coll, key)
	if IsInGuild() then
		Comm:Send("DATA", { c = coll, i = { [key] = item } }, "GUILD", nil, "HIGH")
	end
end

-- Publica varios elementos de una colección en un solo mensaje.
function Sync:PublishMany(coll, items)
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
	H:Fire("GH_DATA_CHANGED", coll)
	if IsInGuild() then Comm:Send("DATA", { c = coll, i = items }, "GUILD") end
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
	if ANY_MEMBER[coll] then return IsInGuild() end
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
	return H.CanEdit()   -- reenvío completo de perfiles/inscripciones: sólo editores
end

function Sync:Hello(channel, target)
	if not IsInGuild() then return end
	Comm:Send("HELLO", { s = AllSummaries(), ver = H.version }, channel or "GUILD", target)
end

Comm:Register("HELLO", function(sender, data, channel)
	if not H.rosterReady then pending[#pending + 1] = { "HELLO", sender, data, channel } return end
	if not H.InMyGuild(sender) or type(data) ~= "table" or type(data.s) ~= "table" then return end
	local theirNewer = false
	for _, coll in ipairs(COLLECTIONS) do
		local theirs = data.s[coll]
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
					local items, count = ItemsNewerThan(coll, since)
					if count > 0 then Comm:Send("DATA", { c = coll, i = items, full = true }, "GUILD") end
				end)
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
	if not H.rosterReady then pending[#pending + 1] = { "DATA", sender, data } return end
	if not H.InMyGuild(sender) then return end
	if data.full and scheduled[data.c] then scheduled[data.c] = nil end  -- ya respondió otro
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
			elseif (coll == "raids" or coll == "loot" or coll == "bank") and now - (it.at or it.ts or 0) > keep then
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
	Purge()
	C_Timer.After(8 + math.random() * 6, function()
		-- difundir el perfil propio y saludar con resúmenes
		local p = H.MyProfile()
		if p and p.ts and p.ts > 0 then Comm:Send("DATA", { c = "profiles", i = { [H.Me()] = p } }, "GUILD") end
		Sync:Hello()
	end)
end)

C_Timer.NewTicker(900, function()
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
