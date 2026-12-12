-- GuildHub :: datos del registro de combate procesados en la PC (herramienta GuildHub Logs)
--
-- La página local tools\GuildHub-Logs.html lee WoWCombatLog*.txt y escribe
-- GuildHub\Datos\Registro.lua (listado en el TOC; si no existe, el juego lo saltea).
-- Cada intento trae dos partes:
--   * una ficha liviana (jefe, hora, resultado, totales por jugador, muertes, lo que más dañó):
--     alcanza para Análisis, Progreso y las comparaciones, y se lee al abrir esas ventanas;
--   * el detalle completo, comprimido: desgloses, muertes paso a paso, objetivos y todos los
--     eventos por jugador (en columnas). Se descomprime sólo al abrir ese intento y se libera
--     solo cuando se abren otros (quedan como mucho KEEP_OPEN abiertos).
-- Los intentos se emparejan con los encuentros que GuildHub ya guardó (mismo jefe y hora, con
-- margen). Los que no tienen pareja se muestran igual, como "del registro".
-- Compartir: de cada victoria se arma un resumen (ficha + desgloses, muertes, objetivos,
-- consumibles; SIN los eventos de la línea de tiempo); de las derrotas,
-- sólo la ficha. Todo se guarda en la colección sincronizada "logs". Así lo ven todos los del gremio y no se pierde al actualizar el
-- addon (vive en las variables guardadas, no en la carpeta). La línea de tiempo y la
-- rotación quedan sólo en la PC de quien procesó el registro.
local _, H = ...
local L = H.L
local Plain = H.Plain
local Logs = {}
H.Logs = Logs

local MATCH_SECONDS = 150
local KEEP_OPEN = 3
local KC = "CSFDMHABbGgTIXEK"
local byte, sub = string.byte, string.sub
local band = bit.band
local loaded, status = false, nil
local pulls, byEnc, byKey = {}, {}, {}
local SHARE_DETAIL_DAYS = 60   -- más viejos: sólo la ficha (para no inflar los datos guardados)
local MAX_SHARE = 90000        -- tope del mensaje (el canal acepta ~96 KB por mensaje)
local open = {} -- intentos con el detalle descomprimido (el último usado al final)

local function ClassOf(name, guid)
	local ro = H.roster and H.roster[name]
	if ro and ro.class then return ro.class end
	local prof = H.G().profiles[name]
	if prof and prof.class then return prof.class end
	if guid and GetPlayerInfoByGUID then
		local ok, _, cls = pcall(GetPlayerInfoByGUID, guid)
		cls = ok and Plain(cls)
		if type(cls) == "string" and cls ~= "" then return cls end
	end
end

-- Nombres del registro ("Beer-Wizard") » como los conoce el gremio ("Beer Wizard").
-- El registro además agrega la región al final ("Indra-Thunderhoof-PvP-US"):
-- se prueba con y sin ese agregado y se usa el nombre que el gremio conoce.
local fixCache = {}
local function Known(n)
	return n and ((H.roster and H.roster[n]) or (H.G().profiles[n] ~= nil)) and true or false
