-- GuildHub :: registro de encuentros de banda para análisis de desempeño
--
-- Fuente de datos: el medidor de daño integrado del cliente (C_DamageMeter).
-- Sus valores son secretos durante el combate; por eso cada encuentro se guarda
-- al terminar, en cuanto se levantan las restricciones de combate/encuentro.
-- Se registra por jugador: daño, DPS, sanación, HPS, daño recibido, daño evitable,
-- muertes, interrupciones y disipaciones; más asistencia, duración y resultado.
-- También el desglose por habilidad de cada jugador (row.sp[campo]).
local _, H = ...
local L = H.L
local Plain = H.Plain
local D = H.Data
local RaidLog = {}
H.RaidLog = RaidLog

local CLASS_OK = {}
for _, c in ipairs(D.CLASSES) do CLASS_OK[c] = true end

local current        -- encuentro en curso
local MergeNames
local warnedMeter = false

local function MeterAvailable()
	if not C_DamageMeter then return false, L("el cliente no tiene medidor de daño") end
	if C_DamageMeter.IsDamageMeterAvailable then
		local ok, avail, reason = pcall(C_DamageMeter.IsDamageMeterAvailable)
		if ok and avail == false then return false, Plain(reason) or L("el medidor de daño no está disponible") end
	end
	return true
end

local function GroupSnapshot()
	local out = {}
	local n = GetNumGroupMembers()
	if IsInRaid() then
		for i = 1, n do
			local name, _, sub, _, _, class = GetRaidRosterInfo(i)
			name = H.FullName(Plain(name))
			if name then out[name] = { c = Plain(class), g = Plain(sub) } end
		end
	else
		local me = H.Me()
		if me then out[me] = { c = select(2, UnitClass("player")), g = 1 } end
		for i = 1, 4 do
			local u = "party" .. i
			if UnitExists(u) then
				local name = H.UnitFullName(u)
				if name then out[name] = { c = select(2, UnitClass(u)), g = 1 } end
			end
		end
	end
	return out
end

-------------------------------------------------------------------------------
-- Consumibles activos en el grupo al empezar cada jefe (frascos, elixires, comida...).
-- Durante un encuentro el cliente puede ocultar los datos de los efectos: entonces se usa
-- la última lectura de fuera de combate (pronto, alistarse o al entrar en combate).
-------------------------------------------------------------------------------
local consCache = { at = 0, p = {}, x = {} }   -- x: cuándo vence cada uno (reloj del juego)
local CONS_FRESH = 900 -- segundos que vale la última lectura

