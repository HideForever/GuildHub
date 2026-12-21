-- GuildHub :: lista del gremio, perfil propio (spec principal/secundaria) y profesiones
local _, H = ...
local D = H.Data
local Plain = H.Plain

-------------------------------------------------------------------------------
-- Caché de la lista del gremio (se reconstruye agrupando eventos)
-------------------------------------------------------------------------------
-- Días desde la última conexión (fracción incluida); nil si el cliente no lo informa.
function H.DaysOffline(i)
	if not GetGuildRosterLastOnline then return nil end
	local ok, y, m, d, h = pcall(GetGuildRosterLastOnline, i)
	if not ok then return nil end
	y, m, d, h = Plain(y), Plain(m), Plain(d), Plain(h)
	if not (y or m or d or h) then return nil end
	return (y or 0) * 365 + (m or 0) * 30 + (d or 0) + (h or 0) / 24
end

local function RebuildRoster()
	if not IsInGuild() then
		wipe(H.roster); H.rosterCount = 0
		return
	end
	local n = GetNumGuildMembers and GetNumGuildMembers() or 0
	if n == 0 then return end
	-- se reusan las fichas de cada miembro (antes se rehacían las 600+ en cada cambio de la
	-- lista, que el juego avisa muy seguido): menos basura en memoria
	local roster = H.roster
	local seenNow = {}
	local online = 0
	local myGUID = Plain(UnitGUID("player"))
	local myBase = Plain(UnitName("player"))
	local mine, mineByName
	for i = 1, n do
		local name, rankName, rankIndex, level, _, zone, note, officerNote, isOnline, _, classFile,
			_, _, _, _, _, guid = GetGuildRosterInfo(i)
		name = H.FullName(Plain(name))
		if name then
			guid = Plain(guid)
			if myGUID and guid == myGUID then mine = name
			elseif myBase and H.Short(name) == myBase then mineByName = name end
			isOnline = Plain(isOnline) and true or false
			local r = roster[name]
			if not r then r = {}; roster[name] = r end
			seenNow[name] = true
			r.rank, r.rankName, r.level = Plain(rankIndex) or 99, Plain(rankName) or "?", Plain(level) or 0
			r.class, r.zone, r.note, r.onote = Plain(classFile), Plain(zone), Plain(note), Plain(officerNote)
			r.online = isOnline
			r.off = not isOnline and H.DaysOffline(i) or 0
			if isOnline then online = online + 1 end
		end
	end
	for name in pairs(roster) do if not seenNow[name] then roster[name] = nil end end
	H.rosterCount, H.rosterOnline = n, online
	H.rosterReady = true
	if mine or mineByName then H.SetMe(mine or mineByName) end
	H:Fire("GH_ROSTER_UPDATED")
end

-- El juego avisa cambios de la lista muy seguido (alguien entra, sale o cambia de zona) y
-- rehacerla recorre a todo el gremio: como mucho una vez cada 20 s (60 s en una banda) y
-- nunca en combate, que es cuando más se notan los tirones.
local lastRebuild, rebuildQueued, rebuildWaitCombat = 0, false, false
local function QueueRebuild()
	if rebuildQueued then return end
	if InCombatLockdown() then rebuildWaitCombat = true return end
	local _, itype = IsInInstance()
	local gap = (itype == "raid") and 60 or 20
	local wait = math.max(1, lastRebuild + gap - GetTime())
	rebuildQueued = true
	C_Timer.After(wait, function()
		rebuildQueued = false
		if InCombatLockdown() then rebuildWaitCombat = true return end
		lastRebuild = GetTime()
		H.ProfCall("lista del gremio", RebuildRoster)
	end)
end
H:On("PLAYER_REGEN_ENABLED", function()
	if rebuildWaitCombat then rebuildWaitCombat = false; C_Timer.After(2, QueueRebuild) end
end)
H:On("GUILD_ROSTER_UPDATE", QueueRebuild)
H:On("PLAYER_GUILD_UPDATE", QueueRebuild)

function H.RequestRoster()
	if IsInGuild() and C_GuildInfo and C_GuildInfo.GuildRoster then C_GuildInfo.GuildRoster() end
end