end
local function Fix(n)
	if not n then return n end
	local c = fixCache[n]
	if c then return c end
	local cands = { n }
	local noRegion = n:match("^(.-)%-[%w]+%-%u%u$")
	if noRegion then cands[#cands + 1] = noRegion end
	local noLast = n:match("^(.+)%-[^%-]+$")
	if noLast then cands[#cands + 1] = noLast end
	local out
	for _, x in ipairs(cands) do
		local full = H.FullName(x) or x
		if Known(full) then out = full break end
	end
	out = out or H.FullName(noRegion or n) or n
	fixCache[n] = out
	return out
end
Logs.FixName = Fix

local function Normalize(pull)
	local p = {}
	for name, row in pairs(pull.p or {}) do
		local n = Fix(name)
		row.c = ClassOf(n, row.g)
		row._src = name -- nombre en el detalle comprimido
		p[n] = row
	end
	pull.p = p
	for _, d in ipairs(pull.ds or {}) do d.n = Fix(d.n) end
	pull.kind = (pull.size and pull.size > 0 and pull.size <= 5) and "party" or "raid"
	pull.ks = pull.ks or {}
end

local function AddPull(pull)
	if pull.kind == "party" then return end   -- el análisis es sólo de bandas
	pulls[#pulls + 1] = pull
	byEnc[pull.enc] = byEnc[pull.enc] or {}
	table.insert(byEnc[pull.enc], pull)
	if pull.key then byKey[pull.key] = pull end
end

-- Intento a partir de un resumen compartido (colección "logs"). Se copia: Normalize
-- cambia las claves y las filas, y lo guardado tiene que quedar como llegó.
local function SharedPull(key, it)
	if type(it) ~= "table" or it.del or type(it.h) ~= "table" or type(it.h.p) ~= "table" then return nil end
	local h = it.h
	if not (h.enc and h.at) then return nil end
	local pull = {}
	for k, v in pairs(h) do pull[k] = v end
	pull.key = pull.key or key
	pull.p = {}
	for name, row in pairs(h.p) do
		if type(row) == "table" then
			local r = {}
			for k, v in pairs(row) do r[k] = v end
			pull.p[name] = r
		end
	end
	pull.shared, pull.by, pull.sd = true, it.by, type(it.d) == "table" and it.d or nil
	Normalize(pull)
	return pull
end

-- Suma los resúmenes compartidos que no están en el registro propio.
local function AddShared()
	local n = 0
	for key, it in pairs(H.G().logs or {}) do
		if not byKey[key] then
			local pull = SharedPull(key, it)
			if pull then AddPull(pull); n = n + 1 end
		end
	end
	return n
end

-- Lee las fichas de Datos\Registro.lua. Devuelve "ok", "empty", "missing", "old" o "error".
local function LoadLocal()
	local file = H.LogFile
	if type(file) ~= "table" or type(file.chunks) ~= "table" then
		-- si antes había datos y ahora no, casi seguro se reemplazó la carpeta GuildHub
		-- y se perdió el acceso directo «Datos»
		if H.db and H.db.logsSeen then
			H.Print(L("No se encontró el registro de combate guardado (GuildHub\\Datos). Si reemplazaste la carpeta GuildHub, volvé a correr el comando de configuración de la página de logs. Los resúmenes ya compartidos no se perdieron."))
		end
		return "missing"
	end
	if H.db then H.db.logsSeen = true end
	if (file.v or 0) < 3 then
		file.chunks = nil
		H.Print(L("Los datos del registro tienen el formato anterior: abrí GuildHub-Logs.html y tocá «Guardar en GuildHub»."))
		return "old"
	end
	Logs.made = file.made
	local st
	for _, chunk in ipairs(file.chunks) do
		local ok, pull, blob = pcall(chunk)
		if ok and type(pull) == "table" and pull.enc and pull.at and type(pull.p) == "table" then
			pull.blob = blob
			Normalize(pull)
			AddPull(pull)
		elseif not ok then
			Logs.why = pull; st = "error"
		end
	end
	file.chunks = nil -- ya leídas: liberar las funciones
	if st == "error" then H.Print(L("Algunos intentos del registro no se pudieron leer: guardalos de nuevo desde GuildHub-Logs.html.")) end
	return st
end

-- Registro externo (GuildHub-Logs.html) desactivado por ahora: pesaba mucho al entrar. El
-- código queda; para volver a usarlo, poner esto en true y volver a listar
-- Datos\Registro.lua en el TOC.
Logs.ENABLED = false

-- Lee (una vez por sesión) el registro propio y los resúmenes compartidos por el gremio.
function Logs.Load()
	if loaded then return status end
	loaded = true
	if not Logs.ENABLED then
		H.LogFile = nil
		status = "off"
		return status
	end
	local st = LoadLocal()
	Logs.localStatus = st or "ok"
	AddShared()
	status = #pulls > 0 and "ok" or (st or "empty")
	return status
end

-- Llegaron resúmenes nuevos del gremio: sumarlos sin releer todo.
H:On("GH_DATA_CHANGED", function(coll)
	if coll ~= "logs" or not loaded then return end
	if AddShared() > 0 then
		status = "ok"
		H:Fire("GH_LOGS_CHANGED")
	end
end)

function Logs.Status()
	return Logs.Load(), #pulls, Logs.made
end

-- Todos los intentos del registro contra un jefe (sólo las fichas, sin descomprimir).
function Logs.ForEnc(enc)
	if Logs.Load() ~= "ok" then return {} end
	return byEnc[enc] or {}
end

-------------------------------------------------------------------------------
-- Detalle comprimido (a pedido)
-------------------------------------------------------------------------------
local UNESC = { ["0"] = "\0", ["1"] = "\n", ["2"] = "\r", ["3"] = "\26", ["4"] = "[", ["5"] = "]", ["6"] = "~" }

local function Inflate(s)
	local EU = C_EncodingUtil
	if not (EU and EU.DecompressString) then return nil, L("este cliente no puede descomprimir: guardá con el formato «Sin comprimir»") end
	local M, tries = Enum and Enum.CompressionMethod, {}
	if M then for _, k in ipairs({ "Zlib", "Deflate", "Gzip" }) do if M[k] then tries[#tries + 1] = M[k] end end end
	for _, m in ipairs(tries) do
		local ok, out = pcall(EU.DecompressString, s, m)
		if ok and type(out) == "string" and out ~= "" then return out end
	end
	local ok, out = pcall(EU.DecompressString, s)
	if ok and type(out) == "string" and out ~= "" then return out end
	return nil, L("no se pudo descomprimir: probá guardar con el formato «Sin comprimir»")
end

local function Release(pull)
	for _, row in pairs(pull.p) do setmetatable(row, nil) end
	pull._d, pull._tl, pull.deaths, pull.foes, pull.sn, pull.tn = nil, nil, nil, nil, nil, nil
	for i = #open, 1, -1 do if open[i] == pull then table.remove(open, i) end end
end

local function Touch(pull)
	for i = #open, 1, -1 do if open[i] == pull then table.remove(open, i) end end
	open[#open + 1] = pull
	while #open > KEEP_OPEN do Release(open[1]) end
end

-- Descomprime el detalle de un intento y lo deja a mano: las filas de pull.p pasan a ver
-- sus campos detallados (sp, cs, bu, de, mt, ...) y el intento gana deaths, foes, sn y tn.
function Logs.Detail(pull, quiet)
	if not pull then return nil end
	if pull._d then if not quiet then Touch(pull) end return pull._d end
	if type(pull.blob) ~= "string" then
		-- resumen compartido: ya viene armado, sólo sin eventos
		local sd = pull.sd
		if type(sd) ~= "table" then
			Logs.why = L("de este intento sólo llegó la ficha (es viejo o no cupo en el envío)")
			return nil
		end
		local d = { p = sd.p or {}, deaths = sd.deaths or {}, foes = sd.foes, sn = sd.sn or {}, tn = {}, evs = "", ix = {} }
		for _, row in pairs(pull.p) do
			local q = d.p[row._src]
			if q then
				-- los totales viajan sólo en la ficha: completarlos en la fila del detalle
				for k, v in pairs(row) do
					if type(k) == "string" and k:sub(1, 1) ~= "_" and q[k] == nil then q[k] = v end
				end
				setmetatable(row, { __index = q })
			end
		end
		for _, dd in ipairs(d.deaths) do dd.n = Fix(dd.n) end
		for _, foe in ipairs(d.foes or {}) do
			local by = {}
			for n, a in pairs(foe.by or {}) do local k = Fix(n); by[k] = (by[k] or 0) + a end
			foe.by = by
		end
		pull._d, pull.deaths, pull.foes, pull.sn, pull.tn = d, d.deaths, d.foes, d.sn, d.tn
		if not quiet then Touch(pull) end
		return d
	end
	local s = pull.blob
	if pull.f == "b64" then
		local EU = C_EncodingUtil
		local ok, out = pcall(function() return EU.DecodeBase64(s) end)
		if not ok or type(out) ~= "string" then Logs.why = L("este cliente no puede leer Base64: guardá con otro formato") return nil end
		s = out
	else
		s = s:gsub("~(.)", UNESC)
	end
	if pull.f ~= "raw" then
		local out, why = Inflate(s)
		if not out then Logs.why = why return nil end
		s = out
	end
	local i, len, m = 1, 0, 1
	while true do
		local b = byte(s, i); i = i + 1
		if not b then return nil end
		if b < 128 then len = len + b * m break end
		len, m = len + (b - 128) * m, m * 128
	end
	local fn, err = loadstring(sub(s, i, i + len - 1), "GuildHub log")
	local ok, d = false, err
	if fn then ok, d = pcall(fn) end
	if not ok or type(d) ~= "table" then Logs.why = tostring(d) return nil end
	d.evs = sub(s, i + len)
	d.p, d.ix = d.p or {}, d.ix or {}
	for _, row in pairs(pull.p) do
		local q = d.p[row._src]
		if q then setmetatable(row, { __index = q }) end
	end
	for _, dd in ipairs(d.deaths or {}) do dd.n = Fix(dd.n) end
	for _, foe in ipairs(d.foes or {}) do
		local by = {}
		for n, a in pairs(foe.by or {}) do local k = Fix(n); by[k] = (by[k] or 0) + a end
		foe.by = by
	end
	pull._d, pull.deaths, pull.foes, pull.sn, pull.tn = d, d.deaths or {}, d.foes, d.sn or {}, d.tn or {}
	if not quiet then Touch(pull) end
	return d
end

-- Todos los eventos de un jugador, en orden: { t, k, id, a, crit, per, pet, abs, ref, dose, s, x, y }.
-- t en segundos desde el inicio; x: nombre del otro participante; y: extra (vida %, recurso %,
-- sobresanación) o, en interrupciones y disipaciones, el hechizo propio usado.
function Logs.Events(pull, name)
	local d = Logs.Detail(pull)
	local row = d and pull.p[name]
	local ix = row and d.ix[row._src]
	if not ix then return nil end
	local s, i, n = d.evs, ix[1], ix[3]
	local function uv()
		local v, m = 0, 1
		while true do
			local b = byte(s, i); i = i + 1
			if b < 128 then return v + b * m end
			v, m = v + (b - 128) * m, m * 128
		end
	end
	local ids, strs, tn = d.ids or {}, d.strs or {}, d.tn or {}
	local ev, t = {}, 0
	for j = 1, n do
		local z = uv()
		t = t + ((z % 2 == 1) and -(z + 1) / 2 or z / 2)
		ev[j] = { t = t / 1000 }
	end
	for j = 1, n do local c = byte(s, i); i = i + 1; ev[j].k = sub(KC, c + 1, c + 1) end
	for j = 1, n do ev[j].id = ids[uv() + 1] or 0 end
	for j = 1, n do ev[j].a = uv() end
	for j = 1, n do
		local f = byte(s, i); i = i + 1
		if f > 0 then
			local e = ev[j]
			if band(f, 1) > 0 then e.crit = true end
			if band(f, 2) > 0 then e.per = true end
			if band(f, 4) > 0 then e.pet = true end
			if band(f, 8) > 0 then e.abs = true end
			if band(f, 16) > 0 then e.ref = true end
			if band(f, 32) > 0 then e.dose = true end
		end
	end
	for j = 1, n do
		local v = uv()
		if v > 0 then
			local e = ev[j]
			if e.k == "M" or e.k == "F" then e.s = strs[v] elseif e.dose then e.dose = v end
		end
	end
	for j = 1, n do local v = uv(); if v > 0 then ev[j].x = tn[v] end end
	for j = 1, n do
		local v = uv()
		if v > 0 then
			local e = ev[j]
			if e.k == "I" or e.k == "X" then e.y = ids[v] else e.y = v - 1 end
		end
	end
	return ev
end

-- Intento del registro que corresponde a un encuentro guardado por GuildHub.
function Logs.ForRecord(r)
	if not r then return nil end
	if r.log then return r.log end
	if not r.enc or Logs.Load() ~= "ok" then return nil end
	local best, bestD
	for _, pull in ipairs(byEnc[r.enc] or {}) do
		local d = math.abs((pull.at or 0) - (r.at or 0))
		if d <= MATCH_SECONDS and (not bestD or d < bestD) then best, bestD = pull, d end
	end
	return best
end

-- Nombre de un hechizo: el del cliente o, si no lo conoce, el que vino en el registro.
function Logs.SpellName(pull, id)
	local n = id and id > 0 and C_Spell and C_Spell.GetSpellName and Plain(C_Spell.GetSpellName(id))
	if n then return n end
	if id == -1 then return L("Entorno (caídas, lava...)") end
	local known = pull and ((pull.sn and pull.sn[id]) or (pull.ks and pull.ks[id]))
	return known or (id and (L("hechizo ") .. id)) or "?"
end

local function SpellList(list, who)
	local out = {}
	for _, e in ipairs(list or {}) do
		if (e.a or 0) > 0 then out[#out + 1] = { id = e.i, a = e.a, n = e[who] } end
	end
	return #out > 0 and out or nil
end

local function CountList(list)
	local out = {}
	for _, e in ipairs(list or {}) do out[#out + 1] = { id = e.i, a = e.n } end
	return #out > 0 and out or nil
end

-- Convierte un intento del registro en un encuentro como los de GuildHub (para Análisis y Progreso).
-- Usa sólo la ficha; el desglose por habilidad (row.sp) y los objetivos (rec.foes) se
-- descomprimen recién cuando alguien los pide.
function Logs.ToRecord(pull)
	local dur = (pull.dur and pull.dur > 0) and pull.dur or 1
	local rec = {
		id = "log:" .. (pull.key or (pull.enc .. ":" .. pull.at)), enc = pull.enc, name = pull.name, diff = pull.diff, size = pull.size,
		ok = pull.ok and true or false, kind = pull.kind, at = pull.at, dur = pull.dur, zone = pull.zone,
		p = {}, deaths = {}, meter = true, fromLog = true, log = pull, ls = pull.ls,
	}
	local present = {}
	for name, row in pairs(pull.p) do
		present[name] = true
		local r = {
			c = row.c, dmg = row.dmg, dps = (row.dmg or 0) / dur, heal = row.heal, hps = (row.heal or 0) / dur,
			ab = row.ab, tk = row.tk, dt = row.dt, ki = row.ki, di = row.di,
		}
		local src = row._src
		setmetatable(r, { __index = function(t, k)
			if k ~= "sp" then return nil end
			local d = Logs.Detail(pull)
			local q = d and d.p[src]
			if not q then return nil end
			local sp = q.sp or {}
			local out = {
				dmg = SpellList(sp.dmg, "pet"), heal = SpellList(sp.heal, "pet"), ab = SpellList(sp.ab, "pet"), tk = SpellList(sp.tk, "s"),
				ki = CountList(q.kl), di = CountList(q.dl),
			}
			rawset(t, "sp", out)
			return out
		end })
		rec.p[name] = r
	end
	rec.hurt = pull.hu or {}
	for _, d in ipairs(pull.ds or {}) do
		rec.deaths[#rec.deaths + 1] = { n = d.n, t = d.t, s = d.k, sn = d.k and pull.ks[d.k], by = d.by, b = d.b }
	end
	setmetatable(rec, { __index = function(t, k)
		if k ~= "foes" then return nil end
		if not Logs.Detail(pull) then return nil end
		rawset(t, "foes", pull.foes)
		return pull.foes
	end })
	rec.core = H.RaidLog.DetectCore(present)
	return rec
end

-- Intentos del registro que no tienen pareja entre los encuentros dados.
function Logs.Orphans(records)
	if Logs.Load() ~= "ok" then return {} end
	local used = {}
	for _, r in ipairs(records) do
		local p = Logs.ForRecord(r)
		if p then used[p] = true end
	end
	local out = {}
	for _, pull in ipairs(pulls) do
		if not used[pull] then
			pull._rec = pull._rec or Logs.ToRecord(pull)
			out[#out + 1] = pull._rec
		end
	end
	return out
end
-------------------------------------------------------------------------------
-- Compartir con el gremio (resumen sin línea de tiempo)
-------------------------------------------------------------------------------
local SKIP_HDR = { blob = true, f = true, kind = true, p = true, shared = true, by = true, sd = true,
	deaths = true, foes = true, sn = true, tn = true }

local function CopyRow(row, drop)
	local r = {}
	for k, v in pairs(row) do
		if type(k) == "string" and k:sub(1, 1) ~= "_" and k ~= "c" and not (drop and drop[k]) then r[k] = v end
	end
	return r
end

-- Ya no se comparte: sólo se guarda una copia local. Antes se medía armando el mensaje
-- entero (hasta 4 veces por intento, cada 8 s), lo que trababa el juego; ahora se estima
-- por cantidad de datos.
local function Fits(_, item)
	local d = item.d
	if not d then return true end
	local n = 0
	for _, r in pairs(d.p or {}) do
		n = n + 1
		for _, v in pairs(r) do if type(v) == "table" then for _ in pairs(v) do n = n + 1 end end end
	end
	for _, x in ipairs(d.deaths or {}) do n = n + 2 + (type(x.ev) == "table" and #x.ev or 0) end
	if type(d.foes) == "table" then for _ in pairs(d.foes) do n = n + 4 end end
	return n <= MAX_SHARE / 40
end

-- Arma el resumen de un intento propio. Si no entra en un mensaje se va achicando:
-- sin objetivos, sin auras y, en último caso, sólo la ficha.
local function Pack(pull)
	local h = {}
	for k, v in pairs(pull) do
		if type(k) == "string" and k:sub(1, 1) ~= "_" and not SKIP_HDR[k] and type(v) ~= "function" then h[k] = v end
	end
	h.p = {}
	for _, row in pairs(pull.p) do h.p[row._src or "?"] = CopyRow(row) end
	local item = { h = h, ev = pull.ev or 0 }
	-- derrotas: sólo la ficha (el detalle se comparte de las victorias)
	if not pull.ok then return item end
	if (H.Now() - (pull.at or 0)) > SHARE_DETAIL_DAYS * 86400 then return item end
	local wasOpen = pull._d ~= nil
	local d = Logs.Detail(pull, true)
	if d then
		-- filas sin los totales que ya van en la ficha
		local rows = {}
		for n, q in pairs(d.p) do
			local hr = h.p[n] or {}
			local r = {}
			for k, v in pairs(q) do
				if type(k) == "string" and k:sub(1, 1) ~= "_" and hr[k] ~= v then r[k] = v end
			end
			rows[n] = r
		end
		-- muertes: los últimos 6 golpes/curas antes de morir
		local deaths = {}
		for i, dd in ipairs(d.deaths or {}) do
			local c = {}
			for k, v in pairs(dd) do c[k] = v end
			if type(dd.ev) == "table" and #dd.ev > 6 then
				c.ev = {}
				for j = #dd.ev - 5, #dd.ev do c.ev[#c.ev + 1] = dd.ev[j] end
			end
			deaths[i] = c
		end
		-- nombres de hechizos: sólo los que el juego no conoce (todos usan el mismo cliente,
		-- así que lo que reconoce el que envía lo reconocen los demás)
		local sn
		local get = C_Spell and C_Spell.GetSpellName
		for id, name in pairs(d.sn or {}) do
			local known = get and tonumber(id) and Plain(get(tonumber(id)))
			if not known then sn = sn or {}; sn[id] = name end
		end
		item.d = { p = rows, deaths = deaths, foes = d.foes, sn = sn }
		if not Fits(pull.key, item) then
			item.d.foes = nil
			if not Fits(pull.key, item) then
				for _, r in pairs(rows) do r.bu, r.de = nil, nil end
				if not Fits(pull.key, item) then item.d = nil end
			end
		end
	end
	if not wasOpen then Release(pull) end
	return item
end

-- (Antes un reloj leía el registro entero al entrar y empaquetaba un intento cada 8 s para
-- compartirlo. Los registros ya no se comparten: ahora se leen recién al abrir Análisis.)

-- ¿Cuántos intentos propios faltan compartir? (para la interfaz)
function Logs.ShareStatus()
	if Logs.Load() ~= "ok" then return 0, 0 end
	local own, left = 0, 0
	local store = H.G().logs
	for _, pull in ipairs(pulls) do
		if pull.blob then
			own = own + 1
			local cur = store[pull.key]
			if not cur or (pull.ev or 0) > (tonumber(cur.ev) or 0) then left = left + 1 end
		end
	end
	return own, left
end

-------------------------------------------------------------------------------
-- Activar /combatlog solo en bandas (opción personal)
-------------------------------------------------------------------------------
local function UpdateCombatLog()
	if not H.db or not LoggingCombat or H.IsBlocked("LoggingCombat") then return end
	local on = LoggingCombat() and true or false
	if not H.db.autoCombatLog or not Logs.ENABLED then
		-- si se apagó la opción con el registro encendido por GuildHub, apagarlo
		if on and H.db.combatLogByUs then pcall(LoggingCombat, false); H.db.combatLogByUs = nil end
		return
	end
	local inInstance, itype = IsInInstance()
	local want = inInstance and itype == "raid"
	if want and not on then
		if pcall(LoggingCombat, true) then
			H.db.combatLogByUs = true
			H.Print(L("Registro de combate activado. Se apaga solo al salir de la instancia."))
		end
	elseif not want and on and H.db.combatLogByUs then
		pcall(LoggingCombat, false)
		H.db.combatLogByUs = nil
		H.Print(L("Registro de combate desactivado."))
	end
end
Logs.UpdateCombatLog = UpdateCombatLog
H:On("PLAYER_ENTERING_WORLD", function() C_Timer.After(2, UpdateCombatLog) end)
H:On("ZONE_CHANGED_NEW_AREA", function() C_Timer.After(2, UpdateCombatLog) end)