local function UnitConsumables(unit)
	if not (C_UnitAuras and C_UnitAuras.GetAuraDataByIndex) then return nil end
	local out, exp, readable = {}, {}, false
	for i = 1, 40 do
		local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, unit, i, "HELPFUL")
		if not ok or not aura then break end
		local id, name = Plain(aura.spellId), Plain(aura.name)
		if id or name then readable = true end
		if id and D.ConsCat(id, name) then
			out[#out + 1] = id
			local e = tonumber(Plain(aura.expirationTime))
			exp[#out] = (e and e > 0) and e or false
		end
	end
	if readable then return out, exp end
	return nil
end

local function ScanConsumables()
	local out, exps = {}, {}
	local units = {}
	if IsInRaid() then
		for i = 1, GetNumGroupMembers() do units[#units + 1] = "raid" .. i end
	else
		units[1] = "player"
		for i = 1, 4 do units[#units + 1] = "party" .. i end
	end
	for _, u in ipairs(units) do
		if UnitExists(u) then
			local name = H.UnitFullName(u)
			local ids, exp
			if name then ids, exp = UnitConsumables(u) end
			if ids then out[name] = ids; exps[name] = exp end
		end
	end
	return out, exps
end

local function RefreshConsCache()
	if not IsInGroup() then return end
	local ok, snap, exps = pcall(ScanConsumables)
	if not ok then return end
	for n, ids in pairs(snap) do consCache.p[n] = ids; consCache.x[n] = exps[n] end
	consCache.at = GetTime()
end
H:On("READY_CHECK", RefreshConsCache)
H:On("PLAYER_REGEN_DISABLED", RefreshConsCache)

-- Lo que tiene cada presente ahora (o en la última lectura reciente). nil si no hay nada.
-- También devuelve cuántos segundos le quedaban a cada uno (para saber cuándo se volvió a
-- tomar: si al jefe siguiente le queda más, es uno nuevo).
local function ConsumablesNow(roster)
	local ok, live, liveX = pcall(ScanConsumables)
	if not ok then live, liveX = {}, {} end
	local now = GetTime()
	local fresh = now - consCache.at < CONS_FRESH
	local out, left
	for name in pairs(roster) do
		local ids, exp = live[name], liveX[name]
		if not ids and fresh then ids, exp = consCache.p[name], consCache.x[name] end
		if ids and #ids > 0 then
			out = out or {}
			out[name] = ids
			if exp then
				local l = {}
				for i = 1, #ids do l[i] = exp[i] and math.max(0, math.floor(exp[i] - now)) or -1 end
				left = left or {}
				left[name] = l
			end
		end
	end
	return out, left
end

-- Core (roster) que mejor coincide con los presentes.
function RaidLog.DetectCore(present)
	if H.activeCore and H.G().rosters[H.activeCore] and not H.G().rosters[H.activeCore].del then
		return H.activeCore
	end
	local best, bestScore = nil, 0
	for id, r in pairs(H.G().rosters) do
		if not r.del and type(r.members) == "table" then
			local total, hit = 0, 0
			for name in pairs(r.members) do
				total = total + 1
				if present[name] then hit = hit + 1 end
			end
			local score = total > 0 and hit / total or 0
			if hit >= 3 and score > bestScore then best, bestScore = id, score end
		end
	end
	return best
end

local METRICS = {
	{ field = "dmg",  type = "DamageDone",           ps = "dps", sp = true },
	{ field = "heal", type = "HealingDone",          ps = "hps", sp = true },
	{ field = "tk",   type = "DamageTaken",          sp = true },
	{ field = "av",   type = "AvoidableDamageTaken" },
	{ field = "ki",   type = "Interrupts",           sp = true },
	{ field = "di",   type = "Dispels",              sp = true },
	{ field = "ab",   type = "Absorbs",              sp = true },
}
-- Cualquier otra estadística que ofrezca el medidor del juego se guarda también (en row.x).
local KNOWN_TYPES = { DamageDone = true, Dps = true, HealingDone = true, Hps = true, DamageTaken = true,
	AvoidableDamageTaken = true, Interrupts = true, Dispels = true, Absorbs = true, Deaths = true }

local function LatestSession(bossName)
	local ok, list = pcall(C_DamageMeter.GetAvailableCombatSessions)
	if not ok or type(list) ~= "table" or #list == 0 then return nil end
	local best, bestByName
	for _, s in ipairs(list) do
		local id = Plain(s.sessionID)
		if id then
			if not best or id > best.sessionID then best = s end
			local nm = Plain(s.name)
			if bossName and nm and nm:find(bossName, 1, true) and (not bestByName or id > bestByName.sessionID) then
				bestByName = s
			end
		end
	end
	return bestByName or best
end

local function ReadSources(sessionID, typeName)
	local t = Enum.DamageMeterType and Enum.DamageMeterType[typeName]
	if not t then return nil end
	local ok, s = pcall(C_DamageMeter.GetCombatSessionFromID, sessionID, t)
	if not ok or type(s) ~= "table" or type(s.combatSources) ~= "table" then return nil end
	return s.combatSources
end

local function SourceName(src)
	local cls = Plain(src.classFilename)
	if not cls or not CLASS_OK[cls] then return nil end
	local guid = Plain(src.sourceGUID)
	if guid and not guid:find("^Player%-") then return nil end
	return H.FullName(Plain(src.name)), cls
end

-- Momento de la muerte y golpe que la causó (recapitulación de muerte del juego).
local function DeathInfo(name, src)
	local info = { n = name }
	local t = Plain(src.deathTimeSeconds)
	if t and t >= 0 then info.t = math.floor(t + 0.5) end
	local rid = Plain(src.deathRecapID)
	if rid and rid ~= 0 and C_DeathRecap and C_DeathRecap.GetRecapEvents then
		local ok, events = pcall(C_DeathRecap.GetRecapEvents, rid)
		local e = ok and type(events) == "table" and events[1]
		if type(e) == "table" then
			info.s = Plain(e.spellId)
			info.sn = Plain(e.spellName)
			info.by = Plain(e.caster)
			info.a = Plain(e.amount)
			-- golpes recibidos en los últimos 5 segundos antes de morir
			local last, burst = Plain(e.timestamp), 0
			if last then
				for _, ev in ipairs(events) do
					local ts, amt = Plain(ev.timestamp), Plain(ev.amount)
					if ts and amt and last - ts <= 5 then burst = burst + amt end
				end
				info.b = burst
			end
		end
	end
	return info
end

-- Habilidades que más daño le hicieron a la banda (por hechizo, con evitable/letal).
local function HurtfulSpells(sid)
	local T = Enum.DamageMeterType and Enum.DamageMeterType.DamageTaken
	local list = ReadSources(sid, "DamageTaken")
	if not T or not list or not C_DamageMeter.GetCombatSessionSourceFromID then return nil end
	local agg = {}
	for _, src in ipairs(list) do
		local guid = Plain(src.sourceGUID)
		if guid and guid:find("^Player%-") then
			local ok, s = pcall(C_DamageMeter.GetCombatSessionSourceFromID, sid, T, guid)
			if ok and type(s) == "table" and type(s.combatSpells) == "table" then
				for _, sp in ipairs(s.combatSpells) do
					local id, amt = Plain(sp.spellID), Plain(sp.totalAmount)
					if id and amt and amt > 0 then
						local a = agg[id]
						if not a then a = { id = id, a = 0, n = 0 }; agg[id] = a end
						a.a = a.a + amt
						a.n = a.n + 1
						if Plain(sp.isAvoidable) then a.av = true end
						if Plain(sp.isDeadly) then a.d = true end
						a.src = a.src or Plain(sp.creatureName)
					end
				end
			end
		end
	end
	local out = {}
	for _, a in pairs(agg) do out[#out + 1] = a end
	table.sort(out, function(x, y) return x.a > y.a end)
	for i = #out, 13, -1 do out[i] = nil end
	return out
end

-- Desglose por habilidad de un jugador en una estadística (lo mismo que muestra un
-- medidor al hacer clic en una barra). Se guardan las habilidades principales y,
-- además, cualquier otro dato numérico que el cliente dé por habilidad.
local SP_SKIP = { spellID = true, totalAmount = true, amountPerSecond = true, creatureName = true, isAvoidable = true, isDeadly = true }
local MAX_SPELLS = 20

-- Habilidades de una fuente del medidor (jugador o enemigo).
local function SourceSpells(sid, typeName, src)
	local T = Enum.DamageMeterType and Enum.DamageMeterType[typeName]
	local guid, cid = Plain(src.sourceGUID), Plain(src.sourceCreatureID)
	if not T or not (guid or cid) or not C_DamageMeter.GetCombatSessionSourceFromID then return nil end
	local ok, s = pcall(C_DamageMeter.GetCombatSessionSourceFromID, sid, T, guid, cid)
	if not ok or type(s) ~= "table" or type(s.combatSpells) ~= "table" then return nil end
	return s.combatSpells
end

-- La otra unidad de una habilidad (quién pegó, a quién, o la mascota que la usó).
local function SpellUnit(sp)
	local det = sp.combatSpellDetails
	if type(det) ~= "table" then return nil end
	if det.unitName == nil and type(det[1]) == "table" then det = det[1] end
	local name = Plain(det.unitName)
	if type(name) ~= "string" or name == "" then return nil end
	return name, Plain(det.unitClassFilename), Plain(det.isPet) and true or nil, Plain(det.isMob) and true or nil
end

local function Breakdown(sid, typeName, src)
	local list = SourceSpells(sid, typeName, src)
	if not list then return nil end
	local out = {}
	for _, sp in ipairs(list) do
		local id, amt = Plain(sp.spellID), Plain(sp.totalAmount)
		if id and amt and amt > 0 then
			local e = { id = id, a = amt }
			local who = Plain(sp.creatureName)
			if type(who) == "string" and who ~= "" then e.n = who end
			if Plain(sp.isAvoidable) then e.av = true end
			if Plain(sp.isDeadly) then e.d = true end
			local un, uc, pet, mob = SpellUnit(sp)
			if un then e.u, e.uc, e.pet, e.mob = un, (type(uc) == "string" and uc ~= "") and uc or nil, pet, mob end
			for k, v in pairs(sp) do
				if type(k) == "string" and not SP_SKIP[k] then
					v = Plain(v)
					if (type(v) == "number" and v ~= 0) or v == true then
						e.x = e.x or {}
						e.x[k] = v
					end
				end
			end
			out[#out + 1] = e
		end
	end
	table.sort(out, function(x, y) return x.a > y.a end)
	for i = #out, MAX_SPELLS + 1, -1 do out[i] = nil end
	return #out > 0 and out or nil
end

-- Daño que recibió cada enemigo (jefe, adds) y qué jugador se lo hizo.
local MAX_FOES = 12
local function Foes(sid)
	local list = ReadSources(sid, "EnemyDamageTaken")
	if not list then return nil end
	local out = {}
	for _, src in ipairs(list) do
		local name, amt = Plain(src.name), Plain(src.totalAmount)
		if type(name) == "string" and name ~= "" and amt and amt > 0 then
			local foe = { n = name, a = amt, id = Plain(src.sourceCreatureID), by = {} }
			for _, sp in ipairs(SourceSpells(sid, "EnemyDamageTaken", src) or {}) do
				local who, a = SpellUnit(sp), Plain(sp.totalAmount)
				who = who and H.FullName(who)
				if who and a and a > 0 then foe.by[who] = (foe.by[who] or 0) + a end
			end
			out[#out + 1] = foe
		end
	end
	table.sort(out, function(x, y) return x.a > y.a end)
	for i = #out, MAX_FOES + 1, -1 do out[i] = nil end
	return #out > 0 and out or nil
end

local function Capture(enc)
	local okMeter, why = MeterAvailable()
	local rec = {
		enc = enc.id, name = enc.name, diff = enc.diff, size = enc.size, ok = enc.success and true or false, kind = enc.kind,
		at = enc.start, dur = enc.dur, zone = enc.zone, p = {}, cons = enc.cons, cl = enc.consLeft,
	}
	for name, info in pairs(enc.roster) do
		rec.p[name] = { c = info.c }
	end
	if okMeter then
		local session = LatestSession(enc.name)
		local sid = session and Plain(session.sessionID)
		if sid then
			local d = Plain(session.durationSeconds)
			if d and d > 0 then rec.dur = d end
			for _, m in ipairs(METRICS) do
				local srcs = ReadSources(sid, m.type)
				if srcs then
					for _, src in ipairs(srcs) do
						local name, cls = SourceName(src)
						local amount = Plain(src.totalAmount)
						if name and amount then
							local row = rec.p[name] or { c = cls }
							rec.p[name] = row
							row[m.field] = amount
							if m.ps then row[m.ps] = Plain(src.amountPerSecond) or (rec.dur > 0 and amount / rec.dur or 0) end
							if m.sp and amount > 0 then
								local b = Breakdown(sid, m.type, src)
								if b then
									row.sp = row.sp or {}
									row.sp[m.field] = b
								end
							end
						end
					end
				end
			end
			-- estadísticas adicionales del medidor (si el cliente las tiene)
			if type(Enum.DamageMeterType) == "table" then
				for typeName in pairs(Enum.DamageMeterType) do
					if type(typeName) == "string" and not KNOWN_TYPES[typeName] then
						local srcs = ReadSources(sid, typeName)
						if srcs then
							for _, src in ipairs(srcs) do
								local name, cls = SourceName(src)
								local amount = Plain(src.totalAmount)
								if name and amount and amount ~= 0 then
									local row = rec.p[name] or { c = cls }
									rec.p[name] = row
									row.x = row.x or {}
									row.x[typeName] = amount
								end
							end
						end
					end
				end
			end
			local deaths = ReadSources(sid, "Deaths")
			if deaths then
				rec.deaths = {}
				for _, src in ipairs(deaths) do
					local name, cls = SourceName(src)
					if name then
						local row = rec.p[name] or { c = cls }
						rec.p[name] = row
						row.dt = (row.dt or 0) + 1
						rec.deaths[#rec.deaths + 1] = DeathInfo(name, src)
					end
				end
				table.sort(rec.deaths, function(a, b) return (a.t or 0) < (b.t or 0) end)
			end
			rec.hurt = HurtfulSpells(sid)
			rec.foes = Foes(sid)
			rec.meter = true
		end
	elseif not warnedMeter then
		warnedMeter = true
		H.Print(L("Encuentro registrado sin estadísticas: %s. Activá el medidor de daño del juego (Opciones > Juego) para guardar DPS/HPS."), why or "?")
	end
	rec.core = RaidLog.DetectCore(enc.roster)
	local id = ("%d:%d"):format(enc.id or 0, math.floor((enc.start or 0) / 60))
	rec.id = id
	if H.CanEdit() then
		H.Sync:Publish("raids", id, rec)
	else
		rec.by = H.Me()
		H.G().raids[id] = rec
		H:Fire("GH_DATA_CHANGED", "raids", id)
	end
	H:Fire("GH_ENCOUNTER_SAVED", rec)
end

-- Espera a que el cliente desclasifique los datos y captura.
local function CaptureWhenReadable(enc, tries)
	tries = tries or 0
	if H.CombatRestricted() and tries < 120 then
		C_Timer.After(1, function() CaptureWhenReadable(enc, tries + 1) end)
		return
	end
	-- un instante extra: el medidor cierra la sesión justo al salir de combate
	C_Timer.After(0.5, function()
		local ok, err = pcall(Capture, enc)
		if not ok then geterrorhandler()(err) end
	end)
end

H:On("ENCOUNTER_START", function(encounterID, encounterName, difficultyID, groupSize)
	if not IsInGroup() then return end
	local _, instanceType = IsInInstance()
	-- sólo bandas, salvo que en Ajustes se pida registrar también mazmorras
	if instanceType ~= "raid" and not (instanceType == "party" and RaidLog.DungeonsOn()) then current = nil return end
	local zone = Plain((GetInstanceInfo())) or Plain(GetRealZoneText())
	current = {
		id = Plain(encounterID), name = Plain(encounterName) or "?", diff = Plain(difficultyID),
		size = Plain(groupSize), start = H.Now(), startGT = GetTime(), zone = zone,
		kind = instanceType == "raid" and "raid" or "party", roster = GroupSnapshot(),
	}
	current.cons, current.consLeft = ConsumablesNow(current.roster)
end)

H:On("ENCOUNTER_END", function(encounterID, encounterName, difficultyID, groupSize, success)
	if not current then return end
	local enc = current
	current = nil
	if Plain(encounterID) and enc.id and Plain(encounterID) ~= enc.id then return end
	enc.success = Plain(success) == 1 or Plain(success) == true
	enc.dur = GetTime() - enc.startGT
	CaptureWhenReadable(enc)
end)

-------------------------------------------------------------------------------
-- Bandas / mazmorras
-------------------------------------------------------------------------------
-- Análisis, Progreso y el registro detallado son sólo de bandas (las mazmorras se
-- registran únicamente en el botín, con su propio filtro).
function RaidLog.DungeonsOn() return false end

-- Tipo de un registro: "raid" o "party". Los viejos (sin tipo) se deducen del tamaño del grupo.
function RaidLog.Kind(r)
	if r.kind then return r.kind end
	if r.size and r.size > 0 and r.size <= 5 then return "party" end
	return "raid"
end

-- Tipo de una zona según los jefes registrados en ella (para botín viejo sin tipo).
function RaidLog.ZoneKind(zone)
	if not zone then return nil end
	for _, r in pairs(H.G().raids) do
		if type(r) == "table" and not r.del and r.zone == zone then return RaidLog.Kind(r) end
	end
	return nil
end

-- Filtro de alcance: false (todo lo visible), "@raid", "@party" o "z:<zona>".
function RaidLog.ScopeMatch(scope, kind, zone)
	if not scope then return true end
	if scope == "@raid" then return kind == "raid" end
	if scope == "@party" then return kind == "party" end
	local z = scope:match("^z:(.*)$")
	if z then return zone == z end
	return true
end

-- Opciones del desplegable: zonas presentes en "records" (lista de {kind, zone}).
function RaidLog.ScopeItems(records, withDungeons)
	local dungeons = withDungeons and true or false
	local items = { { value = false, text = dungeons and L("Bandas y mazmorras") or L("Todas las bandas") } }
	if dungeons then
		items[#items + 1] = { value = "@raid", text = L("Sólo bandas") }
		items[#items + 1] = { value = "@party", text = L("Sólo mazmorras") }
	end
	local seen, zones = {}, {}
	for _, r in ipairs(records) do
		if r.zone and not seen[r.zone] and (dungeons or r.kind == "raid") then
			seen[r.zone] = true
			zones[#zones + 1] = { value = "z:" .. r.zone, kind = r.kind,
				text = (dungeons and (r.kind == "party" and L("Mazmorra: ") or L("Banda: ")) or "") .. r.zone }
		end
	end
	table.sort(zones, function(a, b) if a.kind ~= b.kind then return a.kind == "raid" end return a.text < b.text end)
	for _, z in ipairs(zones) do items[#items + 1] = z end
	return items
end

-- Si el alcance elegido ya no está disponible (se apagó la opción de mazmorras), volver a "todo".
function RaidLog.ValidScope(scope, items)
	if not scope then return false end
	for _, it in ipairs(items) do if it.value == scope then return scope end end
	return false
end

-------------------------------------------------------------------------------
-- Consultas para el análisis (con eliminación de duplicados entre oficiales)
-------------------------------------------------------------------------------
-- Registros viejos: el mismo jugador pudo quedar dos veces ("Beer-Wizard" de la lista
-- del grupo y "Beer Wizard" del medidor). Se unen en el nombre con espacio.
MergeNames = function(r)
	local fix
	for name in pairs(r.p) do
		if name:find("-", 1, true) then
			local spaced = name:gsub("%-", " ", 1)
			if r.p[spaced] or (H.roster and H.roster[spaced]) then fix = fix or {}; fix[name] = spaced end
		end
	end
	if not fix then return end
	for old, new in pairs(fix) do
		local src, dst = r.p[old], r.p[new]
		if dst then
			for k, v in pairs(src) do if dst[k] == nil then dst[k] = v end end
		else
			r.p[new] = src
		end
		r.p[old] = nil
	end
	for _, d in ipairs(r.deaths or {}) do if fix[d.n] then d.n = fix[d.n] end end
end

-- Devuelve la lista de encuentros filtrada y ordenada por fecha.
function RaidLog.Encounters(filter)
	local list, all = {}, {}
	local dungeons = RaidLog.DungeonsOn()
	for key, r in pairs(H.G().raids) do
		if type(r) == "table" and not r.del and r.p then
			r.id = r.id or key
			MergeNames(r)
			all[#all + 1] = r
			if (dungeons or RaidLog.Kind(r) == "raid") and (not filter or filter(r)) then list[#list + 1] = r end
		end
	end
	-- intentos del registro de combate (GuildHub Logs) que GuildHub no guardó
	if H.Logs then
		for _, r in ipairs(H.Logs.Orphans(all)) do
			if (dungeons or RaidLog.Kind(r) == "raid") and (not filter or filter(r)) then list[#list + 1] = r end
		end
	end
	table.sort(list, function(a, b) return (a.at or a.ts or 0) < (b.at or b.ts or 0) end)
	-- colapsar el mismo intento registrado por varios
	local out, last = {}, nil
	for _, r in ipairs(list) do
		if last and last.enc == r.enc and math.abs((r.at or r.ts or 0) - (last.at or last.ts or 0)) < 45 then
			-- quedarse con el más completo
			if r.meter and not last.meter then out[#out] = r; last = r end
		else
			out[#out + 1] = r
			last = r
		end
	end
	RaidLog.AssignDays(out)
	return out
end

-- Día de banda: empieza cuando se empezó a registrar el combate (dato del registro) o con el
-- primer jefe, y sigue mientras no pasen 3 h entre un jefe y el siguiente (una noche que pasa
-- la medianoche queda en el día en que empezó).
local DAY_GAP = 3 * 3600
function RaidLog.AssignDays(list)
	local start, prevEnd
	for _, r in ipairs(list) do
		local at = r.at or r.ts or 0
		local pull = H.Logs and H.Logs.ForRecord(r)
		local ls = pull and pull.ls
		if not prevEnd or at - prevEnd > DAY_GAP then
			start = (ls and ls <= at and at - ls < 12 * 3600) and ls or at
		end
		r.day = date("%Y-%m-%d", start)
		r.dayAt = start
		prevEnd = math.max(prevEnd or 0, at + (r.dur or 0))
	end
end

-- Noche de banda = mismo día de banda y misma zona.
function RaidLog.NightKey(r)
	return (r.day or date("%Y-%m-%d", (r.at or r.ts or 0) - 6 * 3600)) .. "|" .. (r.zone or "?")
end

-- Días de banda con encuentros (los más nuevos primero): { day, at, zones, n }.
function RaidLog.Days(limit)
	local by, out = {}, {}
	for _, r in ipairs(RaidLog.Encounters()) do
		local d = by[r.day]
		if not d then d = { day = r.day, at = r.dayAt or r.at or 0, zones = {}, zl = {}, n = 0 }; by[r.day] = d; out[#out + 1] = d end
		d.n = d.n + 1
		if r.zone and not d.zones[r.zone] then d.zones[r.zone] = true; d.zl[#d.zl + 1] = r.zone end
	end
	table.sort(out, function(a, b) return a.at > b.at end)
	for i = #out, (limit or #out) + 1, -1 do out[i] = nil end
	return out
end

RaidLog.METRIC_LIST = {
	{ key = "dps",  label = "DPS",                 avg = true },
	{ key = "hps",  label = "HPS",                 avg = true },
	{ key = "dmg",  label = "Daño total" },
	{ key = "heal", label = "Sanación total" },
	{ key = "ab",   label = "Absorciones" },
	{ key = "tk",   label = "Daño recibido" },
	{ key = "av",   label = "Daño evitable recibido" },
	{ key = "dt",   label = "Muertes", count = true },
	{ key = "ki",   label = "Interrupciones", count = true },
	{ key = "di",   label = "Disipaciones", count = true },
}
H.LT(RaidLog.METRIC_LIST)

-- Nombres para las estadísticas adicionales que pueda dar el medidor del juego.
local EXTRA_LABELS = {
	EnemyDamageTaken = "Daño a enemigos", Overhealing = "Sobresanación", HealingTaken = "Sanación recibida",
	CrowdControl = "Control de masas", CrowdControlDone = "Control de masas", Resurrections = "Resurrecciones",
	ActivityTime = "Tiempo activo", Activity = "Tiempo activo",
}
H.LT(EXTRA_LABELS)

local function ExtraLabel(typeName)
	return EXTRA_LABELS[typeName] or (typeName:gsub("(%l)(%u)", "%1 %2"))
end

-- Métricas disponibles: las fijas y las adicionales que aparezcan en los encuentros dados.
function RaidLog.Metrics(encs)
	local out = {}
	for _, m in ipairs(RaidLog.METRIC_LIST) do out[#out + 1] = m end
	local seen = {}
	for _, r in ipairs(encs or {}) do
		for _, row in pairs(r.p or {}) do
			if type(row.x) == "table" then
				for typeName in pairs(row.x) do
					if not seen[typeName] then
						seen[typeName] = true
						out[#out + 1] = { key = "x:" .. typeName, label = ExtraLabel(typeName) }
					end
				end
			end
		end
	end
	return out
end

-- Valor de una métrica en la fila de un jugador.
function RaidLog.Value(row, key)
	local x = key:match("^x:(.+)$")
	if x then return type(row.x) == "table" and row.x[x] or nil end
	return row[key]
end

-------------------------------------------------------------------------------
-- Limpieza única (1.2.1): los jefes de mazmorra salen de Análisis, Progreso y del
-- registro detallado. El botín de mazmorras se conserva (antes se le anota el tipo,
-- porque después ya no quedan jefes de esa zona para deducirlo).
-------------------------------------------------------------------------------
H:On("GH_READY", function()
	if not H.db or H.db.cleanDungeons1 then return end
	for _, g in pairs(H.db.guilds or {}) do
		if type(g) == "table" then
			local zoneKind = {}
			for _, r in pairs(g.raids or {}) do
				if type(r) == "table" and not r.del and r.zone then zoneKind[r.zone] = zoneKind[r.zone] or RaidLog.Kind(r) end
			end
			for _, it in pairs(g.loot or {}) do
				if type(it) == "table" and not it.del and not it.kind and it.zone and zoneKind[it.zone] then it.kind = zoneKind[it.zone] end
			end
			for key, r in pairs(g.raids or {}) do
				if type(r) == "table" and not r.del and RaidLog.Kind(r) == "party" then g.raids[key] = nil end
			end
			for key, it in pairs(g.logs or {}) do
				local h = type(it) == "table" and it.h
				if h and h.size and h.size > 0 and h.size <= 5 then g.logs[key] = nil end
			end
		end
	end
	H.db.cleanDungeons1 = true
	H.db.recordDungeons = nil
	H:Fire("GH_DATA_CHANGED")
end)

-------------------------------------------------------------------------------
-- Aviso de muertes: cada uno con GuildHub lo ve en pantalla, y uno solo lo anuncia en
-- la banda. Las muertes seguidas se juntan en un mensaje (un wipe no son 20 líneas) y,
-- antes de anunciar, se fija si otro ya lo hizo: el líder primero, después los asistentes
-- y por último los demás, cada uno con su espera.
-------------------------------------------------------------------------------
local TAG = "[GuildHub]"
local deadState = {}      -- guid -> true/false (último estado visto)
local screenBuf, raidBuf = {}, {}
local heard = {}          -- nombre corto -> momento en que alguien ya lo anunció
local raidTimer
local heardMsgs = {}   -- anuncios de muertes de otros (últimos 30 s)
local function WasHeard(n, now)
	for _, h in ipairs(heardMsgs) do
		if now - h.t < 30 and h.m:find(n, 1, true) then return true end
	end
end

local function DeathOn(kind)
	if kind == "raid" then return H.db.deathRaid ~= false end
	return H.db.deathLocal ~= false
end

local function JoinNames(list, max)
	local shown = {}
	for i = 1, math.min(#list, max) do shown[i] = list[i] end
	local s = table.concat(shown, ", ")
	if #list > max then s = s .. (L(" y %d más")):format(#list - max) end
	return s
end

local function FlushScreen()
	local list = screenBuf
	screenBuf = {}
	if #list == 0 or not (RaidNotice_AddMessage and RaidWarningFrame) then return end
	local msg = #list == 1 and (L("%s murió")):format(list[1]) or (L("Murieron %d: %s")):format(#list, JoinNames(list, 6))
	RaidNotice_AddMessage(RaidWarningFrame, "|TInterface\\TargetingFrame\\UI-TargetingFrame-Skull:16|t " .. msg, { r = 1, g = 0.3, b = 0.3 })
end
local flushScreenSoon = H.Debounce(0.8, FlushScreen)

-- Cuánto espera cada uno antes de anunciar: así anuncia uno solo.
local function MyDelay()
	if UnitIsGroupLeader("player") then return 0.4 end
	local idx = UnitInRaid and Plain(UnitInRaid("player")) or 0
	if UnitIsGroupAssistant and Plain(UnitIsGroupAssistant("player")) then return 1.2 + (idx or 0) % 10 * 0.15 end
	return 2.8 + (idx or 0) * 0.25
end

local function FlushRaid()
	raidTimer = nil
	if not IsInGroup() or not DeathOn("raid") then wipe(raidBuf) return end
	if H.CombatRestricted() then return end   -- el juego no deja: se reintenta al salir de combate
	local now, list = GetTime(), {}
	for _, n in ipairs(raidBuf) do
		if not (heard[n] and now - heard[n] < 30) and not WasHeard(n, now) then list[#list + 1] = n end
	end
	wipe(raidBuf)
	if #list == 0 then return end
	local msg = #list == 1 and (L("%s murió")):format(list[1]) or (L("Murieron %d: %s")):format(#list, JoinNames(list, 8))
	for _, n in ipairs(list) do heard[n] = now end
	H.SendChat(TAG .. " " .. msg, IsInRaid() and "RAID" or "PARTY")
end

local function ScheduleRaid()
	if raidTimer or #raidBuf == 0 then return end
	raidTimer = true
	C_Timer.After(1.2 + MyDelay(), FlushRaid)
end

local function OnDied(name)
	local short = H.Short(name)
	if DeathOn("screen") then screenBuf[#screenBuf + 1] = short; flushScreenSoon() end
	if DeathOn("raid") then
		for _, n in ipairs(raidBuf) do if n == short then return end end
		raidBuf[#raidBuf + 1] = short
		ScheduleRaid()
	end
end

local function CheckUnit(unit)
	if not IsInGroup() or not IsInInstance() then return end
	local guid = Plain(UnitGUID(unit))
	if not guid or not guid:find("^Player") then return end
	local dead = Plain(UnitIsDeadOrGhost(unit))
	if dead == nil then return end
	if dead and UnitIsFeignDeath and Plain(UnitIsFeignDeath(unit)) then return end
	local before = deadState[guid]
	deadState[guid] = dead and true or false
	-- la primera vez que se ve a alguien sólo se anota (no avisar a los que ya estaban muertos)
	if before == false and dead then
		local name = H.UnitFullName(unit)
		if name then OnDied(name) end
	end
end

-- La vida cambia cientos de veces por segundo en una banda: sólo se mira a fondo cuando
-- cambia el estado de muerto o vivo de esa unidad (búsqueda en tabla, sin textos).
local GROUP_UNIT = { player = true }
for i = 1, 40 do GROUP_UNIT["raid" .. i] = true end
for i = 1, 4 do GROUP_UNIT["party" .. i] = true end
local lastDead = {}
local function OnUnitChange(unit)
	unit = Plain(unit)
	if not unit or not GROUP_UNIT[unit] then return end
	local dead = Plain(UnitIsDeadOrGhost(unit))
	if dead == nil or lastDead[unit] == dead then return end
	lastDead[unit] = dead
	CheckUnit(unit)
end
H:On("UNIT_HEALTH", OnUnitChange)
H:On("UNIT_FLAGS", OnUnitChange)
H:On("GROUP_ROSTER_UPDATE", function() wipe(lastDead) end)
H:On("PLAYER_DEAD", function() CheckUnit("player") end)

local function Snapshot()
	wipe(deadState)
	if not IsInGroup() then return end
	local raid = IsInRaid()
	local units = { "player" }
	for i = 1, raid and GetNumGroupMembers() or GetNumSubgroupMembers() do units[#units + 1] = raid and ("raid" .. i) or ("party" .. i) end
	for _, u in ipairs(units) do
		local guid = Plain(UnitGUID(u))
		local dead = Plain(UnitIsDeadOrGhost(u))
		if guid and dead ~= nil then deadState[guid] = dead and true or false end
	end
end
H:On("PLAYER_ENTERING_WORLD", function() C_Timer.After(2, Snapshot) end)
H:On("GROUP_ROSTER_UPDATE", function()
	-- los que entran se anotan con su estado actual, sin avisar
	if not IsInGroup() then wipe(deadState) return end
	local raid = IsInRaid()
	for i = 1, raid and GetNumGroupMembers() or GetNumSubgroupMembers() do
		local u = raid and ("raid" .. i) or ("party" .. i)
		local guid = Plain(UnitGUID(u))
		if guid and deadState[guid] == nil then
			local dead = Plain(UnitIsDeadOrGhost(u))
			if dead ~= nil then deadState[guid] = dead and true or false end
		end
	end
end)
H:On("PLAYER_REGEN_ENABLED", function() if #raidBuf > 0 and not raidTimer then ScheduleRaid() end end)

-- Si otro ya lo anunció, no repetirlo.
local function Heard(msg)
	msg = Plain(msg)
	if type(msg) ~= "string" or msg:sub(1, #TAG) ~= TAG then return end
	local now = GetTime()
	for i = #heardMsgs, 1, -1 do if now - heardMsgs[i].t > 30 then table.remove(heardMsgs, i) end end
	heardMsgs[#heardMsgs + 1] = { t = now, m = msg }
end
for _, ev in ipairs({ "CHAT_MSG_RAID", "CHAT_MSG_RAID_LEADER", "CHAT_MSG_PARTY", "CHAT_MSG_PARTY_LEADER" }) do
	H:On(ev, Heard)
end

-------------------------------------------------------------------------------
-- Cuánto se avanzó en un intento: el daño que se le hizo al jefe sobre su vida total.
-- La vida total se aprende de las victorias (ahí el daño al jefe es su vida entera).
-------------------------------------------------------------------------------
function RaidLog.BossDamage(r)
	local foes = r and r.foes
	if type(foes) ~= "table" or #foes == 0 then return nil end
	for _, f in ipairs(foes) do
		if f.n and r.name and f.n == r.name then return f.a end
	end
	return foes[1].a
end

local hpCache = {}
-- se vacía cuando cambian los encuentros guardados (antes se contaban todos en cada llamada)
H:On("GH_DATA_CHANGED", function(kind) if kind == "raids" or kind == nil then wipe(hpCache) end end)
H:On("GH_ENCOUNTER_SAVED", function() wipe(hpCache) end)
function RaidLog.BossHP(enc)
	if not enc then return nil end
	local all = H.G().raids
	if hpCache[enc] ~= nil then return hpCache[enc] or nil end
	local best = 0
	for _, r in pairs(all) do
		if type(r) == "table" and not r.del and r.enc == enc and r.ok then
			local d = RaidLog.BossDamage(r)
			if d and d > best then best = d end
		end
	end
	hpCache[enc] = best > 0 and best or false
	return best > 0 and best or nil
end

-- Fracción 0..1 (1 = victoria) o nil si no se sabe la vida del jefe
function RaidLog.Progress(r)
	if not r then return nil end
	if r.ok then return 1 end
	local hp = RaidLog.BossHP(r.enc)
	local d = RaidLog.BossDamage(r)
	if not hp or not d then return nil end
	return math.min(0.99, d / hp)
end
