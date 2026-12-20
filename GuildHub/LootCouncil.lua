-- GuildHub :: consejo de botín
--
-- El que reparte (líder, asistente o maestro despojador) arma una sesión con los objetos
-- que cayeron. Cada miembro de la banda con GuildHub ve los objetos y elige una respuesta
-- (Principal, Secundaria...). Quien reservó un objeto en la lista de reservas activa
-- responde solo «Reservado» (o «Reservado (2)» si lo reservó dos veces), sin que se le
-- pregunte. El consejo ve las respuestas, el equipo de cada uno, una tirada y vota; el que
-- reparte entrega el objeto (maestro despojador o comercio) y queda en el historial.
--
-- Modos:
--   council   : todo lo decide el consejo.
--   sr        : todo por reservas (el que más reservas tiene; empate: tirada).
--   srcouncil : por reservas, salvo los tipos de objeto elegidos, que van al consejo.
local _, H = ...
local L = H.L
local Plain = H.Plain
local Comm = H.Comm
local LC = {}
H.Council = LC

-------------------------------------------------------------------------------
-- Opciones (del que reparte; se mandan con cada sesión)
-------------------------------------------------------------------------------
local DEFAULTS = {
	mode = "srcouncil",
	types = { weapon = true, trinket = true, set = true, jewelry = false, offhand = false, relic = false, recipe = false },
	items = "",             -- objetos que siempre van al consejo (uno por línea: número, nombre o enlace)
	minRank = 1,            -- rangos del gremio 0..minRank forman el consejo (si están en la banda)
	names = "",             -- otros miembros del consejo (separados por comas)
	leaders = true,         -- el líder y los asistentes también votan
	buttons = {
		{ t = "Principal (MS)", a = "ms", c = "40ff40" },
		{ t = "Secundaria (OS)", a = "os", c = "ffd100" },
		{ t = "Mejora menor", a = "ms", c = "66c2ff" },
		{ t = "Transfiguración", a = "os", c = "c080ff" },
		{ t = "Otro", a = "os", c = "bbbbbb" },
		{ t = "Otro 2", a = "os", c = "bbbbbb" },
	},
	numButtons = 4,
	timeout = 90,
	quality = 4,
	autoAdd = true,         -- al abrir un cadáver como maestro despojador, preparar la sesión
	autoStart = false,      -- ...y empezarla sola
	selfVote = false,
	multiVote = true,
	anon = false,
	hideVotes = false,      -- los que no son del consejo no ven los votos
	announce = true,
	announceText = "%s gana %s (%s)",
	autoTrade = true,
	note = false,           -- pedir nota obligatoria
	autoPass = true,        -- (personal) pasar sola en armaduras que tu clase no puede usar
	announceSR = true,      -- al lotear, anunciar en la banda el botín y quién reservó cada objeto (sólo avisa)
}

local function Fill(t, d)
	for k, v in pairs(d) do
		if t[k] == nil then
			t[k] = type(v) == "table" and H.CopyTable(v) or v
		elseif type(v) == "table" and type(t[k]) == "table" and k ~= "buttons" then
			Fill(t[k], v)
		end
	end
end

function LC.Cfg()
	H.db.council = H.db.council or {}
	local c = H.db.council
	if not c.buttons then
		c.buttons = {}
		for i, b in ipairs(DEFAULTS.buttons) do c.buttons[i] = { t = L(b.t), a = b.a, c = b.c } end
	end
	if c.announceText == nil then c.announceText = L(DEFAULTS.announceText) end
	Fill(c, DEFAULTS)
	for i = #c.buttons + 1, #DEFAULTS.buttons do
		local b = DEFAULTS.buttons[i]
		c.buttons[i] = { t = L(b.t), a = b.a, c = b.c }
	end
	return c
end

-- Modo de reparto del grupo: método, índice en el grupo y en la banda del maestro despojador.
local function LootMethod()
	if C_PartyInfo and C_PartyInfo.GetLootMethod then
		local ok, m, p, r = pcall(C_PartyInfo.GetLootMethod)
		if ok then return m, p, r end
	end
	if GetLootMethod then
		local ok, m, p, r = pcall(GetLootMethod)
		if ok then return m, p, r end
	end
end
local function IsMasterMethod(m)
	return m == "master" or (Enum and Enum.LootMethod and m ~= nil and m == Enum.LootMethod.Masterlooter)
end
-- ¿Quién es el maestro despojador? (nombre o nil)
local function MasterLooter()
	local m, p, r = LootMethod()
	if not IsMasterMethod(m) then return nil end
	if IsInRaid() and r then
		local n = GetRaidRosterInfo(r)
		return Plain(n) and H.FullName(Plain(n)) or nil
	end
	if p == 0 then return H.Me() end
	return p and H.UnitFullName("party" .. p) or nil
end
LC.MasterLooter = MasterLooter
LC.DEFAULTS = DEFAULTS

-------------------------------------------------------------------------------
-- Respuestas
-------------------------------------------------------------------------------
-- Clave -> { texto, color, prioridad (menor = primero), asignación para el historial }
local FIXED = {
	r2      = { "Reservado (2)", "ff80ff", 1, "ms" },
	r1      = { "Reservado", "ff80ff", 2, "ms" },
	rm      = { "Reservado (manual)", "ffa0ff", 3, "ms" },
	pass    = { "Pasar", "888888", 90 },
	auto    = { "Pasó sola (no la puede usar)", "777777", 91 },
	timeout = { "Sin respuesta (tiempo)", "aa6666", 95 },
	wait    = { "Esperando...", "999999", 96 },
	none    = { "Sin GuildHub", "666666", 97 },
}
LC.FIXED = FIXED

