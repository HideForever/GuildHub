-- GuildHub :: comunicación entre addons
--  * Serialización: CBOR + Deflate + Base64 del cliente (C_EncodingUtil) si está;
--    si no, un serializador propio (sin loadstring: nunca se ejecuta código ajeno).
--  * Fragmentación en trozos de 240 bytes y reensamblado con caducidad.
--  * Cola con prioridad y control de ritmo propio; respeta el "throttle" del
--    servidor y la restricción de mensajería (encuentros/instancias).
local _, H = ...
local L = H.L
local Comm = {}
H.Comm = Comm

local PREFIX = "GuildHub1"
local CHUNK = 240
local Plain = H.Plain
local format, sub, byte, char, concat, floor = string.format, string.sub, string.byte, string.char, table.concat, math.floor
local EU = C_EncodingUtil

-------------------------------------------------------------------------------
-- Serializador propio (respaldo)
-------------------------------------------------------------------------------
local function ser(v, out)
	local t = type(v)
	if t == "string" then
		out[#out + 1] = "s" .. #v .. ":" .. v
	elseif t == "number" then
		out[#out + 1] = "n" .. format("%.17g", v) .. ";"
	elseif t == "boolean" then
		out[#out + 1] = v and "T" or "F"
	elseif t == "table" then
		out[#out + 1] = "t"
		for k, val in pairs(v) do
			local kt, vt = type(k), type(val)
			if (kt == "string" or kt == "number") and vt ~= "function" and vt ~= "userdata" then
				ser(k, out); ser(val, out)
			end
		end
		out[#out + 1] = "e"
	else
		out[#out + 1] = "z"
	end
end

local function deser(s, pos, depth)
	if depth > 30 then error(L("demasiado anidado")) end
	local tag = sub(s, pos, pos)
	if tag == "s" then
		local colon = s:find(":", pos + 1, true)
		local len = tonumber(sub(s, pos + 1, colon - 1))
		return sub(s, colon + 1, colon + len), colon + len + 1
	elseif tag == "n" then
		local semi = s:find(";", pos + 1, true)
		return tonumber(sub(s, pos + 1, semi - 1)), semi + 1
	elseif tag == "T" then return true, pos + 1
	elseif tag == "F" then return false, pos + 1
	elseif tag == "z" then return nil, pos + 1
	elseif tag == "t" then
		local tbl = {}
		pos = pos + 1
		while sub(s, pos, pos) ~= "e" do
			if pos > #s then error(L("tabla sin cerrar")) end
			local k, v
			k, pos = deser(s, pos, depth + 1)
			v, pos = deser(s, pos, depth + 1)
			if k ~= nil then tbl[k] = v end
		end
		return tbl, pos + 1
	end
	error(L("dato inválido"))
end

local function Encode(value)
	if EU and EU.SerializeCBOR and EU.CompressString and EU.EncodeBase64 then
		local ok, out = pcall(function()
			return "C" .. EU.EncodeBase64(EU.CompressString(EU.SerializeCBOR(value, { ignoreSerializationErrors = true })))
		end)
		if ok and out then return out end
	end
	local buf = {}
	ser(value, buf)
	return "L" .. concat(buf)
end

local function Decode(text)
	local mode, body = sub(text, 1, 1), sub(text, 2)
	if mode == "C" then
		if not (EU and EU.DecodeBase64) then return nil end
		local ok, v = pcall(function()
			return EU.DeserializeCBOR(EU.DecompressString(EU.DecodeBase64(body)))
		end)
		if ok then return v end
	elseif mode == "L" then
		local ok, v = pcall(deser, body, 1, 0)
		if ok then return v end
	end
	return nil
end
Comm.Encode, Comm.Decode = Encode, Decode

-------------------------------------------------------------------------------
-- Cola de envío
-------------------------------------------------------------------------------
local queueHigh, queueLow = {}, {}
local ticker
local nextAllowed = 0
local INTERVAL = 0.25          -- ritmo sostenido (mensajes/segundo = 4)
local BACKOFF = 1.5            -- espera tras un "throttle" del servidor
local msgCounter = 0

local SUCCESS = Enum and Enum.SendAddonMessageResult and Enum.SendAddonMessageResult.Success or 0
local THROTTLED = Enum and Enum.SendAddonMessageResult and Enum.SendAddonMessageResult.AddonMessageThrottle

-- Susurros entre addons: si el destinatario se desconectó, el juego avisa en el chat
-- "No hay ningún jugador llamado..." una vez por cada trozo. Por eso no se le susurra a
-- quien la lista del gremio da como desconectado, y si igual llega ese aviso, se oculta
-- y se descarta lo que quedaba en la cola para esa persona.
local gone = {}         -- [nombre en minúsculas] = GetTime() en que el juego dijo que no está
local whispered = {}    -- [nombre en minúsculas] = GetTime() del último susurro de GuildHub
local function Key(name) return name and H.Short(name):lower() or "" end

local function Offline(target)
	if not target then return true end
	local t = gone[Key(target)]
	if t and GetTime() - t < 300 then return true end
	local r = H.roster and H.roster[H.FullName(target) or target]
	return r ~= nil and not r.online
end

local function ChannelOK(channel, target)
	if channel == "GUILD" then return IsInGuild() end
	if channel == "RAID" then return IsInRaid() end
	if channel == "PARTY" then return IsInGroup() end
	if channel == "WHISPER" then return not Offline(target) end
	return true
end

local function DropTarget(target)
	local k = Key(target)
	for _, q in ipairs({ queueHigh, queueLow }) do
		for i = #q, 1, -1 do
			if q[i].channel == "WHISPER" and Key(q[i].target) == k then table.remove(q, i) end
		end
	end
end

local function Pump()
	local now = GetTime()
	if now < nextAllowed then return end
	if H.MessagingLocked() then return end
	local q = (#queueHigh > 0) and queueHigh or queueLow
	local item = q[1]
	if not item then
		if ticker then ticker:Cancel(); ticker = nil end
		return
	end
	if not ChannelOK(item.channel, item.target) then
		if item.channel == "WHISPER" then DropTarget(item.target) else table.remove(q, 1) end
		return
	end
	if item.channel == "WHISPER" then whispered[Key(item.target)] = now end
	local ok, result = pcall(C_ChatInfo.SendAddonMessage, PREFIX, item.text, item.channel, item.target)
	if ok and (result == nil or result == SUCCESS or result == true) then
		table.remove(q, 1)
		nextAllowed = now + INTERVAL
	elseif ok and THROTTLED and result == THROTTLED then
		nextAllowed = now + BACKOFF
	else
		-- error permanente (canal inválido, etc.): descartar
		table.remove(q, 1)
	end
end

local function EnsureTicker()
	if not ticker then ticker = H.Ticker(0.1, Pump) end
end

-- Envía un mensaje lógico (tabla) por un canal: "GUILD", "RAID", "PARTY" o "WHISPER".
function Comm:Send(msgType, data, channel, target, priority)
	if not channel or not ChannelOK(channel, target) then return false end
	local text = Encode({ t = msgType, d = data, v = 1 })
	msgCounter = (msgCounter + 1) % 46656
	local id = format("%03x%02x", msgCounter, math.random(0, 255))
	local total = math.ceil(#text / CHUNK)
	local q = priority == "HIGH" and queueHigh or queueLow
	for i = 1, total do
		q[#q + 1] = {
			channel = channel, target = target,
			text = id .. "\t" .. i .. "\t" .. total .. "\t" .. sub(text, (i - 1) * CHUNK + 1, i * CHUNK),
		}
	end
	EnsureTicker()
	return true
end

function Comm:Pending() return #queueHigh + #queueLow end

-- Ocultar el aviso de "jugador no conectado" que provocan los susurros de GuildHub.
local notFound
if ERR_CHAT_PLAYER_NOT_FOUND_S then
	notFound = "^" .. ERR_CHAT_PLAYER_NOT_FOUND_S:gsub("([%(%)%.%+%-%*%?%[%]%^%$])", "%%%1"):gsub("%%s", "(.+)") .. "$"
end
local function SystemFilter(_, _, msg, ...)
	if not notFound or type(msg) ~= "string" or H.issecret(msg) then return false end
	local who = msg:match(notFound)
	if not who then return false end
	local k = Key(who)
	local t = whispered[k]
	if not t or GetTime() - t > 20 then return false end   -- no fue GuildHub: mostrarlo
	gone[k] = GetTime()
	DropTarget(who)
	return true
end
if ChatFrame_AddMessageEventFilter then ChatFrame_AddMessageEventFilter("CHAT_MSG_SYSTEM", SystemFilter) end

-------------------------------------------------------------------------------
-- Recepción
-------------------------------------------------------------------------------
local receivers = {}
function Comm:Register(msgType, fn) receivers[msgType] = fn end

local partial = {}   -- [sender..id] = { parts = {}, got = n, total = n, time = t }

local function Deliver(sender, channel, text)
	local msg = H.ProfCall("desempaquetar mensajes", Decode, text)
	if type(msg) ~= "table" or type(msg.t) ~= "string" then return end
	local fn = receivers[msg.t]
	if fn then
		local ok, err = pcall(H.ProfCall, "mensaje " .. msg.t, fn, sender, msg.d, channel)
		if not ok then geterrorhandler()(err) end
	end
end

local function Cleanup(now)
	for k, p in pairs(partial) do
		if now - p.time > 90 then partial[k] = nil end
	end
end

H:On("CHAT_MSG_ADDON", function(prefix, text, channel, sender)
	if Plain(prefix) ~= PREFIX then return end
	text, channel, sender = Plain(text), Plain(channel), Plain(sender)
	if not text or not sender then return end
	sender = H.FullName(sender)
	if sender == H.Me() then return end
	local id, seq, total, body = text:match("^(%w+)\t(%d+)\t(%d+)\t(.*)$")
	if not id then return end
	seq, total = tonumber(seq), tonumber(total)
	if total < 1 or total > 400 or seq < 1 or seq > total then return end
	if total == 1 then return Deliver(sender, channel, body) end
	local now = GetTime()
	local key = sender .. id
	local p = partial[key]
	if not p then
		Cleanup(now)
		p = { parts = {}, got = 0, total = total, time = now }
		partial[key] = p
	end
	if not p.parts[seq] then
		p.parts[seq] = body
		p.got = p.got + 1
		p.time = now
	end
	if p.got >= p.total then
		partial[key] = nil
		Deliver(sender, channel, concat(p.parts, "", 1, p.total))
	end
end)

H:On("ADDON_RESTRICTION_STATE_CHANGED", function()
	if #queueHigh + #queueLow > 0 then EnsureTicker() end
end)

H:On("GH_DB_READY", function()
	if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
		C_ChatInfo.RegisterAddonMessagePrefix(PREFIX)
	end
end)