-- Lista ordenada para la interfaz (reutiliza la tabla).
local sorted = {}
function H.RosterList(filter)
	wipe(sorted)
	for name, r in pairs(H.roster) do
		if not filter or filter(name, r) then
			sorted[#sorted + 1] = name
		end
	end
	return sorted
end

-------------------------------------------------------------------------------
-- Profesiones propias
-------------------------------------------------------------------------------
-- Nombres de profesiones en inglés y español (para clientes que no dan el id).
local PROF_NAMES = {
	[171] = { "Alchemy", "Alquimia" }, [164] = { "Blacksmithing", "Herrería" }, [333] = { "Enchanting", "Encantamiento" },
	[202] = { "Engineering", "Ingeniería" }, [182] = { "Herbalism", "Herboristería" }, [165] = { "Leatherworking", "Peletería" },
	[186] = { "Mining", "Minería" }, [393] = { "Skinning", "Desuello", "Desollar" }, [197] = { "Tailoring", "Sastrería" },
	[185] = { "Cooking", "Cocina" }, [129] = { "First Aid", "Primeros auxilios" }, [356] = { "Fishing", "Pesca" },
}
local profByName
local function ProfIDFromName(name)
	if type(name) ~= "string" then return nil end
	if not profByName then
		profByName = {}
		for id, list in pairs(PROF_NAMES) do for _, n in ipairs(list) do profByName[n:lower()] = id end end
		if C_SkillInfo and C_SkillInfo.GetSkillLineInfoByID then
			for id in pairs(PROF_NAMES) do
				local ok, info = pcall(C_SkillInfo.GetSkillLineInfoByID, id)
				local n = ok and type(info) == "table" and Plain(info.name)
				if type(n) == "string" and n ~= "" then profByName[n:lower()] = id end
			end
		end
	end
	return profByName[name:lower()]
end
H.ProfIDFromName = ProfIDFromName

local function ResolveProf(id, parent, name)
	id, parent, name = Plain(id), Plain(parent), Plain(name)
	if id and D.PROF_BY_ID[id] then return id end
	if parent and D.PROF_BY_ID[parent] then return parent end
	return ProfIDFromName(name)
end

function H.ReadMyProfessions()
	local out = {}
	local seen = {}
	local SI = C_SkillInfo
	-- lista de habilidades del personaje (la más confiable en este cliente)
	local num = (SI and SI.GetNumSkillLines and SI.GetNumSkillLines()) or (GetNumSkillLines and GetNumSkillLines()) or 0
	for i = 1, num do
		local id, rank, maxRank
		if SI and SI.GetSkillLineInfo then
			local ok, info = pcall(SI.GetSkillLineInfo, i)
			if ok and type(info) == "table" and not info.isHeader then
				id = ResolveProf(info.skillID, info.parentSkillLineID, info.name)
				rank, maxRank = Plain(info.rank), Plain(info.maxRank)
			end
		elseif GetSkillLineInfo then
			local ok, name, isHeader, _, skillRank, _, _, skillMax = pcall(GetSkillLineInfo, i)
			if ok and not Plain(isHeader) then
				id = ProfIDFromName(Plain(name))
				rank, maxRank = Plain(skillRank), Plain(skillMax)
			end
		end
		if id and not seen[id] and (rank or 0) > 0 then
			out[#out + 1] = { id = id, rank = rank, max = maxRank or 0 }
			seen[id] = true
		end
	end
	if #out > 0 then return out end
	if SI and SI.GetSkillLineInfoByID then
		for _, p in ipairs(D.PROFESSIONS) do
			local ok, info = pcall(SI.GetSkillLineInfoByID, p.id)
			if ok and type(info) == "table" and (Plain(info.rank) or 0) > 0 then
				out[#out + 1] = { id = p.id, rank = info.rank, max = Plain(info.maxRank) or 0 }
				seen[p.id] = true
			end
		end
	end
	if #out == 0 and SI and SI.GetNumSkillLines and SI.GetSkillLineInfo then
		for i = 1, SI.GetNumSkillLines() do
			local ok, info = pcall(SI.GetSkillLineInfo, i)
			if ok and type(info) == "table" and info.skillID and D.PROF_BY_ID[info.skillID] and not seen[info.skillID] then
				out[#out + 1] = { id = info.skillID, rank = info.rank or 0, max = info.maxRank or 0 }
				seen[info.skillID] = true
			end
		end
	end
	if #out == 0 and GetProfessions and GetProfessionInfo then
		local list = { GetProfessions() }
		for i = 1, 6 do
			local idx = list[i]
			if idx then
				local pname, _, rank, maxRank, _, _, skillLine = GetProfessionInfo(idx)
				local id = ResolveProf(skillLine, nil, pname)
				if id and not seen[id] then
					out[#out + 1] = { id = id, rank = rank or 0, max = maxRank or 0 }
					seen[id] = true
				end
			end
		end
	end
	return out
end

-------------------------------------------------------------------------------
-- Perfil propio: se guarda en la colección sincronizada "profiles".
-------------------------------------------------------------------------------
function H.MyProfile()
	local me = H.Me()
	if not me then return nil end
	local profiles = H.G().profiles
	local p = profiles[me]
	if not p then
		-- recuperar un perfil propio guardado con otro formato de nombre
		local short, class = H.Short(me), select(2, UnitClass("player"))
		for key, old in pairs(profiles) do
			if type(old) == "table" and not old.del and key ~= me and H.Short(key):gsub("%s", ""):lower() == short:gsub("%s", ""):lower()
				and (not old.class or old.class == class) and (not H.roster[key]) then
				p = old
				profiles[key] = nil
				break
			end
		end
		p = p or { ts = 0, class = class }
		profiles[me] = p
	end
	return p
end

-- Actualiza campos del perfil propio y lo difunde.
function H.UpdateMyProfile(changes, silent)
	local p = H.MyProfile()
	if not p then return end
	local changed = false
	for k, v in pairs(changes) do
		if p[k] ~= v then p[k] = v; changed = true end
	end
	if not changed and not silent then return end
	p.class = select(2, UnitClass("player"))
	p.level = UnitLevel("player")
	p.ts = H.Now()
	p.by = H.Me()
	if H.Sync then
		local ok, err = pcall(H.Sync.Publish, H.Sync, "profiles", H.Me(), p)
		if not ok then geterrorhandler()(err) end
	end
	H:Fire("GH_DATA_CHANGED", "profiles", H.Me())
end

local function ProfSignature(list)
	local t = {}
	for _, pr in ipairs(list) do t[#t + 1] = pr.id .. ":" .. pr.rank end
	return table.concat(t, ",")
end

-- Al iniciar y cuando sube una habilidad, refresca las profesiones del perfil.
local RefreshProfs = H.Debounce(5, function()
	if not IsInGuild() then return end
	local list = H.ReadMyProfessions()
	local p = H.MyProfile()
	if not p then return end
	-- si el cliente no informa profesiones, conservar lo leído desde sus ventanas
	if #list == 0 then list = p.profs or {} end
	if ProfSignature(list) ~= ProfSignature(p.profs or {}) or p.level ~= UnitLevel("player") then
		p.profs = list
		H.UpdateMyProfile({}, true)
	end
end)
H:On("SKILL_LINES_CHANGED", RefreshProfs)
H:On("TRADE_SKILL_SHOW", RefreshProfs)
H:On("CHAT_MSG_SKILL", RefreshProfs)
H.RefreshProfessions = RefreshProfs
H:On("PLAYER_LEVEL_UP", RefreshProfs)

H:On("GH_READY", function()
	H.RequestRoster()
	RefreshProfs()
end)

-- Refresco periódico liviano de la lista (sólo si estamos en gremio).
H.Ticker(90, function()
	if not IsInGuild() or InCombatLockdown() then return end
	local _, itype = IsInInstance()
	if itype == "raid" then return end   -- en banda alcanza con los avisos del juego
	H.RequestRoster()
end)

-------------------------------------------------------------------------------
-- Consultas usadas por la interfaz
-------------------------------------------------------------------------------
-- Rol efectivo de un jugador: spec principal declarada o rol por defecto de su clase.
function H.RoleOf(name, class)
	local p = H.G().profiles[name]
	class = class or (p and p.class) or (H.roster[name] and H.roster[name].class)
	local key = p and p.main
	if not key and H.SpecOf then key = H.SpecOf(name, class) end
	local spec = key and D.Spec(class, key)
	return spec and spec.role or (class and D.DEFAULT_ROLE[class]) or "MELEE", spec
end

function H.ClassCounts(onlyMax, onlyOnline)
	local counts, total = {}, 0
	local maxLevel = 60
	for _, r in pairs(H.roster) do
		if r.class and (not onlyMax or r.level >= maxLevel) and (not onlyOnline or r.online) then
			counts[r.class] = (counts[r.class] or 0) + 1
			total = total + 1
		end
	end
	return counts, total
end