-- Datos de una respuesta dentro de una sesión (los botones los define el que reparte).
function LC.Resp(s, key)
	local f = FIXED[key]
	if f then return L(f[1]), f[2], f[3], f[4] end
	local i = tonumber(type(key) == "string" and key:match("^b(%d)$"))
	local b = i and s and s.buttons and s.buttons[i]
	if b then return b.t, b.c or "ffffff", 10 + i, b.a end
	return tostring(key), "ffffff", 99
end

-------------------------------------------------------------------------------
-- Utilidades
-------------------------------------------------------------------------------
local function ItemID(link) return link and tonumber(link:match("item:(%d+)")) end
LC.ItemID = ItemID

local function Key(name) return name and H.Short(name):lower() or "" end

-- Miembros del grupo: { {n = nombre, c = clase}, ... } (con uno mismo si está solo)
local function GroupMembers()
	local out = {}
	if IsInRaid() then
		for i = 1, GetNumGroupMembers() do
			local name, _, _, _, _, class = GetRaidRosterInfo(i)
			name = Plain(name)
			if name then out[#out + 1] = { n = H.FullName(name), c = Plain(class) } end
		end
	elseif IsInGroup() then
		out[1] = { n = H.Me(), c = select(2, UnitClass("player")) }
		for i = 1, GetNumSubgroupMembers() do
			local n = H.UnitFullName("party" .. i)
			if n then out[#out + 1] = { n = n, c = Plain(select(2, UnitClass("party" .. i))) } end
		end
	else
		out[1] = { n = H.Me(), c = select(2, UnitClass("player")) }
	end
	return out
end
LC.GroupMembers = GroupMembers

-- ¿Puede repartir? Líder, asistente o maestro despojador (o solo, para probar).
function LC.CanLead(name)
	name = name or H.Me()
	if not IsInGroup() then return name == H.Me() end
	if IsInRaid() then
		for i = 1, GetNumGroupMembers() do
			local n, rank = GetRaidRosterInfo(i)
			if Plain(n) and H.FullName(Plain(n)) == name then
				if (Plain(rank) or 0) > 0 then return true end
				return MasterLooter() == name
			end
		end
		return false
	end
	if name == H.Me() then return UnitIsGroupLeader("player") and true or false end
	for i = 1, GetNumSubgroupMembers() do
		if H.UnitFullName("party" .. i) == name then return UnitIsGroupLeader("party" .. i) and true or false end
	end
	return false
end

-- Nombre de la lista de reservas -> miembro del grupo ("Alden" o "alden driftbane").
local function MatchMember(entry, members)
	entry = H.Trim(entry or ""):lower()
	if entry == "" then return nil end
	local hit
	for _, m in ipairs(members) do
		local k = Key(m.n)
		if k == entry then return m.n end
		if k:sub(1, #entry + 1) == entry .. " " then
			if hit then return nil end   -- ambiguo
			hit = m.n
		end
	end
	return hit
end

-- Reservas del objeto entre los miembros: { [nombre] = cantidad }
local function Reservations(id, members)
	local list, entries = H.SR and H.SR.Active()
	if not list or not id then return nil end
	local name = H.Char and H.Char.ItemName and H.Char.ItemName(id)
	name = name and name:lower()
	local out
	for _, e in ipairs(entries) do
		if (e.id and e.id == id) or (name and e.n and e.n == name) then
			local who = MatchMember(e.p, members)
			if who then
				out = out or {}
				out[who] = (out[who] or 0) + 1
			end
		end
	end
	return out
end
LC.Reservations = Reservations

-- Especialización y nota con las que un candidato reservó el objeto (de la planilla importada).
function LC.ReserveInfo(id, cand)
	local list, entries = H.SR and H.SR.Active()
	if not list or not id or not cand or not H.SR.Info then return nil end
	local name = H.Char and H.Char.ItemName and H.Char.ItemName(id)
	name = name and name:lower()
	local one = { { n = cand } }
	for _, e in ipairs(entries) do
		if ((e.id and e.id == id) or (name and e.n and e.n == name)) and MatchMember(e.p, one) then
			local _, spec, note = H.SR.Info(list, e.p, e.id or e.n)
			if spec or note then return spec, note end
		end
	end
end

-------------------------------------------------------------------------------
-- ¿El objeto va al consejo? (según el modo y los tipos elegidos)
-------------------------------------------------------------------------------
local WEAPON_LOC = { INVTYPE_WEAPON = true, INVTYPE_2HWEAPON = true, INVTYPE_WEAPONMAINHAND = true, INVTYPE_WEAPONOFFHAND = true,
	INVTYPE_RANGED = true, INVTYPE_RANGEDRIGHT = true, INVTYPE_THROWN = true }
local JEWEL_LOC = { INVTYPE_NECK = true, INVTYPE_FINGER = true }
local OFFHAND_LOC = { INVTYPE_SHIELD = true, INVTYPE_HOLDABLE = true }

local function CustomList(text)
	local ids, names = {}, {}
	for line in (text or ""):gmatch("[^\r\n,;]+") do
		line = H.Trim(line)
		local id = tonumber(line:match("item:(%d+)") or line:match("^(%d+)$"))
		if id then ids[id] = true
		elseif line ~= "" then names[(line:match("%[(.-)%]") or line):lower()] = true end
	end
	return ids, names
end

function LC.IsCouncilItem(link, cfg)
	cfg = cfg or LC.Cfg()
	if cfg.mode == "council" then return true end
	if cfg.mode == "sr" then return false end
	local id = ItemID(link)
	local ids, names = CustomList(cfg.items)
	local name, _, quality, _, _, _, _, _, loc, _, _, classID, _, _, _, setID = C_Item.GetItemInfo(link)
	name, loc, classID, setID = Plain(name), Plain(loc), Plain(classID), Plain(setID)
	if (id and ids[id]) or (name and names[name:lower()]) then return true end
	local t = cfg.types
	if t.weapon and loc and WEAPON_LOC[loc] then return true end
	if t.trinket and loc == "INVTYPE_TRINKET" then return true end
	if t.jewelry and loc and JEWEL_LOC[loc] then return true end
	if t.offhand and loc and OFFHAND_LOC[loc] then return true end
	if t.relic and loc == "INVTYPE_RELIC" then return true end
	if t.recipe and classID == 9 then return true end
	if t.set then
		if setID and setID > 0 then return true end
		-- fichas de conjunto: objetos épicos que no se equipan (cabezas, fragmentos, insignias)
		local q = Plain(quality) or 0
		if q >= 4 and (not loc or loc == "" or loc == "INVTYPE_NON_EQUIP_IGNORE") and (classID == 12 or classID == 15) then return true end
	end
	return false
end

-------------------------------------------------------------------------------
-- Equipo propio para comparar
-------------------------------------------------------------------------------
local SLOTS = {
	INVTYPE_HEAD = { 1 }, INVTYPE_NECK = { 2 }, INVTYPE_SHOULDER = { 3 }, INVTYPE_BODY = { 4 },
	INVTYPE_CHEST = { 5 }, INVTYPE_ROBE = { 5 }, INVTYPE_WAIST = { 6 }, INVTYPE_LEGS = { 7 },
	INVTYPE_FEET = { 8 }, INVTYPE_WRIST = { 9 }, INVTYPE_HAND = { 10 }, INVTYPE_FINGER = { 11, 12 },
	INVTYPE_TRINKET = { 13, 14 }, INVTYPE_CLOAK = { 15 }, INVTYPE_WEAPON = { 16, 17 },
	INVTYPE_SHIELD = { 17 }, INVTYPE_2HWEAPON = { 16 }, INVTYPE_WEAPONMAINHAND = { 16 },
	INVTYPE_WEAPONOFFHAND = { 17 }, INVTYPE_HOLDABLE = { 17 }, INVTYPE_RANGED = { 18 },
	INVTYPE_RANGEDRIGHT = { 18 }, INVTYPE_THROWN = { 18 }, INVTYPE_RELIC = { 18 },
}
LC.SLOTS = SLOTS

local function ItemLevel(link)
	if C_Item.GetDetailedItemLevelInfo then
		local ok, il = pcall(C_Item.GetDetailedItemLevelInfo, link)
		if ok and Plain(il) then return math.floor(Plain(il) + 0.5) end
	end
	local _, _, _, il = C_Item.GetItemInfo(link)
	return Plain(il)
end
LC.ItemLevel = ItemLevel

-- { {id, nivel}, ... } de lo que uno tiene puesto en el lugar del objeto
local function MyGear(link)
	local loc = select(9, C_Item.GetItemInfo(link))
	loc = Plain(loc)
	local out = {}
	for _, slot in ipairs(loc and SLOTS[loc] or {}) do
		local l = GetInventoryItemLink("player", slot)
		l = Plain(l)
		if l then out[#out + 1] = { ItemID(l), ItemLevel(l) or 0 } end
	end
	return out
end

-- Armaduras que la clase no puede usar (para pasar sola)
local ARMOR_OK = {
	[1] = true,   -- tela: todos
	[2] = { WARRIOR = true, PALADIN = true, HUNTER = true, ROGUE = true, SHAMAN = true, DRUID = true, DEATHKNIGHT = true },
	[3] = { WARRIOR = true, PALADIN = true, HUNTER = true, SHAMAN = true, DEATHKNIGHT = true },
	[4] = { WARRIOR = true, PALADIN = true, DEATHKNIGHT = true },
}
local function CannotUse(link)
	local _, _, _, _, _, _, _, _, loc, _, _, classID, subID = C_Item.GetItemInfo(link)
	classID, subID, loc = Plain(classID), Plain(subID), Plain(loc)
	if classID ~= 4 or loc == "INVTYPE_CLOAK" then return false end
	local ok = ARMOR_OK[subID]
	if ok == nil or ok == true then return false end
	local _, class = UnitClass("player")
	return not ok[class]
end

-------------------------------------------------------------------------------
-- Estado de la sesión (igual en todos los clientes)
-------------------------------------------------------------------------------
LC.session = nil      -- sesión en curso
LC.pending = {}       -- objetos que el que reparte va juntando: { {l = enlace, slot = n} }
LC.trades = {}        -- [nombre] = { enlaces que hay que comerciarle }
local myAnswers = {}  -- [índice] = clave (para no re-preguntar)

local function Changed() H:Fire("GH_COUNCIL") end

local function Channel()
	if IsInRaid() then return "RAID" elseif IsInGroup() then return "PARTY" end
end

local handlers = {}
-- Aplica el mensaje acá y lo manda al grupo (los mensajes propios no vuelven).
local function Emit(kind, data)
	local fn = handlers[kind]
	if fn then fn(H.Me(), data) end
	local ch = Channel()
	if ch then Comm:Send(kind, data, ch, nil, "HIGH") end
end

function LC.IsCouncil(name, s)
	s = s or LC.session
	if not s then return false end
	return s.council[Key(name or H.Me())] == true
end

function LC.IsML(name, s)
	s = s or LC.session
	return s ~= nil and Key(s.ml) == Key(name or H.Me())
end

-- Consejo: rango del gremio, nombres de la lista, líder y asistentes, y el que reparte.
local function CouncilList(cfg, members)
	local set = { [Key(H.Me())] = true }
	local extra = {}
	for n in (cfg.names or ""):gmatch("[^,;\r\n]+") do n = H.Trim(n):lower(); if n ~= "" then extra[n] = true end end
	for i, m in ipairs(members) do
		local k = Key(m.n)
		local r = H.roster and H.roster[m.n]
		if r and r.rank and r.rank <= (cfg.minRank or 1) then set[k] = true end
		if extra[k] or extra[(k:match("^(%S+)") or "")] then set[k] = true end
		if cfg.leaders and IsInRaid() then
			local _, rank = GetRaidRosterInfo(i)
			if (Plain(rank) or 0) > 0 then set[k] = true end
		end
	end
	return set
end

-------------------------------------------------------------------------------
-- Objetos para la sesión (el que reparte)
-------------------------------------------------------------------------------
function LC.AddPending(link, slot)
	link = Plain(link)
	if not link or not ItemID(link) then return false end
	for _, p in ipairs(LC.pending) do
		if p.slot and slot and p.slot == slot and p.l == link then return false end
	end
	LC.pending[#LC.pending + 1] = { l = link, slot = slot }
	Changed()
	return true
end

function LC.RemovePending(i) table.remove(LC.pending, i); Changed() end
function LC.ClearPending() wipe(LC.pending); Changed() end

-- Arranca la sesión con los objetos juntados.
function LC.Start()
	if #LC.pending == 0 then H.Print(L("No hay objetos para la sesión: agregalos desde tus bolsas, arrastrándolos o abriendo el cadáver.")) return end
	if not LC.CanLead() then H.Print(L("Sólo el líder, un asistente o el maestro despojador puede empezar una sesión.")) return end
	if LC.session and not LC.session.over then H.Print(L("Ya hay una sesión en curso: terminala primero.")) return end
	local cfg = LC.Cfg()
	local members = GroupMembers()
	local council = CouncilList(cfg, members)
	local cl = {}
	for k in pairs(council) do cl[#cl + 1] = k end
	local buttons = {}
	for i = 1, math.max(1, math.min(6, cfg.numButtons or 4)) do
		local b = cfg.buttons[i]
		buttons[i] = { t = b.t, a = b.a, c = b.c }
	end
	local items = {}
	for _, p in ipairs(LC.pending) do
		local id = ItemID(p.l)
		local rolls = {}
		for j = 1, #members do rolls[j] = math.random(1, 100) end
		items[#items + 1] = { l = p.l, c = LC.IsCouncilItem(p.l, cfg) or nil, sr = Reservations(id, members), rl = rolls, slot = p.slot }
	end
	local data = {
		sid = H.NewID(), ml = H.Me(), mode = cfg.mode, b = buttons, cl = cl, m = members, it = items, at = H.Now(),
		o = { anon = cfg.anon or nil, sv = cfg.selfVote or nil, mv = cfg.multiVote or nil, hv = cfg.hideVotes or nil,
			to = cfg.timeout, note = cfg.note or nil },
	}
	wipe(LC.pending)
	Emit("LC_START", data)
end

-------------------------------------------------------------------------------
-- Mensajes
-------------------------------------------------------------------------------
local function Valid(s, sid) return s and s.sid == sid and not s.over end

handlers.LC_START = function(sender, d)
	if type(d) ~= "table" or type(d.it) ~= "table" or type(d.m) ~= "table" then return end
	if sender ~= H.Me() and not LC.CanLead(sender) then return end
	local s = {
		sid = d.sid, ml = sender, mode = d.mode, buttons = type(d.b) == "table" and d.b or {}, council = {},
		opts = type(d.o) == "table" and d.o or {}, at = d.at, items = {}, members = {},
	}
	for _, k in ipairs(type(d.cl) == "table" and d.cl or {}) do s.council[k] = true end
	for j, m in ipairs(d.m) do s.members[j] = { n = m.n, c = m.c } end
	for i, it in ipairs(d.it) do
		local item = { l = it.l, id = ItemID(it.l), council = it.c and true or false, sr = type(it.sr) == "table" and it.sr or {}, slot = it.slot, cands = {} }
		for j, m in ipairs(s.members) do
			local count = item.sr[m.n]
			item.cands[m.n] = {
				n = m.n, c = m.c, roll = type(it.rl) == "table" and tonumber(it.rl[j]) or 0,
				r = count and (count >= 2 and "r2" or "r1") or "wait", votes = {}, vc = 0,
			}
		end
		s.items[i] = item
	end
	s.raw = d
	LC.session = s
	wipe(myAnswers)
	local saved = H.db and H.db.councilLive
	if saved and saved.sid == s.sid and type(saved.answers) == "table" then
		for i, k in pairs(saved.answers) do myAnswers[tonumber(i) or i] = k end
	end
	Changed()
	-- quien no es candidato (no está en la lista) sólo mira
	local me = s.items[1] and s.items[1].cands[H.Me()]
	if not me then return end
	local cfg = LC.Cfg()
	for i, item in ipairs(s.items) do
		local mine = item.cands[H.Me()]
		if myAnswers[i] then
			-- ya respondido antes de recargar
		elseif mine.r == "r1" or mine.r == "r2" then
			-- reservado: se responde solo, sin preguntar
			myAnswers[i] = mine.r
			LC.Respond(i, mine.r, nil, true)
		elseif cfg.autoPass and CannotUse(item.l) then
			myAnswers[i] = "auto"
			LC.Respond(i, "auto", nil, true)
		end
	end
	if H.CouncilUI then H.CouncilUI.OnStart(s) end
end

handlers.LC_RESP = function(sender, d)
	local s = LC.session
	if type(d) ~= "table" or not Valid(s, d.sid) then return end
	local item = s.items[tonumber(d.i) or 0]
	local c = item and item.cands[sender]
	if not c or item.award then return end
	c.r = type(d.r) == "string" and d.r or "pass"
	c.note = type(d.n) == "string" and d.n:sub(1, 120) or nil
	c.gear = type(d.g) == "table" and d.g or nil
	Changed()
end

handlers.LC_VOTE = function(sender, d)
	local s = LC.session
	if type(d) ~= "table" or not Valid(s, d.sid) or not LC.IsCouncil(sender, s) then return end
	local item = s.items[tonumber(d.i) or 0]
	local c = item and type(d.c) == "string" and item.cands[d.c]
	if not c or item.award then return end
	if not s.opts.mv and d.on then
		for _, other in pairs(item.cands) do
			if other.votes[sender] then other.votes[sender] = nil; other.vc = other.vc - 1 end
		end
	end
	local had = c.votes[sender] and true or false
	if d.on and not had then c.votes[sender] = true; c.vc = c.vc + 1
	elseif not d.on and had then c.votes[sender] = nil; c.vc = c.vc - 1 end
	Changed()
end

handlers.LC_AWARD = function(sender, d)
	local s = LC.session
	if type(d) ~= "table" or not Valid(s, d.sid) or not LC.IsML(sender, s) then return end
	local item = s.items[tonumber(d.i) or 0]
	if not item then return end
	item.award = { w = d.w, why = d.why, r = d.r }
	Changed()
	if d.w == H.Me() then H.Print(L("Te entregaron %s."), item.l) end
end

-- Tiradas nuevas de un objeto (desempate), iguales para todos.
handlers.LC_ROLL = function(sender, d)
	local s = LC.session
	if type(d) ~= "table" or not Valid(s, d.sid) or not LC.IsML(sender, s) or type(d.rl) ~= "table" then return end
	local item = s.items[tonumber(d.i) or 0]
	if not item then return end
	for n, v in pairs(d.rl) do
		local c = item.cands[n]
		if c then c.roll = tonumber(v) or c.roll end
	end
	Changed()
end

handlers.LC_END = function(sender, d)
	local s = LC.session
	if type(d) ~= "table" or not s or s.sid ~= d.sid or not LC.IsML(sender, s) then return end
	s.over = true
	Changed()
	if H.CouncilUI then H.CouncilUI.OnEnd(s) end
end

-- Foto de lo respondido, votado y entregado (para quien recargó y para guardar).
local function Snapshot(s)
	local snap = { sid = s.sid, it = {} }
	for i, item in ipairs(s.items) do
		local cands = {}
		for n, c in pairs(item.cands) do
			local votes = {}
			for v in pairs(c.votes) do votes[#votes + 1] = v end
			cands[n] = { r = c.r, n = c.note, g = c.gear, v = votes, roll = c.roll }
		end
		snap.it[i] = { cands = cands, aw = item.award }
	end
	return snap
end

-- Alguien recargó o entró tarde: el que reparte le manda la sesión y lo respondido.
handlers.LC_ASK = function(sender)
	local s = LC.session
	if not s or s.over or not LC.IsML(nil, s) then return end
	local ch = Channel()
	if ch then Comm:Send("LC_STATE", { start = s.raw, snap = Snapshot(s), to = sender }, ch, nil, "LOW") end
end

local ApplySnap
handlers.LC_STATE = function(sender, d)
	if type(d) ~= "table" or d.to ~= H.Me() or type(d.start) ~= "table" then return end
	if LC.session and not LC.session.over then return end
	handlers.LC_START(sender, d.start)
	ApplySnap(LC.session, d.snap)
end

ApplySnap = function(s, snap)
	local d = { snap = snap }
	if not s or type(d.snap) ~= "table" or type(d.snap.it) ~= "table" then return end
	for i, sn in pairs(d.snap.it) do
		local item = s.items[tonumber(i) or 0]
		if item and type(sn) == "table" then
			item.award = type(sn.aw) == "table" and sn.aw or nil
			for n, c in pairs(type(sn.cands) == "table" and sn.cands or {}) do
				local cur = item.cands[n]
				if cur and type(c) == "table" then
					cur.r, cur.note, cur.gear = c.r or cur.r, c.n, c.g
					if tonumber(c.roll) then cur.roll = tonumber(c.roll) end
					cur.votes, cur.vc = {}, 0
					for _, v in ipairs(type(c.v) == "table" and c.v or {}) do cur.votes[v] = true; cur.vc = cur.vc + 1 end
				end
			end
		end
	end
	Changed()
end

for kind, fn in pairs(handlers) do
	Comm:Register(kind, function(sender, data) fn(sender, data) end)
end

-------------------------------------------------------------------------------
-- Acciones
-------------------------------------------------------------------------------
function LC.Respond(i, key, note, auto)
	local s = LC.session
	if not s or s.over then return end
	local item = s.items[i]
	if not item or item.award then return end
	local cfg = LC.Cfg()
	if not auto and s.opts.note and key ~= "pass" and (not note or H.Trim(note) == "") then
		H.Print(L("El que reparte pide una nota con cada respuesta."))
		return false
	end
	myAnswers[i] = key
	Emit("LC_RESP", { sid = s.sid, i = i, r = key, n = note and H.Trim(note) ~= "" and note or nil, g = MyGear(item.l) })
	return true
end

function LC.MyAnswer(i) return myAnswers[i] end

function LC.Vote(i, cand, on)
	local s = LC.session
	if not s or s.over or not LC.IsCouncil(nil, s) then return end
	if not s.opts.sv and Key(cand) == Key(H.Me()) and on then H.Print(L("En esta sesión no se puede votar por uno mismo.")) return end
	Emit("LC_VOTE", { sid = s.sid, i = i, c = cand, on = on and true or false })
end

-- Tirada de nuevo para un objeto (empates), por el que reparte.
function LC.Reroll(i)
	local s = LC.session
	if not s or not LC.IsML(nil, s) then return end
	local item = s.items[i]
	if not item or item.award then return end
	local rl = {}
	for n in pairs(item.cands) do rl[n] = math.random(1, 100) end
	Emit("LC_ROLL", { sid = s.sid, i = i, rl = rl })
end

-- Candidatos ordenados: respuesta, votos, tirada.
function LC.Sorted(item, s)
	s = s or LC.session
	local list = {}
	for _, c in pairs(item.cands) do list[#list + 1] = c end
	table.sort(list, function(a, b)
		local _, _, pa = LC.Resp(s, a.r)
		local _, _, pb = LC.Resp(s, b.r)
		if pa ~= pb then return pa < pb end
		if a.vc ~= b.vc then return a.vc > b.vc end
		if (a.roll or 0) ~= (b.roll or 0) then return (a.roll or 0) > (b.roll or 0) end
		return a.n < b.n
	end)
	return list
end

-- Ganador por reservas: más reservas; empate por tirada (devuelve también si hubo empate de reservas).
function LC.SRWinner(item)
	local best, bestN, tie
	for _, c in pairs(item.cands) do
		local n = (c.r == "r2" and 2) or ((c.r == "r1" or c.r == "rm") and 1) or 0
		if n > 0 then
			if not best or n > bestN or (n == bestN and (c.roll or 0) > (best.roll or 0)) then
				tie = best ~= nil and n == bestN
				best, bestN = c, n
			elseif n == bestN then
				tie = true
			end
		end
	end
	return best and best.n or nil, tie
end

-- Sugerencia para el que reparte.
function LC.Suggest(item)
	if not item.council then
		local w = LC.SRWinner(item)
		if w then return w end
	end
	local list = LC.Sorted(item)
	local top = list[1]
	if not top then return nil end
	local _, _, p = LC.Resp(LC.session, top.r)
	if p >= 90 then return nil end
	return top.n
end

-------------------------------------------------------------------------------
-- Entrega
-------------------------------------------------------------------------------
local function MasterLootGive(link, slot, winner)
	if not slot or not GiveMasterLoot or not GetMasterLootCandidate then return false end
	local okN, n = pcall(GetNumLootItems)
	if not okN or not n or slot > n then return false end
	if Plain(GetLootSlotLink(slot)) ~= link then return false end
	for ci = 1, 40 do
		local ok, cand = pcall(GetMasterLootCandidate, slot, ci)
		cand = ok and Plain(cand)
		if cand and Key(H.FullName(cand)) == Key(winner) then
			return pcall(GiveMasterLoot, slot, ci)
		end
	end
	return false
end

-- reason: nil (por la respuesta del candidato) o un texto ("Desencantar", "Banco"...) con su
-- asignación para el historial (assign: "de", "bank"...)
function LC.Award(i, winner, reason, assign)
	local s = LC.session
	if not s or s.over or not LC.IsML(nil, s) then return end
	local item = s.items[i]
	if not item or item.award or not winner then return end
	local c = item.cands[winner]
	local rText, _, _, rAssign = LC.Resp(s, c and c.r or "pass")
	if not reason then assign = rAssign end
	local why = reason or rText
	Emit("LC_AWARD", { sid = s.sid, i = i, w = winner, why = why, r = c and c.r or nil })
	-- entregar: maestro despojador si el cadáver sigue abierto, si no comercio
	local given = MasterLootGive(item.l, item.slot, winner)
	if not given and Key(winner) ~= Key(H.Me()) then
		LC.trades[winner] = LC.trades[winner] or {}
		table.insert(LC.trades[winner], item.l)
		H.Print(L("Comerciale %s a %s (se pone solo en la ventana de comercio)."), item.l, H.Short(winner))
	end
	-- historial de botín
	if H.Loot and H.Loot.RecordAward then
		H.Loot.RecordAward(item.l, winner, c and c.c, assign, why)
	end
	local cfg = LC.Cfg()
	if cfg.announce and Channel() then
		local ok, msg = pcall(string.format, cfg.announceText or DEFAULTS.announceText, H.Short(winner), item.l, why)
		if ok then H.SendChat(msg, IsInRaid() and "RAID" or "PARTY") end
	end
	if s.items and LC.AllAwarded() then H.Print(L("Se entregaron todos los objetos de la sesión.")) end
end

function LC.AllAwarded()
	local s = LC.session
	if not s then return false end
	for _, it in ipairs(s.items) do if not it.award then return false end end
	return true
end

function LC.End()
	local s = LC.session
	if not s or s.over or not LC.IsML(nil, s) then return end
	Emit("LC_END", { sid = s.sid })
end

-- Prueba: una sesión sólo para uno mismo, con objetos de las bolsas o de ejemplo.
function LC.Test()
	if IsInGroup() then H.Print(L("La prueba es para hacerla solo, fuera de grupo.")) return end
	if #LC.pending == 0 then
		for _, id in ipairs({ 19019, 17076, 18814, 19137, 16921 }) do
			local _, link = C_Item.GetItemInfo(id)
			if not link and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
			LC.AddPending(link or ("|cffa335ee|Hitem:" .. id .. "::::::::60:::::|h[" .. id .. "]|h|r"))
		end
	end
	LC.Start()
end

-------------------------------------------------------------------------------
-- Eventos
-------------------------------------------------------------------------------
-- Cadáver abierto por el maestro despojador: juntar los objetos de la calidad elegida.
H:On("LOOT_READY", function()
	local cfg = LC.Cfg()
	if not cfg.autoAdd or not IsInGroup() then return end
	if MasterLooter() ~= H.Me() then return end
	local n = GetNumLootItems() or 0
	local added = 0
	for slot = 1, n do
		local link = Plain(GetLootSlotLink(slot))
		local _, _, _, _, quality, locked = GetLootSlotInfo(slot)
		quality = Plain(quality)
		if link and quality and quality >= (cfg.quality or 4) and not Plain(locked) and ItemID(link) then
			-- ya está en la sesión en curso (se volvió a abrir el cadáver)
			local inSession = false
			local s = LC.session
			if s and not s.over then
				for _, it in ipairs(s.items) do if it.slot == slot and it.l == link then inSession = true end end
			end
			if not inSession and LC.AddPending(link, slot) then added = added + 1 end
		end
	end
	if added == 0 then return end
	if cfg.autoStart and not (LC.session and not LC.session.over) then LC.Start()
	elseif H.CouncilUI then H.CouncilUI.ShowSession() end
end)

-- Comercio con un ganador: poner sus objetos en la ventana.
H:On("TRADE_SHOW", function()
	local who = H.UnitFullName("npc")
	if not who then return end
	local list
	for n, l in pairs(LC.trades) do if Key(n) == Key(who) then list = l; who = n end end
	if not list or #list == 0 or not LC.Cfg().autoTrade then return end
	C_Timer.After(0.3, function()
		local C = C_Container
		local slotIdx = 1
		for idx = #list, 1, -1 do
			local link = list[idx]
			local id = ItemID(link)
			local placed = false
			for bag = 0, 4 do
				for bslot = 1, (C.GetContainerNumSlots(bag) or 0) do
					local l = Plain(C.GetContainerItemLink(bag, bslot))
					if not placed and l and ItemID(l) == id then
						ClearCursor()
						C.PickupContainerItem(bag, bslot)
						ClickTradeButton(slotIdx)
						slotIdx = slotIdx + 1
						placed = true
					end
				end
			end
			if placed then table.remove(list, idx) end
			if slotIdx > 6 then break end
		end
		if #list == 0 then LC.trades[who] = nil end
	end)
end)

local announced = {}
H:On("GROUP_LEFT", function()
	if LC.session then LC.session.over = true; Changed() end
	wipe(announced)
	if H.db then H.db.councilLive = nil end
end)

-- Anuncio del botín al lotear: el maestro despojador (o el líder si no hay) dice en la banda
-- qué soltó cada cadáver y quién reservó cada objeto. Una sola vez por cadáver, aunque se
-- vuelva a abrir o se recargue. Sólo avisa: entregar es siempre con un clic.
H:On("LOOT_READY", function()
	local cfg = LC.Cfg()
	if not cfg.announceSR or not IsInGroup() then return end
	local ml = MasterLooter()
	if ml then
		if ml ~= H.Me() then return end
	elseif not UnitIsGroupLeader("player") then
		return
	end
	local members = GroupMembers()
	local hasList = H.SR and H.SR.Active() and true or false
	local present = {}
	for _, m in ipairs(members) do present[m.n] = true end
	-- quiénes de la banda lo tienen como BiS (sólo BiS, para que el anuncio no se haga largo)
	local function BisOf(id)
		local w = H.Bis and H.Bis.Who(id)
		if not w then return "" end
		local t = {}
		for _, n in ipairs(w.b or {}) do if present[n] and not H.Bis.Got(n, id) then t[#t + 1] = H.Short(n) end end
		if #t == 0 then return "" end
		if #t > 4 then t = { t[1], t[2], t[3], t[4], ("+%d"):format(#t - 4) } end
		return " " .. (L("(BiS: %s)")):format(table.concat(t, ", "))
	end
	local bySource, order = {}, {}
	for slot = 1, (GetNumLootItems() or 0) do
		local link = Plain(GetLootSlotLink(slot))
		local _, _, _, _, quality = GetLootSlotInfo(slot)
		quality = Plain(quality)
		local id = ItemID(link)
		if id and quality and quality >= (cfg.quality or 4) then
			local src = GetLootSourceInfo and Plain((GetLootSourceInfo(slot))) or "?"
			local b = bySource[src]
			if not b then b = { ids = {}, parts = {} }; bySource[src] = b; order[#order + 1] = src end
			b.ids[#b.ids + 1] = id
			local who = {}
			for n, c in pairs(Reservations(id, members) or {}) do who[#who + 1] = H.Short(n) .. (c >= 2 and (" x" .. c) or "") end
			table.sort(who)
			if #who > 0 then
				b.parts[#b.parts + 1] = link .. " " .. (L("(reservado: %s)")):format(table.concat(who, ", ")) .. BisOf(id)
			else
				b.parts[#b.parts + 1] = link .. (hasList and (" " .. L("(libre)")) or "") .. BisOf(id)
			end
		end
	end
	if #order == 0 then return end
	H.db.lootAnn = H.db.lootAnn or {}
	local now = H.Now()
	for k, t in pairs(H.db.lootAnn) do if now - t > 6 * 3600 then H.db.lootAnn[k] = nil end end
	local ch = IsInRaid() and "RAID" or "PARTY"
	local delay = 0
	for _, src in ipairs(order) do
		local b = bySource[src]
		table.sort(b.ids)
		local key = (src ~= "?" and src or "") .. ":" .. table.concat(b.ids, ",")
		if not H.db.lootAnn[key] then
			H.db.lootAnn[key] = now
			-- en pocas líneas: varios objetos por línea mientras entren (el chat corta a 255)
			local head = "[GuildHub] " .. L("Botín:") .. " "
			local line = head
			local lines = {}
			for _, p in ipairs(b.parts) do
				local add = (line == head and "" or ", ") .. p
				if #line + #add > 250 and line ~= head then lines[#lines + 1] = line; line = head .. p
				else line = line .. add end
			end
			lines[#lines + 1] = line
			for _, l in ipairs(lines) do
				C_Timer.After(delay, function() H.SendChat(l, ch) end)
				delay = delay + 0.3
			end
		end
	end
end)

-- Guardar la sesión al recargar o salir, y retomarla al volver (hasta 4 horas).
H:On("PLAYER_LOGOUT", function()
	if not H.db then return end
	local s = LC.session
	local live = { at = H.Now(), trades = next(LC.trades) and LC.trades or nil, pending = #LC.pending > 0 and LC.pending or nil }
	if s and not s.over and s.raw then
		live.sid, live.ml, live.raw, live.snap = s.sid, s.ml, s.raw, Snapshot(s)
		live.answers = {}
		for i, k in pairs(myAnswers) do live.answers[i] = k end
	end
	H.db.councilLive = (live.sid or live.trades or live.pending) and live or nil
end)

local function Restore()
	local live = H.db and H.db.councilLive
	if type(live) ~= "table" or H.Now() - (tonumber(live.at) or 0) > 4 * 3600 then
		if H.db then H.db.councilLive = nil end
		return
	end
	if type(live.trades) == "table" then for n, l in pairs(live.trades) do LC.trades[n] = l end end
	if type(live.pending) == "table" and #LC.pending == 0 then for _, x in ipairs(live.pending) do LC.pending[#LC.pending + 1] = x end end
	-- el que reparte retoma su sesión; los demás la piden (y recuperan sus respuestas)
	if live.raw and IsInGroup() and live.ml == H.Me() and not LC.session then
		handlers.LC_START(H.Me(), live.raw)
		ApplySnap(LC.session, live.snap)
		Changed()
		H.Print(L("Se retomó la sesión de botín que estaba en curso."))
	end
end

-- Tras recargar en grupo: retomar o pedir la sesión en curso.
H:On("GH_READY", function()
	pcall(Restore)
	C_Timer.After(6, function()
		if IsInGroup() and not LC.session then
			local ch = Channel()
			if ch then Comm:Send("LC_ASK", {}, ch, nil, "LOW") end
		end
	end)
end)

-- Atajo de teclado (Bindings.xml)
function GuildHub_CouncilBinding()
	if H.CouncilUI then H.CouncilUI.Toggle() end
end
H:On("GH_DB_READY", function()
	BINDING_HEADER_GUILDHUB = "GuildHub"
	BINDING_NAME_GUILDHUB_COUNCIL = L("Consejo de botín (abrir la ventana que corresponda)")
end)

