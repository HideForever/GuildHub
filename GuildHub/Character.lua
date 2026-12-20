-- GuildHub :: datos del propio personaje que se comparten con el gremio
--   * equipo (objeto + encantamiento por ranura) y nivel de objeto medio
--   * estadísticas del personaje (salón de la fama)
--   * recetas conocidas (se leen al abrir cada ventana de profesión)
--   * versión del addon
-- y consultas sobre esos datos: quién fabrica un objeto y reservas de botín,
-- que también se agregan a la descripción emergente de los objetos.
local _, H = ...
local L = H.L
local D = H.Data
local Plain = H.Plain

local Char = {}
H.Char = Char

-------------------------------------------------------------------------------
-- Equipo
-------------------------------------------------------------------------------
Char.SLOTS = {
	{ id = 1, name = "Cabeza", ench = true }, { id = 2, name = "Cuello" }, { id = 3, name = "Hombros", ench = true },
	{ id = 15, name = "Espalda", ench = true }, { id = 5, name = "Pecho", ench = true }, { id = 9, name = "Muñecas", ench = true },
	{ id = 10, name = "Manos", ench = true }, { id = 6, name = "Cintura" }, { id = 7, name = "Piernas", ench = true },
	{ id = 8, name = "Pies", ench = true }, { id = 11, name = "Anillo 1" }, { id = 12, name = "Anillo 2" },
	{ id = 13, name = "Abalorio 1" }, { id = 14, name = "Abalorio 2" }, { id = 16, name = "Mano derecha", ench = true },
	{ id = 17, name = "Mano izquierda" }, { id = 18, name = "A distancia" },
}

local function ItemLevel(link)
	if C_Item and C_Item.GetDetailedItemLevelInfo then
		local ok, il = pcall(C_Item.GetDetailedItemLevelInfo, link)
		if ok and Plain(il) then return il end
	end
	local _, _, _, il = C_Item.GetItemInfo(link)
	return Plain(il)
end

-- Devuelve "ranura:objeto:encantamiento,..." y el nivel de objeto medio.
local function ReadGear()
	local parts, sum, n = {}, 0, 0
	for _, s in ipairs(Char.SLOTS) do
		local link = GetInventoryItemLink("player", s.id)
		link = Plain(link)
		if link then
			local id, ench = link:match("item:(%d+):(%d*)")
			if id then
				parts[#parts + 1] = ("%d:%s:%s"):format(s.id, id, ench ~= "" and ench or "0")
				local il = ItemLevel(link)
				if il and il > 0 then sum, n = sum + il, n + 1 end
			end
		end
	end
	local avg = n > 0 and math.floor(sum / n * 10 + 0.5) / 10 or nil
	if GetAverageItemLevel then
		local ok, overall, equipped = pcall(GetAverageItemLevel)
		equipped = ok and (Plain(equipped) or Plain(overall))
		if equipped and equipped > 0 then avg = math.floor(equipped * 10 + 0.5) / 10 end
	end
	return table.concat(parts, ","), avg
end

-- Convierte la cadena compartida en { [slot] = { id, ench } }
function Char.ParseGear(str)
	local out = {}
	for slot, id, ench in (str or ""):gmatch("(%d+):(%d+):(%d+)") do
		out[tonumber(slot)] = { id = tonumber(id), ench = tonumber(ench) }
	end
	return out
end

-------------------------------------------------------------------------------
-- Estadísticas del personaje (si el cliente las ofrece)
-------------------------------------------------------------------------------
Char.STATS = {
	{ key = "kills",  id = 1197, label = "Criaturas eliminadas" },
	{ key = "quests", id = 98,   label = "Misiones completadas" },
	{ key = "deaths", id = 60,   label = "Muertes" },
	{ key = "gold",   id = 328,  label = "Oro obtenido", gold = true },
	{ key = "flights", id = 349, label = "Vuelos tomados" },
	{ key = "hk",     id = 588,  label = "Muertes con honor" },
	{ key = "duelw",  id = 319,  label = "Duelos ganados" },
	{ key = "duell",  id = 320,  label = "Duelos perdidos" },
}

local function ParseStat(s, gold)
	s = Plain(s)
	if type(s) == "number" then return s end
	if type(s) ~= "string" or s == "" or s == "--" then return nil end
	if gold then
		local g = s:match("(%d+)%s*|T[^|]*Gold") or s:match("^(%d+)")
		return g and tonumber(g)
	end
	local digits = s:gsub("|T.-|t", ""):gsub("[^%d]", "")
	return tonumber(digits)
end

local function ReadStats()
	if not GetStatistic then return nil end
	local out, any = {}, false
	for _, st in ipairs(Char.STATS) do
		local ok, v = pcall(GetStatistic, st.id)
		local n = ok and ParseStat(v, st.gold)
		if n then out[st.key] = n; any = true end
	end
	return any and out or nil
end

-------------------------------------------------------------------------------
-- Talentos (propios o del jugador inspeccionado). El cliente puede no tener estas
-- funciones o devolverlas con otro orden: se buscan los datos por tipo.
-- Devuelve { {n = rama, p = puntos}, ... } y los talentos de los niveles altos.
-------------------------------------------------------------------------------
-- Llama a una función del cliente sin romper si no existe o falla; devuelve valores legibles.
local function Num(fn, ...)
	if not fn then return nil end
	local r = { pcall(fn, ...) }
	if not r[1] then return nil end
	for i = 2, #r do r[i] = Plain(r[i]) end
	return unpack(r, 2)
end

local function TabInfo(tab, inspect, group)
	local r
	if group then r = { pcall(GetTalentTabInfo, tab, inspect, false, group) } else r = { pcall(GetTalentTabInfo, tab, inspect) } end
	if not r[1] then return nil end
	local name, points
	for i = 2, #r do
		local v = Plain(r[i])
		if not name and type(v) == "string" and v ~= "" then name = v
		elseif name and not points and type(v) == "number" and v >= 0 and v <= 71 and v == math.floor(v) then points = v end
	end
	if name then return name, points or 0 end
end

-- Sistema de talentos moderno (árbol de rasgos): especialización, puntos gastados y talentos
-- elegidos. Propios: la configuración activa; inspeccionado: la configuración de inspección.
local function SpecName(inspect, unit)
	local specID
	if inspect then
		if GetInspectSpecialization then specID = Num(GetInspectSpecialization, unit) end
	elseif GetSpecialization and GetSpecializationInfo then
		local idx = Num(GetSpecialization)
		if idx and idx > 0 then specID = Num(GetSpecializationInfo, idx) end
	end
	if specID and specID > 0 and GetSpecializationInfoByID then
		local _, name = Num(GetSpecializationInfoByID, specID)
		if type(name) == "string" and name ~= "" then return name end
	end
	-- el cliente no dice la especialización propia: usar la declarada en «Mi perfil»
	if not inspect and H.MyProfile then
		local p = H.MyProfile()
		local s = p and D.Spec(select(2, UnitClass("player")), p.main)
		if s then return s.name end
	end
end

-- Nombre y hechizo de un nodo del árbol (la opción elegida o la primera).
local function TraitSpell(configID, n)
	local entryID = n.activeEntry and Plain(n.activeEntry.entryID) or (type(n.entryIDs) == "table" and Plain(n.entryIDs[1]))
	if not entryID or not C_Traits.GetEntryInfo then return nil end
	local ok, entry = pcall(C_Traits.GetEntryInfo, configID, entryID)
	local defID = ok and type(entry) == "table" and Plain(entry.definitionID)
	if not defID or not C_Traits.GetDefinitionInfo then return nil end
	local okD, def = pcall(C_Traits.GetDefinitionInfo, defID)
	if not okD or type(def) ~= "table" then return nil end
	local spellID = Plain(def.spellID) or Plain(def.overriddenSpellID)
	local name = Plain(def.overrideName)
	if (not name or name == "") and spellID and C_Spell and C_Spell.GetSpellName then name = Plain(C_Spell.GetSpellName(spellID)) end
	return name, spellID
end

-- Nombres de las ramas en el orden del juego (de izquierda a derecha).
local BRANCHES = { DRUID = { "Equilibrio", "Combate feral", "Restauración" } }
H.LT(BRANCHES.DRUID)
local function BranchNames(class)
	if BRANCHES[class] then return BRANCHES[class] end
	local out = {}
	for i, s in ipairs(D.SPECS[class] or {}) do out[i] = s.name end
	return out
end

-- Agrupa los nodos en ramas (columnas separadas por un hueco grande) y los ubica en una grilla.
-- Devuelve las ramas { {cols, rows, p} } y la cadena compartida "rama,col,fila,hechizo,rango,máx;...".
local function Layout(nodes)
	if #nodes == 0 then return nil end
	local xs, ys, seenX, seenY = {}, {}, {}, {}
	for _, n in ipairs(nodes) do
		if not seenX[n.x] then seenX[n.x] = true; xs[#xs + 1] = n.x end
		if not seenY[n.y] then seenY[n.y] = true; ys[#ys + 1] = n.y end
	end
	table.sort(xs); table.sort(ys)
	-- paso normal entre columnas = el menor; un hueco de más del doble separa ramas
	local step
	for i = 2, #xs do local d = xs[i] - xs[i - 1]; if d > 0 and (not step or d < step) then step = d end end
	local group, col, g, c = {}, {}, 1, 1
	for i, x in ipairs(xs) do
		if i > 1 then
			if step and (x - xs[i - 1]) > step * 2.2 then g, c = g + 1, 1
			else c = c + math.max(1, math.floor((x - xs[i - 1]) / (step or 1) + 0.5)) end
		end
		group[x], col[x] = g, c
	end
	local rowStep
	for i = 2, #ys do local d = ys[i] - ys[i - 1]; if d > 0 and (not rowStep or d < rowStep) then rowStep = d end end
	local row = {}
	for _, y in ipairs(ys) do row[y] = math.floor((y - ys[1]) / (rowStep or 1) + 0.5) + 1 end
	-- un solo talento por casilla: si hay varios en el mismo lugar, el que tiene puntos (o el primero)
	local cell, keep = {}, {}
	for _, n in ipairs(nodes) do
		local k = group[n.x] .. ":" .. col[n.x] .. ":" .. row[n.y]
		local cur = cell[k]
		if not cur then cell[k] = n; keep[#keep + 1] = n
		elseif n.rank > cur.rank then
			for i, m in ipairs(keep) do if m == cur then keep[i] = n end end
			cell[k] = n
		end
	end
	local branches, parts = {}, {}
	for _, n in ipairs(keep) do
		local b = branches[group[n.x]]
		if not b then b = { p = 0, cols = 0, rows = 0 }; branches[group[n.x]] = b end
		b.p = b.p + n.rank
		b.cols = math.max(b.cols, col[n.x]); b.rows = math.max(b.rows, row[n.y])
		parts[#parts + 1] = ("%d,%d,%d,%d,%d,%d"):format(group[n.x], col[n.x], row[n.y], n.spell or 0, n.rank, n.max)
	end
	-- columnas relativas a cada rama
	return branches, table.concat(parts, ";")
end

local function ReadTraits(inspect, unit, class)
	if not (C_Traits and C_Traits.GetConfigInfo and C_Traits.GetTreeNodes and C_Traits.GetNodeInfo) then return nil end
	local configID
	if inspect then
		configID = Constants and Constants.TraitConsts and Constants.TraitConsts.INSPECT_TRAIT_CONFIG_ID or -1
	elseif C_ClassTalents and C_ClassTalents.GetActiveConfigID then
		configID = Num(C_ClassTalents.GetActiveConfigID)
	end
	local spec = SpecName(inspect, unit)
	if not configID then return spec and { { n = spec, p = 0 } } or nil end
	local ok, cfg = pcall(C_Traits.GetConfigInfo, configID)
	local total, names, seen, nodes = 0, {}, {}, {}
	if ok and type(cfg) == "table" and type(cfg.treeIDs) == "table" then
		for _, treeID in ipairs(cfg.treeIDs) do
			local okN, list = pcall(C_Traits.GetTreeNodes, treeID)
			for _, nodeID in ipairs(okN and type(list) == "table" and list or {}) do
				local okI, n = pcall(C_Traits.GetNodeInfo, configID, nodeID)
				if okI and type(n) == "table" and Plain(n.ID) and Plain(n.ID) ~= 0 then
					local rank = Plain(n.ranksPurchased) or Plain(n.currentRank) or 0
					if type(rank) ~= "number" then rank = 0 end
					local name, spellID = TraitSpell(configID, n)
					local x, y = Plain(n.posX), Plain(n.posY)
					if type(x) == "number" and type(y) == "number" and spellID and Plain(n.isVisible) ~= false then
						nodes[#nodes + 1] = { x = x, y = y, spell = spellID, rank = rank, max = Plain(n.maxRanks) or 1 }
					end
					if rank > 0 then
						total = total + rank
						if name and not seen[name] and #names < 40 then
							seen[name] = true
							names[#names + 1] = rank > 1 and ("%s (%d)"):format(name, rank) or name
						end
					end
				end
			end
		end
	end
	if total == 0 and not spec then return nil end
	local branches, tt = Layout(nodes)
	-- si el árbol tiene ramas (como el clásico), puntos por rama: "0/21/30"
	if branches and #branches >= 2 then
		local bn, tal = BranchNames(class or select(2, UnitClass(inspect and unit or "player"))), {}
		for i, b in ipairs(branches) do tal[i] = { n = bn[i] or (L("Rama %d")):format(i), p = b.p } end
		return tal, (#names > 0 and names or nil), tt
	end
	return { { n = spec or L("Talentos"), p = total } }, (#names > 0 and names or nil), tt
end

local function ReadTalents(inspect, unit)
	if not (GetNumTalentTabs and GetTalentTabInfo) then return ReadTraits(inspect, unit) end
	local ok, n = pcall(GetNumTalentTabs, inspect)
	n = ok and Plain(n)
	if type(n) ~= "number" or n < 1 then return nil end
	local tabs, key, total = {}, {}, 0
	for tab = 1, math.min(n, 4) do
		local name, pts = TabInfo(tab, inspect)
		if not name then return nil end
		tabs[#tabs + 1] = { n = name, p = pts }
		total = total + pts
		-- talentos de los niveles altos (definen la especialización)
		if GetNumTalents and GetTalentInfo then
			local okN, cnt = pcall(GetNumTalents, tab, inspect)
			cnt = okN and Plain(cnt)
			for i = 1, (type(cnt) == "number" and cnt or 0) do
				local r = { pcall(GetTalentInfo, tab, i, inspect) }
				local tname, tier, rank = Plain(r[2]), Plain(r[4]), Plain(r[6])
				if r[1] and type(tname) == "string" and type(tier) == "number" and type(rank) == "number" and tier >= 5 and rank > 0 then
					key[#key + 1] = tname
				end
			end
		end
	end
	if total == 0 then return nil end
	return tabs, key
end
Char.ReadTalents = ReadTalents

-- Puntos por rama de la otra especialización (si el juego tiene talentos dobles).
local function ReadOtherGroup(inspect)
	if not (GetNumTalentGroups and GetActiveTalentGroup and GetNumTalentTabs and GetTalentTabInfo) then return nil end
	local groups = Num(GetNumTalentGroups, inspect)
	local active = Num(GetActiveTalentGroup, inspect)
	if type(groups) ~= "number" or groups < 2 or type(active) ~= "number" then return nil end
	local other = active == 1 and 2 or 1
	local n = Num(GetNumTalentTabs, inspect)
	if type(n) ~= "number" or n < 2 then return nil end
	local tabs, total = {}, 0
	for tab = 1, math.min(n, 4) do
		local name, pts = TabInfo(tab, inspect, other)
		if not name then return nil end
		tabs[#tabs + 1] = { n = name, p = pts }
		total = total + pts
	end
	return total > 0 and tabs or nil
end
Char.ReadOtherGroup = ReadOtherGroup

-- Especialización principal y secundaria según los puntos de talentos:
-- principal = la rama con más puntos; secundaria = la rama más fuerte de la otra
-- especialización (talentos dobles) o, si no hay, la segunda rama con más puntos.
local DRUID_BRANCH = { "balance", "cat", "resto" }
function Char.InferSpec(class, tal, tal2)
	local specs = class and D.SPECS[class]
	if not specs or type(tal) ~= "table" or #tal < 2 then return nil end
	local function KeyAt(i)
		if class == "DRUID" then return DRUID_BRANCH[i] end
		return specs[i] and specs[i].key
	end
	local function Order(list)
		local idx = {}
		for i, t in ipairs(list) do if (t.p or 0) > 0 then idx[#idx + 1] = i end end
		table.sort(idx, function(a, b) return (list[a].p or 0) > (list[b].p or 0) end)
		return idx
	end
	local o = Order(tal)
	if #o == 0 then return nil end
	local main, off = KeyAt(o[1]), nil
	if type(tal2) == "table" and #tal2 >= 2 then
		local o2 = Order(tal2)
		if o2[1] then off = KeyAt(o2[1]) end
	end
	if (not off or off == main) and o[2] then off = KeyAt(o[2]) end
	if off == main then off = nil end
	return main, off
end

-- "0/21/30"
function Char.TalentLine(tal)
	if type(tal) ~= "table" or #tal == 0 then return nil end
	-- árbol moderno: una sola entrada (especialización y puntos totales)
	if #tal == 1 then return (L("%s · %d puntos")):format(tal[1].n or "?", tal[1].p or 0), tal[1].n end
	local pts, best = {}, nil
	for i, t in ipairs(tal) do
		pts[i] = tostring(t.p or 0)
		if not best or (t.p or 0) > (best.p or 0) then best = t end
	end
	return table.concat(pts, "/"), best and best.n
end

-------------------------------------------------------------------------------
-- Estadísticas de combate propias (atributos, ataque, hechizos, defensa y resistencias)
-------------------------------------------------------------------------------
local function R1(v) return type(v) == "number" and math.floor(v * 10 + 0.5) / 10 or nil end

Char.COMBAT = {
	{ key = "str", label = "Fuerza" }, { key = "agi", label = "Agilidad" }, { key = "sta", label = "Aguante" },
	{ key = "int", label = "Intelecto" }, { key = "spi", label = "Espíritu" },
	{ key = "hp", label = "Vida" }, { key = "mana", label = "Maná" },
	{ key = "ap", label = "Poder de ataque" }, { key = "rap", label = "Poder de ataque a distancia" },
	{ key = "sp", label = "Poder con hechizos" }, { key = "heal", label = "Bonificación de sanación" },
	{ key = "crit", label = "Crítico cuerpo a cuerpo", pct = true }, { key = "rcrit", label = "Crítico a distancia", pct = true },
	{ key = "scrit", label = "Crítico con hechizos", pct = true },
	{ key = "hit", label = "Golpe", pct = true }, { key = "shit", label = "Golpe con hechizos", pct = true },
	{ key = "armor", label = "Armadura" }, { key = "def", label = "Defensa" },
	{ key = "dodge", label = "Esquivar", pct = true }, { key = "parry", label = "Parar", pct = true }, { key = "block", label = "Bloquear", pct = true },
}
Char.RESIST = {
	{ i = 2, key = "fire", label = "Fuego" }, { i = 3, key = "nature", label = "Naturaleza" }, { i = 4, key = "frost", label = "Escarcha" },
	{ i = 5, key = "shadow", label = "Sombras" }, { i = 6, key = "arcane", label = "Arcano" },
}

local function ReadCombat()
	local s = {}
	local keys = { "str", "agi", "sta", "int", "spi" }
	for i, k in ipairs(keys) do
		local base, eff = Num(UnitStat, "player", i)
		s[k] = eff or base
	end
	s.hp = Num(UnitHealthMax, "player")
	s.mana = Num(UnitPowerMax, "player", 0)
	if s.mana == 0 then s.mana = nil end
	local b, pos, neg = Num(UnitAttackPower, "player")
	if b then s.ap = b + (pos or 0) + (neg or 0) end
	b, pos, neg = Num(UnitRangedAttackPower, "player")
	if b then s.rap = b + (pos or 0) + (neg or 0) end
	local sp = 0
	for school = 2, 7 do sp = math.max(sp, Num(GetSpellBonusDamage, school) or 0) end
	s.sp = sp > 0 and sp or nil
	s.heal = Num(GetSpellBonusHealing)
	s.crit, s.rcrit = R1(Num(GetCritChance)), R1(Num(GetRangedCritChance))
	local sc = 0
	for school = 2, 7 do sc = math.max(sc, Num(GetSpellCritChance, school) or 0) end
	s.scrit = sc > 0 and R1(sc) or nil
	s.hit, s.shit = R1(Num(GetHitModifier)), R1(Num(GetSpellHitModifier))
	local _, armor = Num(UnitArmor, "player")
	s.armor = armor
	local dbase, dmod = Num(UnitDefense, "player")
	if dbase then s.def = dbase + (dmod or 0) end
	s.dodge, s.parry, s.block = R1(Num(GetDodgeChance)), R1(Num(GetParryChance)), R1(Num(GetBlockChance))
	s.res = {}
	for _, r in ipairs(Char.RESIST) do
		local _, total = Num(UnitResistance, "player", r.i)
		if total and total > 0 then s.res[r.key] = total end
	end
	if not next(s.res) then s.res = nil end
	return next(s) and s or nil
end
Char.ReadCombat = ReadCombat

-------------------------------------------------------------------------------
-- Publicación (fuera de combate y sólo si algo cambió)
-------------------------------------------------------------------------------
local lastSig
local function Signature(gear, il, st, tal, cs, tt)
	local t = { gear or "", tostring(il or 0), Char.TalentLine(tal) or "", tt or "" }
	if st then for _, s in ipairs(Char.STATS) do t[#t + 1] = tostring(math.floor((st[s.key] or 0) / 50)) end end
	if cs then
		for _, c in ipairs(Char.COMBAT) do t[#t + 1] = tostring(cs[c.key] or "") end
		for _, r in ipairs(Char.RESIST) do t[#t + 1] = tostring(cs.res and cs.res[r.key] or "") end
	end
	return table.concat(t, "|")
end

local PublishChar = H.Debounce(15, function()
	if not IsInGuild() or H.CombatRestricted() then return end
	local gear, il = ReadGear()
	local st = ReadStats()
	local tal, tkey, tt = ReadTalents(false)
	local cs = ReadCombat()
	local sig = Signature(gear, il, st, tal, cs, tt)
	local p = H.MyProfile()
	if not p then return end
	if sig == lastSig and p.ver == H.version then return end
	lastSig = sig
	p.gear, p.il, p.st, p.ver = gear, il, st, H.version
	p.tal, p.tkey, p.cs, p.tt = tal, tkey, cs, tt
	H.UpdateMyProfile({}, true)
	Char.LogGear(H.Me(), gear, il)
end)
Char.Publish = PublishChar

H:On("PLAYER_EQUIPMENT_CHANGED", PublishChar)
H:On("CHARACTER_POINTS_CHANGED", PublishChar)
H:On("PLAYER_TALENT_UPDATE", PublishChar)
H:On("TRAIT_CONFIG_UPDATED", PublishChar)
H:On("ACTIVE_PLAYER_SPECIALIZATION_CHANGED", PublishChar)
H:On("UNIT_RESISTANCES", function(unit) if unit == "player" then PublishChar() end end)
H:On("PLAYER_REGEN_ENABLED", function() if lastSig == nil then PublishChar() end end)
H:On("GH_READY", function() C_Timer.After(20, PublishChar) end)
H.Ticker(1800, PublishChar)

-------------------------------------------------------------------------------
-- Inspección manual: se aprovecha cuando el
-- jugador abre la ventana de inspección de un miembro del gremio que no comparte sus
-- datos (o tiene una versión vieja sin talentos) y guarda lo que el juego ya mostró.
-------------------------------------------------------------------------------
local function NeedsData(name)
	if not name or name == H.Me() or not H.roster[name] then return false end
	local p = H.G().profiles[name]
	return not (p and not p.del and p.gear and p.gear ~= "" and (p.tt or p.tal))
end

-- Equipo del inspeccionado. El juego manda los enlaces de a poco: si una ranura tiene objeto
-- pero todavía no su enlace, se anota sólo el número y se avisa que está incompleto.
local function ReadInspected(unit)
	local parts, sum, n, missing = {}, 0, 0, 0
	for _, s in ipairs(Char.SLOTS) do
		local link = Plain(GetInventoryItemLink(unit, s.id))
		local id, ench = link and link:match("item:(%d+):(%d*)")
		if id then
			parts[#parts + 1] = ("%d:%s:%s"):format(s.id, id, ench ~= "" and ench or "0")
			local il = ItemLevel(link)
			if il and il > 0 then sum, n = sum + il, n + 1 end
		else
			local only = GetInventoryItemID and Plain(GetInventoryItemID(unit, s.id))
			if only then
				parts[#parts + 1] = ("%d:%d:0"):format(s.id, only)
				missing = missing + 1
			end
		end
	end
	if #parts == 0 then return nil end
	return table.concat(parts, ","), n > 0 and math.floor(sum / n * 10 + 0.5) / 10 or nil, missing == 0
end

-- Cuántos objetos tiene una foto de equipo.
local function GearCount(g)
	if type(g) ~= "string" or g == "" then return 0 end
	local _, c = g:gsub(",", ",")
	return c + 1
end
Char.GearCount = GearCount


-- Datos de equipo de un miembro: los que comparte él o, si no usa GuildHub, los de la última
-- inspección. Devuelve gear, il, tal, tkey, origen ("self" / "insp"), fecha, árbol (tt).
-- Si su versión de GuildHub no comparte talentos, los talentos salen de la inspección.
-- Guarda lo que mostró la inspección y lo comparte con el gremio.
local function StoreInspect(unit, guid, name)
	local tries = 0
	local function Try()
		if Plain(UnitGUID(unit)) ~= guid or H.CombatRestricted() then return end
		local gear, il, complete = ReadInspected(unit)
		-- los enlaces llegan de a poco: esperar hasta tenerlos todos (unos segundos)
		if (not gear or not complete) and tries < 6 then
			tries = tries + 1
			C_Timer.After(1, Try)
			return
		end
		if not gear then return end
		-- una lectura que perdió la mayoría de los objetos es un error del juego: no pisar lo bueno
		local old = H.G().insp[name]
		local oldN = old and not old.del and GearCount(old.gear) or 0
		if oldN >= 8 and GearCount(gear) < oldN * 0.6 then return end
		local tal, tkey, tt = ReadTalents(true, unit)
		local tal2 = ReadOtherGroup(true)
		local class = H.roster[name] and H.roster[name].class
		H.Sync:Publish("insp", name, { gear = gear, il = il, tal = tal, tal2 = tal2, tkey = tkey, tt = tt, class = class, seen = H.Now() })
		Char.LogGear(name, gear, il)
	end
	C_Timer.After(0.5, Try)
end

-- Inspección automática, suave: sólo fuera de combate, sólo miembros del gremio que están
-- en tu banda o grupo y no comparten datos, de a uno cada 6 segundos y cada uno una sola
-- vez por sesión (o si su dato tiene más de 3 días). Nunca si tenés abierta una inspección.
local AUTO_EVERY, AUTO_STALE = 6, 3 * 86400
local autoDone, pending = {}, nil

function Char.InspectBusy() return pending ~= nil end
Char.ReadInspected = function(unit) return ReadInspected(unit) end

local function AutoNeeds(name)
	if not name or autoDone[name] or name == H.Me() or not H.roster[name] then return false end
	local p = H.G().profiles[name]
	if p and not p.del and p.gear and p.gear ~= "" and (p.tt or p.tal) then return false end
	local i = H.G().insp[name]
	if i and not i.del and i.gear and (i.tal or i.tt) and (H.Now() - (i.seen or i.ts or 0)) < AUTO_STALE then return false end
	return true
end

local function AutoStep()
	if pending and GetTime() - pending.at > 5 then pending = nil end
	if H.db.autoInspect == false then return end
	if pending or not IsInGroup() or not IsInGuild() or H.CombatRestricted() or UnitIsDeadOrGhost("player") then return end
	if InspectFrame and InspectFrame:IsShown() then return end
	if not (NotifyInspect and CanInspect) then return end
	local raid = IsInRaid()
	for i = 1, raid and GetNumGroupMembers() or GetNumSubgroupMembers() do
		local unit = raid and ("raid" .. i) or ("party" .. i)
		if not UnitIsUnit(unit, "player") and UnitIsConnected(unit) and not UnitAffectingCombat(unit) then
			local name = H.UnitFullName(unit)
			if AutoNeeds(name) and Plain(CanInspect(unit)) and (not CheckInteractDistance or Plain(CheckInteractDistance(unit, 1))) then
				local guid = Plain(UnitGUID(unit))
				if guid then
					autoDone[name] = true
					pending = { guid = guid, unit = unit, name = name, at = GetTime() }
					pcall(NotifyInspect, unit)
					return
				end
			end
		end
	end
end
H.Ticker(AUTO_EVERY, AutoStep)

H:On("INSPECT_READY", function(guid)
	guid = Plain(guid)
	if not guid or not IsInGuild() or H.CombatRestricted() then return end
	-- la que pidió GuildHub solo
	if pending and pending.guid == guid then
		local p = pending
		pending = nil
		if Plain(UnitGUID(p.unit)) == guid then StoreInspect(p.unit, guid, p.name) end
		return
	end
	-- la que abrió el jugador
	local unit = InspectFrame and InspectFrame:IsShown() and InspectFrame.unit
	if not unit or Plain(UnitGUID(unit)) ~= guid then return end
	local name = H.UnitFullName(unit)
	if not NeedsData(name) then return end
	StoreInspect(unit, guid, name)
end)

function Char.GearOf(name)
	local p = H.G().profiles[name]
	local i = H.G().insp[name]
	if i and (i.del or not i.gear) then i = nil end
	if p and not p.del and p.gear and p.gear ~= "" then
		if not (p.tal or p.tt) and i then return p.gear, p.il, i.tal, i.tkey, "self", p.ts, i.tt end
		return p.gear, p.il, p.tal, p.tkey, "self", p.ts, p.tt
	end
	if i then
		-- si la última inspección salió incompleta, mostrar la última foto completa del historial
		local n = GearCount(i.gear)
		local log = H.G().gearlog[name]
		if log and #log > 0 then
			local best = 0
			for _, e in ipairs(log) do best = math.max(best, GearCount(e.g)) end
			if best >= 8 and n < best * 0.6 then
				for k = #log, 1, -1 do
					local e = log[k]
					if GearCount(e.g) >= best * 0.6 then return e.g, e.il, i.tal, i.tkey, "insp", e.at, i.tt end
				end
			end
		end
		return i.gear, i.il, i.tal, i.tkey, "insp", i.seen or i.ts, i.tt
	end
end

-- /gh sondeo: qué datos de personaje da este cliente (para saber qué puede mostrar la ficha).
function Char.Probe()
	local function Has(fn) return fn and "|cff40ff40sí|r" or "|cffff4040no|r" end
	H.Print(L("Sondeo de datos de personaje:"))
	H.Print("  talents: GetNumTalentTabs %s · GetTalentTabInfo %s · GetTalentInfo %s · C_ClassTalents %s",
		Has(GetNumTalentTabs), Has(GetTalentTabInfo), Has(GetTalentInfo), Has(C_ClassTalents))
	local tal, key, tt = ReadTalents(false)
	H.Print("  traits: C_Traits %s · GetActiveConfigID %s · GetSpecialization %s · GetInspectSpecialization %s",
		Has(C_Traits and C_Traits.GetConfigInfo), Has(C_ClassTalents and C_ClassTalents.GetActiveConfigID), Has(GetSpecialization), Has(GetInspectSpecialization))
	H.Print("  my talents: %s · %d chosen: %s", tostring(Char.TalentLine(tal)), key and #key or 0,
		key and table.concat(key, ", "):sub(1, 200) or "-")
	local nodes, groups, cols, maxR, pts = 0, 0, {}, 0, {}
	for entry in (tt or ""):gmatch("[^;]+") do
		local g, c, r, _, k = entry:match("^(%d+),(%d+),(%d+),(%d+),(%d+)")
		if g then
			g, c, r, k = tonumber(g), tonumber(c), tonumber(r), tonumber(k)
			nodes = nodes + 1
			groups, maxR = math.max(groups, g), math.max(maxR, r)
			cols[g] = math.max(cols[g] or 0, c)
			pts[g] = (pts[g] or 0) + k
		end
	end
	local per = {}
	for g = 1, groups do per[g] = ("%d cols/%d pts"):format(cols[g] or 0, pts[g] or 0) end
	H.Print("  tree: %d nodes · %d branches (%s) · %d rows · %d bytes", nodes, groups, table.concat(per, ", "), maxR, tt and #tt or 0)
	local cs = ReadCombat() or {}
	local parts = {}
	for _, c in ipairs(Char.COMBAT) do parts[#parts + 1] = c.key .. "=" .. tostring(cs[c.key]) end
	H.Print("  stats: %s", table.concat(parts, " "))
	local res = {}
	for _, r in ipairs(Char.RESIST) do res[#res + 1] = r.key .. "=" .. tostring(cs.res and cs.res[r.key] or 0) end
	H.Print("  resist: %s", table.concat(res, " "))
	H.Print("  inspect: NotifyInspect %s · CanInspect %s · CheckInteractDistance %s · GetSpellBaseCooldown %s",
		Has(NotifyInspect), Has(CanInspect), Has(CheckInteractDistance), Has(GetSpellBaseCooldown))
	local n = 0
	for _, it in pairs(H.G().insp) do if type(it) == "table" and not it.del then n = n + 1 end end
	H.Print("  inspected members stored: %d", n)
end

-------------------------------------------------------------------------------
-- Historial de equipo: una foto por día cuando el equipo cambia (sólo en esta PC).
-------------------------------------------------------------------------------
local GEARLOG_MAX = 80
function Char.LogGear(name, gear, il)
	if not name or not gear or gear == "" then return end
	local g = H.G()
	local log = g.gearlog[name]
	if not log then log = {}; g.gearlog[name] = log end
	local last = log[#log]
	if last and last.g == gear then return end
	-- una foto que perdió la mayoría de los objetos es una lectura fallida: no anotarla
	local prevN = last and GearCount(last.g) or 0
	if prevN >= 8 and GearCount(gear) < prevN * 0.6 then return end
	local now = H.Now()
	local day = date("%Y-%m-%d", now)
	if last and date("%Y-%m-%d", last.at) == day then
		last.g, last.il, last.at = gear, il, now
	else
		log[#log + 1] = { at = now, g = gear, il = il }
	end
	while #log > GEARLOG_MAX do table.remove(log, 1) end
end

-- Repasa los perfiles e inspecciones (lo que llegó de otros) para el historial: sólo los
-- que cambiaron; todo el gremio al entrar o cuando no se sabe qué cambió.
local gearPending, gearAll = {}, true
local ScanGearLog = H.Debounce(5, function()
	if not H.db then return end
	local list = gearAll and H.roster or gearPending
	gearPending, gearAll = {}, false
	for name in pairs(list) do
		if H.roster[name] then
			local gear, il = Char.GearOf(name)
			if gear then Char.LogGear(name, gear, il) end
		end
	end
end)
H:On("GH_READY", function() C_Timer.After(30, function() gearAll = true; ScanGearLog() end) end)
H:On("GH_DATA_CHANGED", function(coll, key, keys)
	if coll ~= "profiles" and coll ~= "insp" and coll ~= nil then return end
	if key then gearPending[key] = true
	elseif keys then for k in pairs(keys) do gearPending[k] = true end
	else gearAll = true end
	ScanGearLog()
end)

-- Cambios entre dos fotos: { slot, from = id|nil, to = id|nil }
function Char.GearDiff(a, b)
	local A, B = Char.ParseGear(a), Char.ParseGear(b)
	local out = {}
	for _, s in ipairs(Char.SLOTS) do
		local x, y = A[s.id], B[s.id]
		local xi, yi = x and x.id, y and y.id
		if xi ~= yi then out[#out + 1] = { slot = s, from = xi, to = yi } end
	end
	return out
end

-------------------------------------------------------------------------------
-- Recetas
-------------------------------------------------------------------------------
local function ProfIDByName(name, rank, maxRank)
	name = Plain(name)
	if not name then return nil end
	for _, p in ipairs(D.PROFESSIONS) do
		if p.name == name then return p.id end
		if C_SkillInfo and C_SkillInfo.GetSkillLineInfoByID then
			local ok, info = pcall(C_SkillInfo.GetSkillLineInfoByID, p.id)
			if ok and type(info) == "table" and (Plain(info.name) == name or Plain(info.skillLineDisplayName) == name) then return p.id end
		end
	end
	-- último recurso: la profesión propia con el mismo nivel de habilidad
	if rank then
		for _, pr in ipairs(H.ReadMyProfessions()) do
			if pr.rank == rank and (not maxRank or pr.max == maxRank) then return pr.id end
		end
	end
end

-- Materiales de cada receta (colección compartida "mats": receta -> "objeto:cantidad,...").
-- Son iguales para todos, así que se publican sólo los que el gremio todavía no tiene.
local matsOut = {}

local function LegacyMats(numFn, linkFn, infoFn, i)
	if not (numFn and linkFn) then return nil end
	local parts = {}
	local okN, n = pcall(numFn, i)
	for r = 1, (okN and tonumber(Plain(n)) or 0) do
		local okL, link = pcall(linkFn, i, r)
		link = okL and Plain(link)
		local id = type(link) == "string" and tonumber(link:match("item:(%d+)"))
		local count = 1
		if infoFn then
			local okI, _, _, c = pcall(infoFn, i, r)
			count = okI and tonumber(Plain(c)) or 1
		end
		if id then parts[#parts + 1] = id .. ":" .. count end
	end
	return #parts > 0 and table.concat(parts, ",") or nil
end

local function SchematicMats(sch)
	local parts = {}
	for _, slot in ipairs(type(sch.reagentSlotSchematics) == "table" and sch.reagentSlotSchematics or {}) do
		local rg = type(slot.reagents) == "table" and slot.reagents[1]
		local id = rg and Plain(rg.itemID)
		local count = Plain(slot.quantityRequired) or 1
		if id then parts[#parts + 1] = id .. ":" .. count end
	end
	return #parts > 0 and table.concat(parts, ",") or nil
end

local function PublishMats()
	local store = H.G().mats
	local new, n = {}, 0
	for key, str in pairs(matsOut) do
		local cur = store[key]
		if str and (not cur or cur.del or cur.r ~= str) then new[key] = { r = str }; n = n + 1 end
		if n >= 150 then H.Sync:PublishMany("mats", new, "LOW"); new, n = {}, 0 end
	end
	if n > 0 then H.Sync:PublishMany("mats", new, "LOW") end
	wipe(matsOut)
end

-- Materiales de una receta: lista { {id, n} } o nil.
-- Guardado por receta (Artesanos lo pide por cada receta en cada actualización); se vacía
-- cuando llegan materiales nuevos. La lista devuelta es de sólo lectura.
local matsCache = {}
function Char.Mats(recipeID)
	local c = matsCache[recipeID]
	if c ~= nil then return c or nil end
	local it = H.G().mats[tostring(recipeID)]
	if type(it) ~= "table" or it.del or type(it.r) ~= "string" then
		matsCache[recipeID] = false
		return nil
	end
	local out = {}
	for id, n in it.r:gmatch("(%d+):(%d+)") do out[#out + 1] = { id = tonumber(id), n = tonumber(n) } end
	matsCache[recipeID] = out
	return out
end
H:On("GH_DATA_CHANGED", function(coll) if coll == "mats" or not coll then wipe(matsCache) end end)

local function ScanModern()
	local TS = C_TradeSkillUI
	if not (TS and TS.GetAllRecipeIDs and TS.GetRecipeInfo) then return nil end
	local profID, rank, maxRank
	for _, fn in ipairs({ "GetChildProfessionInfo", "GetBaseProfessionInfo" }) do
		if TS[fn] then
			local ok, info = pcall(TS[fn])
			if ok and type(info) == "table" then
				local id = Plain(info.professionID)
				local parent = Plain(info.parentProfessionID)
				local cand = (id and D.PROF_BY_ID[id] and id) or (parent and D.PROF_BY_ID[parent] and parent)
					or (H.ProfIDFromName and (H.ProfIDFromName(Plain(info.parentProfessionName)) or H.ProfIDFromName(Plain(info.professionName))))
				if cand and not profID then profID = cand end
				local lv, mx = Plain(info.skillLevel), Plain(info.maxSkillLevel)
				if lv and lv > 0 and not rank then rank, maxRank = lv, mx end
			end
		end
	end
	if not (profID and D.PROF_BY_ID[profID]) and TS.GetTradeSkillLine then
		local ok, a, b, c, d = pcall(TS.GetTradeSkillLine)
		if ok then
			a, b, c, d = Plain(a), Plain(b), Plain(c), Plain(d)
			if type(a) == "number" and D.PROF_BY_ID[a] then
				profID = a
				if type(b) == "string" then rank, maxRank = rank or c, maxRank or d else rank, maxRank = rank or b, maxRank or c end
			else
				local nm = type(a) == "string" and a or b
				profID = (H.ProfIDFromName and H.ProfIDFromName(nm)) or ProfIDByName(nm, c, d)
				if type(a) == "string" then rank, maxRank = rank or b, maxRank or c else rank, maxRank = rank or c, maxRank or d end
			end
		end
	end
	if not (profID and D.PROF_BY_ID[profID]) then return nil end
	Char.lastRank = { id = profID, rank = tonumber(rank), max = tonumber(maxRank) }
	local ok, ids = pcall(TS.GetAllRecipeIDs)
	if not ok or type(ids) ~= "table" then return nil end
	local out = {}
	for _, rid in ipairs(ids) do
		local okI, info = pcall(TS.GetRecipeInfo, rid)
		if okI and type(info) == "table" and Plain(info.learned) then
			local item
			if TS.GetRecipeSchematic then
				local okS, sch = pcall(TS.GetRecipeSchematic, rid, false)
				item = okS and type(sch) == "table" and Plain(sch.outputItemID)
				if item and okS and type(sch) == "table" then matsOut[tostring(item)] = SchematicMats(sch) end
			end
			if not item and TS.GetRecipeItemLink then
				local okL, link = pcall(TS.GetRecipeItemLink, rid)
				link = okL and Plain(link)
				item = link and tonumber(link:match("item:(%d+)"))
			end
			out[#out + 1] = item or -(Plain(rid) or 0)
		end
	end
	return profID, out
end

local function ScanLegacyTrade()
	if not (GetNumTradeSkills and GetTradeSkillInfo and GetTradeSkillLine) then return nil end
	local name, rank, maxRank = GetTradeSkillLine()
	local profID = (H.ProfIDFromName and H.ProfIDFromName(Plain(name))) or ProfIDByName(name, Plain(rank), Plain(maxRank))
	if not profID then return nil end
	Char.lastRank = { id = profID, rank = tonumber(Plain(rank)), max = tonumber(Plain(maxRank)) }
	local out = {}
	for i = 1, GetNumTradeSkills() do
		local _, kind = GetTradeSkillInfo(i)
		if kind and kind ~= "header" and kind ~= "subheader" then
			local link = GetTradeSkillItemLink and GetTradeSkillItemLink(i)
			local id = link and tonumber(link:match("item:(%d+)"))
			if not id and GetTradeSkillRecipeLink then
				local rl = GetTradeSkillRecipeLink(i)
				local sid = rl and tonumber(rl:match("enchant:(%d+)") or rl:match("spell:(%d+)"))
				if sid then id = -sid end
			end
			if id then
				out[#out + 1] = id
				matsOut[tostring(id)] = LegacyMats(GetTradeSkillNumReagents, GetTradeSkillReagentItemLink, GetTradeSkillReagentInfo, i)
			end
		end
	end
	return profID, out
end

local function ScanLegacyCraft()
	if not (GetNumCrafts and GetCraftInfo) then return nil end
	local name, rank, maxRank
	if GetCraftDisplaySkillLine then name, rank, maxRank = GetCraftDisplaySkillLine() end
	local profID = (H.ProfIDFromName and H.ProfIDFromName(Plain(name))) or ProfIDByName(name, Plain(rank), Plain(maxRank)) or 333
	Char.lastRank = { id = profID, rank = tonumber(Plain(rank)), max = tonumber(Plain(maxRank)) }
	local out = {}
	for i = 1, GetNumCrafts() do
		local _, _, kind = GetCraftInfo(i)
		if kind and kind ~= "header" then
			local link = GetCraftItemLink and GetCraftItemLink(i)
			local id = link and (tonumber(link:match("item:(%d+)")) or (tonumber(link:match("enchant:(%d+)")) and -tonumber(link:match("enchant:(%d+)"))))
			if id then
				out[#out + 1] = id
				matsOut[tostring(id)] = LegacyMats(GetCraftNumReagents, GetCraftReagentItemLink, GetCraftReagentInfo, i)
			end
		end
	end
	return profID, out
end

-- Guarda en el perfil el nivel de la profesión leído desde su ventana.
local function StoreRank(profID)
	local lr = Char.lastRank
	if not profID or not lr or lr.id ~= profID or not lr.rank or lr.rank <= 0 then return end
	local p = H.MyProfile()
	if not p then return end
	p.profs = p.profs or {}
	for _, pr in ipairs(p.profs) do
		if pr.id == profID then
			if pr.rank == lr.rank and pr.max == (lr.max or pr.max) then return end
			pr.rank, pr.max = lr.rank, lr.max or pr.max
			H.UpdateMyProfile({}, true)
			return
		end
	end
	p.profs[#p.profs + 1] = { id = profID, rank = lr.rank, max = lr.max or 0 }
	H.UpdateMyProfile({}, true)
end

local function StoreRecipes(profID, list)
	StoreRank(profID)
	if not profID or not list or #list == 0 or not IsInGuild() then return end
	table.sort(list)
	local str = table.concat(list, ",")
	local me = H.Me()
	local lr = Char.lastRank
	if lr and lr.id == profID and lr.rank then
		H.db.recipeScan = H.db.recipeScan or {}
		H.db.recipeScan[me .. ":" .. profID] = lr.rank
	end
	local g = H.G()
	local cur = g.recipes[me]
	local p = {}
	if cur and not cur.del and type(cur.p) == "table" then for k, v in pairs(cur.p) do p[k] = v end end
	if p[profID] == str then return end
	p[profID] = str
	H.Sync:Publish("recipes", me, { p = p })
	Char.InvalidateIndex()
	H.Print(L("Recetas de %s compartidas con el gremio (%d)."), D.PROF_BY_ID[profID] and D.PROF_BY_ID[profID].name or "?", #list)
end

local ScanTrade = H.Debounce(1.5, function()
	local id, list = ScanModern()
	if not id then id, list = ScanLegacyTrade() end
	StoreRecipes(id, list)
	if IsInGuild() then PublishMats() end
end)
local ScanCraft = H.Debounce(1.5, function()
	StoreRecipes(ScanLegacyCraft())
	if IsInGuild() then PublishMats() end
end)
H:On("TRADE_SKILL_SHOW", ScanTrade)
H:On("TRADE_SKILL_LIST_UPDATE", ScanTrade)
H:On("TRADE_SKILL_DATA_SOURCE_CHANGED", ScanTrade)
H:On("CRAFT_SHOW", ScanCraft)
H:On("CRAFT_UPDATE", ScanCraft)

-- Recetas aprendidas sin tener abierta la ventana de la profesión: se suman
-- solas a la lista ya compartida (la lista completa sólo la da el juego con la
-- ventana abierta, por eso hace falta abrirla una vez por profesión).
local function AddLearned(recipeID)
	recipeID = Plain(recipeID)
	local TS = C_TradeSkillUI
	if not recipeID or not IsInGuild() or not TS then return end
	local profID
	if TS.GetTradeSkillLineForRecipe then
		local ok, a, b, c = pcall(TS.GetTradeSkillLineForRecipe, recipeID)
		if ok then
			a, b, c = Plain(a), Plain(b), Plain(c)
			profID = (a and D.PROF_BY_ID[a] and a) or (c and D.PROF_BY_ID[c] and c) or (H.ProfIDFromName and H.ProfIDFromName(b))
		end
	end
	if not profID then return end
	local item
	if TS.GetRecipeSchematic then
		local ok, sch = pcall(TS.GetRecipeSchematic, recipeID, false)
		item = ok and type(sch) == "table" and Plain(sch.outputItemID)
	end
	local entry = tostring(item or -recipeID)
	local me = H.Me()
	local cur = H.G().recipes[me]
	local p = {}
	if cur and not cur.del and type(cur.p) == "table" then for k, v in pairs(cur.p) do p[k] = v end end
	local str = p[profID] or ""
	for id in str:gmatch("[^,]+") do if id == entry then return end end
	p[profID] = str == "" and entry or (str .. "," .. entry)
	H.Sync:Publish("recipes", me, { p = p })
	Char.InvalidateIndex()
end
H:On("NEW_RECIPE_LEARNED", AddLearned)

-- Profesiones con recetas (las de recolección no tienen lista que compartir).
Char.CRAFT_PROFS = { [171] = true, [164] = true, [333] = true, [202] = true, [165] = true, [186] = true, [197] = true, [185] = true, [129] = true }

-- Profesiones de un miembro que todavía no tienen recetas compartidas.
function Char.MissingRecipes(name)
	local pr = H.G().profiles[name]
	if type(pr) ~= "table" or pr.del then return {} end
	local rec = H.G().recipes[name]
	local have = (type(rec) == "table" and not rec.del and type(rec.p) == "table") and rec.p or {}
	local out = {}
	for _, x in ipairs(pr.profs or {}) do
		if Char.CRAFT_PROFS[x.id] and (x.rank or 0) > 0 and not (have[x.id] or have[tostring(x.id)]) then out[#out + 1] = x.id end
	end
	return out
end

-- Recordatorio propio: el juego sólo entrega la lista de recetas con la ventana
-- de la profesión abierta, así que se avisa (una vez por día) cuando falta
-- compartir alguna o cuando subió bastante de nivel desde la última lectura.
local function RecipeReminder()
	if not IsInGuild() or InCombatLockdown() then return end
	local me = H.Me()
	local today = date("%Y-%m-%d")
	H.db.recipeNag = H.db.recipeNag or {}
	if H.db.recipeNag[me] == today then return end
	local scan = H.db.recipeScan or {}
	local rec = H.G().recipes[me]
	local have = (type(rec) == "table" and not rec.del and type(rec.p) == "table") and rec.p or {}
	local names = {}
	for _, x in ipairs(H.ReadMyProfessions()) do
		if Char.CRAFT_PROFS[x.id] and (x.rank or 0) > 0 then
			local shared = have[x.id] or have[tostring(x.id)]
			local last = scan[me .. ":" .. x.id]
			if not shared or (last and x.rank - last >= 15) then
				names[#names + 1] = D.PROF_BY_ID[x.id] and D.PROF_BY_ID[x.id].name or "?"
			end
		end
	end
	if #names == 0 then return end
	H.db.recipeNag[me] = today
	H.Print(L("Abrí una vez la ventana de %s para que el gremio vea tus recetas actualizadas."), table.concat(names, ", "))
end
H:On("PLAYER_ENTERING_WORLD", function(isLogin, isReload)
	if isLogin or isReload then C_Timer.After(45, RecipeReminder) end
end)

-- Índice: objeto/hechizo -> fabricantes
local index
function Char.InvalidateIndex() index = nil end
H:On("GH_DATA_CHANGED", function(coll) if coll == "recipes" or coll == nil then index = nil end end)

function Char.Index()
	if index then return index end
	index = { byItem = {}, byProf = {} }
	for name, it in pairs(H.G().recipes) do
		if type(it) == "table" and not it.del and type(it.p) == "table" then
			for prof, str in pairs(it.p) do
				prof = tonumber(prof)
				local bp = index.byProf[prof]
				if not bp then bp = {}; index.byProf[prof] = bp end
				if type(str) == "string" then
					for id in str:gmatch("-?%d+") do
						id = tonumber(id)
						local list = index.byItem[id]
						if not list then
							list = { prof = prof }; index.byItem[id] = list
							bp[#bp + 1] = id
						end
						list[#list + 1] = name
					end
				end
			end
		end
	end
	return index
end

function Char.Crafters(id)
	local list = Char.Index().byItem[id]
	if not list then return nil end
	local copy = {}
	for i = 1, #list do copy[i] = list[i] end
	table.sort(copy, function(a, b)
		local oa, ob = H.roster[a] and H.roster[a].online, H.roster[b] and H.roster[b].online
		if (oa and true or false) ~= (ob and true or false) then return oa and true or false end
		return a < b
	end)
	return copy
end

-- Nombre de un objeto (o de un hechizo si el id es negativo); nil si no está en caché.
local askedName = {}   -- objetos ya pedidos al juego (una sola vez, no en cada actualización)
-- noRequest: sólo si el juego ya lo tiene en memoria (no lo pide al servidor).
function Char.ItemName(id, noRequest)
	if id < 0 then return C_Spell and C_Spell.GetSpellName and Plain(C_Spell.GetSpellName(-id)) end
	if noRequest and C_Item.IsItemDataCachedByID and not C_Item.IsItemDataCachedByID(id) then return nil end
	local n
	if C_Item.GetItemNameByID then n = C_Item.GetItemNameByID(id) end
	if not n then n = C_Item.GetItemInfo(id) end
	if not n and not askedName[id] and C_Item.RequestLoadItemDataByID then
		askedName[id] = true
		pcall(C_Item.RequestLoadItemDataByID, id)
	end
	return Plain(n)
end

function Char.ItemIcon(id)
	if id < 0 then return C_Spell and C_Spell.GetSpellTexture and Plain(C_Spell.GetSpellTexture(-id)) or "Interface\\Icons\\Trade_Engraving" end
	local icon = C_Item.GetItemIconByID and C_Item.GetItemIconByID(id)
	if not icon and C_Item.GetItemInfoInstant then icon = select(5, C_Item.GetItemInfoInstant(id)) end
	return icon or "Interface\\Icons\\INV_Misc_QuestionMark"
end

-- Abre una conversación (sin enviar nada) con un jugador.
function H.OpenWhisper(name)
	local short = name and name:gsub("%-" .. H.Realm() .. "$", "")
	if ChatFrameUtil and ChatFrameUtil.SendTell then ChatFrameUtil.SendTell(short)
	elseif ChatFrame_SendTell then ChatFrame_SendTell(short) end
end

-------------------------------------------------------------------------------
-- Reservas de botín ("jugador: objeto" por línea)
-------------------------------------------------------------------------------
local SR = {}
H.SR = SR

-- Separa una línea CSV respetando comillas ("a, b" queda junto).
local function CSVFields(line)
	local out, i, n = {}, 1, #line
	while i <= n + 1 do
		local c = line:sub(i, i)
		if c == '"' then
			local buf, j = {}, i + 1
			while j <= n do
				local ch = line:sub(j, j)
				if ch == '"' then
					if line:sub(j + 1, j + 1) == '"' then buf[#buf + 1] = '"'; j = j + 2
					else j = j + 1 break end
				else buf[#buf + 1] = ch; j = j + 1 end
			end
			out[#out + 1] = table.concat(buf)
			i = line:find(",", j, true) or (n + 2)
			i = i + 1
		else
			local k = line:find(",", i, true) or (n + 1)
			out[#out + 1] = line:sub(i, k - 1)
			i = k + 1
		end
	end
	return out
end

-- Planilla exportada de softres.it (encabezado "Item Name,Item ID,From,Raider Name,...").
-- Devuelve la lista en el formato de GuildHub ("Jugador: número" por línea) y cuántas
-- reservas leyó; nil si el texto no es esa planilla.
function SR.FromCSV(text)
	local lines = {}
	for line in (text or ""):gmatch("[^\r\n]+") do lines[#lines + 1] = line end
	if #lines == 0 then return nil end
	local head = CSVFields(lines[1])
	local col = {}
	for i, h in ipairs(head) do col[H.Trim(h):lower()] = i end
	local cItem, cId, cName = col["item name"], col["item id"], col["raider name"] or col["name"]
	if not (cName and (cId or cItem)) then return nil end
	local cClass, cSpec, cNote = col["raider class"] or col["class"], col["raider spec"] or col["spec"], col["raider note"] or col["note"]
	local out, n = {}, 0
	-- datos extra: meta.p[jugador] = "CLASE|Especialización"; meta.n["jugador|objeto"] = nota
	local meta = { p = {}, n = {} }
	for i = 2, #lines do
		local f = CSVFields(lines[i])
		local who = H.Trim(f[cName] or "")
		local id = cId and tonumber(H.Trim(f[cId] or ""))
		local item = id and tostring(id) or H.Trim(f[cItem] or "")
		if who ~= "" and item ~= "" then
			out[#out + 1] = who .. ": " .. item
			n = n + 1
			local class = cClass and H.Trim(f[cClass] or ""):upper():gsub("[%s_]", "") or ""
			local spec = cSpec and H.Trim(f[cSpec] or "") or ""
			if (class ~= "" or spec ~= "") and not meta.p[who] then meta.p[who] = class .. "|" .. spec:sub(1, 30) end
			local note = cNote and H.Trim(f[cNote] or "") or ""
			if note ~= "" then meta.n[who .. "|" .. item:lower()] = note:sub(1, 80) end
		end
	end
	return table.concat(out, "\n"), n, meta
end

-- Clase, especialización y nota de una reserva en una lista (lo que traía la planilla).
function SR.Info(list, player, item)
	local meta = type(list) == "table" and type(list.meta) == "table" and list.meta
	if not meta or not player then return nil end
	local class, spec
	local pc = type(meta.p) == "table" and meta.p[player]
	if type(pc) == "string" then class, spec = pc:match("^([^|]*)|(.*)$") end
	local note
	if item and type(meta.n) == "table" then note = meta.n[player .. "|" .. tostring(item):lower()] end
	if class == "" then class = nil end
	if spec == "" then spec = nil end
	return class, spec, note
end

-- Interpreta el texto de una lista: devuelve { {p = jugador, id = n|nil, n = "nombre"} }
function SR.Parse(text)
	if text and text:match("^%s*\"?[Ii]tem [Nn]ame") then text = SR.FromCSV(text) or text end
	local out = {}
	for line in (text or ""):gmatch("[^\r\n]+") do
		local player, rest = line:match("^%s*([^:%-,;\t]+)%s*[:%-,;\t]%s*(.+)$")
		if player and rest then
			player = H.Trim(player)
			for piece in rest:gmatch("[^,;]+") do
				piece = H.Trim(piece)
				local id = tonumber(piece:match("item:(%d+)") or piece:match("^(%d+)$"))
				local name = piece:match("%[(.-)%]") or (not id and piece) or nil
				if piece ~= "" then out[#out + 1] = { p = player, id = id, n = name and name:lower() } end
			end
		end
	end
	return out
end

-- ¿Puedo gestionar reservas? Editores del gremio, o el líder / un asistente del grupo.
function SR.CanManage()
	if H.CanEdit() then return true end
	if not IsInGroup() then return false end
	local ok1, lead = pcall(UnitIsGroupLeader, "player")
	local ok2, assist = pcall(UnitIsGroupAssistant, "player")
	return ((ok1 and Plain(lead)) or (ok2 and Plain(assist))) and true or false
end

-- ¿Ese jugador es líder o asistente de mi grupo?
local function IsGroupManager(name)
	if not name or not IsInGroup() then return false end
	if IsInRaid() then
		for i = 1, GetNumGroupMembers() do
			local n, rank = GetRaidRosterInfo(i)
			n = Plain(n)
			if n and H.FullName(n) == name then return (Plain(rank) or 0) > 0 end
		end
		return false
	end
	for i = 1, 4 do
		local u = "party" .. i
		local n = Plain(GetUnitName(u, true))
		if n and H.FullName(n) == name then
			local ok, lead = pcall(UnitIsGroupLeader, u)
			return ok and Plain(lead) and true or false
		end
	end
	return false
end

-- La lista activa de la guild (sin la recibida del grupo).
local function GuildActive()
	local best
	for key, l in pairs(H.G().sr) do
		if type(l) == "table" and not l.del and l.active and (not best or (l.ts or 0) > (best.ts or 0)) then best = l; best._key = key end
	end
	return best
end

local parsed, parsedKey
-- Lista activa: la de la guild o, si es más nueva, la que mandó el líder o un asistente
-- del grupo en el que estás (así la ven también los de la banda que no son del gremio).
function SR.Active()
	local best = GuildActive()
	local r = H.db.srRaid
	if r and type(r.text) == "string" and (not best or (r.ts or 0) > (best.ts or 0)) then
		best = r; best._key = "raid:" .. (r.k or "")
	end
	if not best then return nil end
	local k = best._key .. ":" .. (best.ts or 0)
	if parsedKey ~= k then parsed, parsedKey = SR.Parse(best.text), k end
	return best, parsed
end

-- Jugadores que reservaron un objeto en la lista activa.
function SR.Reservers(id)
	local list, entries = SR.Active()
	if not list then return nil end
	local name = id and Char.ItemName(id)
	name = name and name:lower()
	local out
	for _, e in ipairs(entries) do
		if (e.id and e.id == id) or (name and e.n and e.n == name) then
			out = out or {}
			out[#out + 1] = e.p
		end
	end
	return out, list
end

-------------------------------------------------------------------------------
-- La lista activa se comparte con el grupo (líder y asistentes la mandan; cada uno
-- con GuildHub la usa en las descripciones de los objetos, sea o no del gremio).
-------------------------------------------------------------------------------
function SR.Share()
	if not IsInGroup() or not SR.CanManage() then return end
	local ch = IsInRaid() and "RAID" or "PARTY"
	local l = GuildActive()
	local r = H.db.srRaid
	if not l and r and type(r.text) == "string" then
		-- la que recibí del grupo (por ejemplo, al reenviarla a los que entran)
		H.Comm:Send("SRA", { k = r.k, n = r.name, x = r.text, m = r.meta, ts = r.ts }, ch, nil, "LOW")
		return
	end
	if not l then
		H.Comm:Send("SRA", { off = true, ts = H.Now() }, ch, nil, "LOW")
		return
	end
	H.Comm:Send("SRA", { k = l._key, n = l.name, x = l.text, m = l.meta, ts = l.ts }, ch, nil, "LOW")
end

H.Comm:Register("SRA", function(sender, d, channel)
	if type(d) ~= "table" or (channel ~= "RAID" and channel ~= "PARTY") then return end
	if not (IsGroupManager(sender) or H.CanEdit(sender)) then return end
	local ts = tonumber(d.ts) or 0
	local cur = H.db.srRaid
	if cur and (cur.ts or 0) > ts then return end
	if d.off then
		if cur then H.db.srRaid = nil; H:Fire("GH_DATA_CHANGED", "sr") end
		return
	end
	if type(d.x) ~= "string" or #d.x > 60000 then return end
	H.db.srRaid = { k = tostring(d.k or ""), name = type(d.n) == "string" and d.n or nil, text = d.x,
		meta = type(d.m) == "table" and d.m or nil, ts = ts, by = sender }
	H:Fire("GH_DATA_CHANGED", "sr")
end)

-- A los que entran al grupo: la manda quien guardó la lista o el líder (no todos).
do
	local size = 0
	local shareSoon = H.Debounce(4, function()
		local l = GuildActive() or H.db.srRaid
		if not l then return end
		local ok, lead = pcall(UnitIsGroupLeader, "player")
		if l.by == H.Me() or (ok and Plain(lead)) then SR.Share() end
	end)
	H:On("GROUP_ROSTER_UPDATE", function()
		local n = GetNumGroupMembers() or 0
		if n > size and n > 1 and SR.CanManage() then shareSoon() end
		size = n
	end)
end

-------------------------------------------------------------------------------
-- Descripción emergente de objetos: fabricantes del gremio y reservas
-------------------------------------------------------------------------------
local MAX_RES = 8

-- Clase de quienes están en mi grupo, por nombre corto en minúsculas.
local function GroupClasses()
	local out = {}
	if not IsInGroup() then return out, false end
	if IsInRaid() then
		for i = 1, GetNumGroupMembers() do
			local n, _, _, _, _, file = GetRaidRosterInfo(i)
			n, file = Plain(n), Plain(file)
			if n then out[n:match("^[^-]+"):lower()] = file or true end
		end
	else
		for _, u in ipairs({ "player", "party1", "party2", "party3", "party4" }) do
			local n = Plain(GetUnitName(u, false))
			if n then
				local _, file = UnitClass(u)
				out[n:lower()] = Plain(file) or true
			end
		end
	end
	return out, true
end

-- Bloque de reservas: título con el nombre de la lista y un renglón por jugador,
-- con el color de su clase, su especialización y su nota. Los que no están en el
-- grupo salen en gris; vos, marcado.
local function ReserveLines(tt, id, res)
	local _, list = SR.Reservers(id)
	local name = Char.ItemName(id)
	name = name and name:lower()
	-- agrupar repetidos (el mismo jugador reservó dos veces el objeto)
	local order, count = {}, {}
	for _, p in ipairs(res) do
		if not count[p] then order[#order + 1] = p; count[p] = 0 end
		count[p] = count[p] + 1
	end
	local group, inGroup = GroupClasses()
	local me = (H.Short(H.Me()) or ""):lower()
	tt:AddLine(" ")
	local title = "|TInterface\\Buttons\\UI-GroupLoot-Dice-Up:14|t |cffff80ff" .. L("Reservas") .. "|r"
	local lname = list and list.name
	tt:AddDoubleLine(title, (lname and ("|cffaaaaaa" .. lname .. "|r  ") or "") .. "|cffffffff" .. #order .. "|r", 1, 1, 1, 1, 1, 1)
	for i = 1, math.min(MAX_RES, #order) do
		local p = order[i]
		local short = p:match("^[^-]+") or p
		local key = short:lower()
		local class, spec, note = SR.Info(list, p, id)
		if not note and name then _, _, note = SR.Info(list, p, name) end
		local r = H.roster and (H.roster[p] or H.roster[H.FullName(p)])
		local file = (r and r.class) or (type(group[key]) == "string" and group[key])
			or (class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class:upper()] and class:upper())
		local away = inGroup and not group[key]
		local label = away and ("|cff777777" .. short .. "|r") or (file and H.ColorName(short, file) or ("|cffffffff" .. short .. "|r"))
		if key == me then label = "|TInterface\\RaidFrame\\ReadyCheck-Ready:12|t " .. label end
		if count[p] > 1 then label = label .. " |cffff80ffx" .. count[p] .. "|r" end
		local right = spec and ("|cffaaaaaa" .. spec .. "|r") or ""
		tt:AddDoubleLine("   " .. label, right, 1, 1, 1, 1, 1, 1)
		if note and note ~= "" then tt:AddLine("      |cffffd100\"" .. note .. "\"|r", 1, 1, 1, true) end
	end
	if #order > MAX_RES then
		tt:AddLine("   " .. L("|cff888888y %d más|r"):format(#order - MAX_RES), 1, 1, 1)
	end
end

local function Decorate(tt, id)
	id = Plain(id)
	if type(id) ~= "number" or not H.db then return end
	-- fabricantes sólo del gremio; reservas también de la banda (aunque no seas del gremio)
	local crafters = H.db.tipCraft ~= false and IsInGuild() and Char.Crafters(id)
	local res = H.db.tipRes ~= false and SR.Reservers(id)
	local bis = H.db.tipBis ~= false and IsInGuild() and H.Bis and H.Bis.Who(id)
	if not crafters and not res and not bis then return end
	if bis then H.Bis.TooltipLines(tt, id) end
	if crafters then
		local names = {}
		for i = 1, math.min(4, #crafters) do
			local n = crafters[i]
			local r = H.roster[n]
			names[i] = (r and r.online) and H.ColorName(n, r.class) or ("|cff888888" .. H.Short(n) .. "|r")
		end
		local more = #crafters > 4 and (" +" .. (#crafters - 4)) or ""
		tt:AddLine(L("|cffd4a017Lo fabrica:|r ") .. table.concat(names, ", ") .. more, 1, 1, 1, true)
	end
	if res then ReserveLines(tt, id, res) end
	tt:Show()
end

if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Item then
	TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tt, data)
		if tt ~= GameTooltip and tt ~= ItemRefTooltip then return end
		if type(data) ~= "table" then return end
		local ok, err = pcall(Decorate, tt, data.id)
		if not ok then geterrorhandler()(err) end
	end)
else
	local function Hook(tt)
		local _, link = tt:GetItem()
		link = Plain(link)
		local id = link and tonumber(link:match("item:(%d+)"))
		if id then pcall(Decorate, tt, id) end
	end
	GameTooltip:HookScript("OnTooltipSetItem", Hook)
	if ItemRefTooltip then ItemRefTooltip:HookScript("OnTooltipSetItem", Hook) end
end
H.LT(Char.SLOTS); H.LT(Char.STATS); H.LT(Char.COMBAT); H.LT(Char.RESIST)

-- Especialización de un miembro: la que declaró en «Mi perfil» o, si no la declaró (o no
-- usa GuildHub), la calculada con sus talentos. Devuelve principal, secundaria, calculada.
function H.SpecOf(name, class)
	local p = H.G().profiles[name]
	if p and p.del then p = nil end
	if p and p.main then return p.main, p.off, false end
	local seen = Char.SeenSpec(name)
	if seen then return seen, p and p.off or nil, false end
	class = class or (p and p.class) or (H.roster[name] and H.roster[name].class)
	local i = H.G().insp[name]
	if i and i.del then i = nil end
	local tal = (p and p.tal) or (i and i.tal)
	local tal2 = (p and p.tal2) or (i and i.tal2)
	if not tal and i then tal = i.tal end
	class = class or (i and i.class)
	local main, off = Char.InferSpec(class, tal, tal2)
	if main then return main, (p and p.off) or off, true end
	return nil, p and p.off or nil, false
end

-- Limpieza única: fotos del historial de equipo que salieron incompletas por una lectura
-- fallida (casi todo «vacío» de golpe) se descartan, y su ítem de nivel con ellas.
H:On("GH_READY", function()
	C_Timer.After(20, function()
		if not H.db or H.db.gearFix1 then return end
		for _, g in pairs(H.db.guilds or {}) do
			for _, log in pairs(type(g) == "table" and g.gearlog or {}) do
				local keep, best = {}, 0
				for _, e in ipairs(log) do
					local n = Char.GearCount(e.g)
					if not (best >= 8 and n < best * 0.6) then keep[#keep + 1] = e; best = math.max(best, n) end
				end
				if #keep < #log then
					wipe(log)
					for k, e in ipairs(keep) do log[k] = e end
				end
			end
		end
		H.db.gearFix1 = true
		H:Fire("GH_DATA_CHANGED", "gearlog")
	end)
end)

-- Qué tiene puesto alguien en la(s) ranura(s) donde iría un objeto: { {id, ench, slot}, ... }.
-- Para vos se lee en vivo; para los demás, de su ficha o de la última inspección.
-- Devuelve nil si no sabemos su equipo (o el objeto no se equipa, como las fichas).
local LOC_SLOTS = {
	INVTYPE_HEAD = { 1 }, INVTYPE_NECK = { 2 }, INVTYPE_SHOULDER = { 3 }, INVTYPE_CHEST = { 5 }, INVTYPE_ROBE = { 5 },
	INVTYPE_WAIST = { 6 }, INVTYPE_LEGS = { 7 }, INVTYPE_FEET = { 8 }, INVTYPE_WRIST = { 9 }, INVTYPE_HAND = { 10 },
	INVTYPE_FINGER = { 11, 12 }, INVTYPE_TRINKET = { 13, 14 }, INVTYPE_CLOAK = { 15 },
	INVTYPE_WEAPON = { 16, 17 }, INVTYPE_2HWEAPON = { 16 }, INVTYPE_WEAPONMAINHAND = { 16 },
	INVTYPE_WEAPONOFFHAND = { 17 }, INVTYPE_SHIELD = { 17 }, INVTYPE_HOLDABLE = { 17 },
	INVTYPE_RANGED = { 18 }, INVTYPE_RANGEDRIGHT = { 18 }, INVTYPE_THROWN = { 18 }, INVTYPE_RELIC = { 18 },
}
Char.LOC_SLOTS = LOC_SLOTS

function Char.EquippedFor(name, itemID)
	itemID = tonumber(itemID)
	if not itemID or not C_Item.GetItemInfoInstant then return nil end
	local _, _, _, loc = C_Item.GetItemInfoInstant(itemID)
	local slots = loc and LOC_SLOTS[loc]
	if not slots then return nil end
	local out = {}
	if name == H.Me() then
		for _, s in ipairs(slots) do
			local link = Plain(GetInventoryItemLink("player", s))
			local id, ench = link and link:match("item:(%d+):(%d*)")
			if id then out[#out + 1] = { id = tonumber(id), ench = tonumber(ench) or 0, slot = s, link = link } end
		end
		return out
	end
	local gear = Char.GearOf(name)
	if not gear then return nil end
	local want = {}
	for _, s in ipairs(slots) do want[s] = true end
	for slot, id, ench in gear:gmatch("(%d+):(%d+):(%d+)") do
		slot = tonumber(slot)
		if want[slot] then out[#out + 1] = { id = tonumber(id), ench = tonumber(ench) or 0, slot = slot } end
	end
	table.sort(out, function(a, b) return a.slot < b.slot end)
	return out
end

-------------------------------------------------------------------------------
-- Especialización en vivo de quienes no usan GuildHub. Muchos addons comparten la
-- especialización del jugador por un canal común ("LibSpec"): lo escuchamos y, cuando
-- entra alguien al grupo de quien no la sabemos, pedimos que la reenvíen. Una vez por
-- sesión se pide también en la hermandad. Sólo se guarda la especialización.
-------------------------------------------------------------------------------
local SPEC_PREFIX = "LibSpec"
local SPEC_MAXAGE = 30 * 86400
local SPEC_GROUP = {
	[11650] = "arms", [11657] = "fury", [11670] = "prot",               -- guerrero
	[11486] = "holy", [11541] = "prot", [11559] = "ret",                -- paladín
	[11372] = "bm", [11371] = "mm", [11370] = "sv",                     -- cazador
	[11580] = "assa", [11573] = "combat", [11572] = "sub",              -- pícaro
	[11608] = "disc", [11615] = "holy", [11622] = "shadow",             -- sacerdote
	[11326] = "ele", [11363] = "enh", [11362] = "resto",                -- chamán
	[11582] = "arcane", [11594] = "fire", [11601] = "frost",            -- mago
	[11629] = "affli", [11636] = "demo", [11637] = "destro",            -- brujo
	[11328] = "balance", [11347] = "feral", [11340] = "resto",          -- druida
}

function Char.SeenSpec(name)
	local e = name and H.db and H.db.specSeen and H.db.specSeen[name]
	if e and H.Now() - (e.t or 0) < SPEC_MAXAGE then return e.s end
end

local SPEC_CHANNELS = { RAID = true, PARTY = true, INSTANCE_CHAT = true, GUILD = true }
H:On("CHAT_MSG_ADDON", function(prefix, msg, channel, sender)
	if Plain(prefix) ~= SPEC_PREFIX then return end
	msg, channel = Plain(msg), Plain(channel)
	if type(msg) ~= "string" or not SPEC_CHANNELS[channel] then return end
	local id, rest = msg:match("^(%d+),(.*)$")
	local key = id and SPEC_GROUP[tonumber(id)]
	if not key then return end
	-- druida feral: el rol viene al final (",TANK" o ",DAMAGER"); sin rol es oso
	if key == "feral" then key = rest:find(",DAMAGER$") and "cat" or "bear" end
	local name = H.FullName(sender)
	if not name or not H.db then return end
	H.db.specSeen = H.db.specSeen or {}
	local old = H.db.specSeen[name]
	H.db.specSeen[name] = { s = key, t = H.Now() }
	if not old or old.s ~= key then H:Fire("GH_SPEC_SEEN", name) end
end)

local function AskSpecs(channel)
	if H.MessagingLocked() or H.CombatRestricted() then return false end
	local ok = pcall(C_ChatInfo.SendAddonMessage, SPEC_PREFIX, "R", channel)
	return ok
end

-- ¿Hay alguien en el grupo de quien no sabemos la especialización (o es vieja)?
local function GroupNeedsSpecs()
	local n = IsInRaid() and GetNumGroupMembers() or 4
	for i = 1, n do
		local unit = IsInRaid() and ("raid" .. i) or ("party" .. i)
		local name = UnitExists(unit) and H.UnitFullName(unit)
		if name and name ~= H.Me() then
			local e = H.db.specSeen and H.db.specSeen[name]
			if not e or H.Now() - (e.t or 0) > 3600 then return true end
		end
	end
	return false
end

local lastAsk = 0
H:On("GROUP_ROSTER_UPDATE", H.Debounce(5, function()
	if not H.db or not IsInGroup() or GetTime() - lastAsk < 60 then return end
	if GroupNeedsSpecs() and AskSpecs("RAID") then lastAsk = GetTime() end
end))

H:On("GH_DB_READY", function()
	if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
		pcall(C_ChatInfo.RegisterAddonMessagePrefix, SPEC_PREFIX)
	end
	-- limpieza de las viejas
	for name, e in pairs(H.db.specSeen or {}) do
		if type(e) ~= "table" or H.Now() - (e.t or 0) > SPEC_MAXAGE then H.db.specSeen[name] = nil end
	end
end)

H:On("GH_READY", function()
	C_Timer.After(45, function()
		if IsInGuild() then AskSpecs("GUILD") end
	end)
end)
