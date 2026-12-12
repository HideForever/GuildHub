-- GuildHub :: historial de botín (quién se lleva qué)
-- Fuentes: el historial de tiradas del cliente (C_LootHistory) y, como respaldo
-- para el maestro despojador, las líneas de botín del chat.
local _, H = ...
local Plain = H.Plain
local Loot = {}
H.Loot = Loot

local function ItemID(link)
	return link and tonumber(link:match("item:(%d+)"))
end

local function Quality(link)
	local id = ItemID(link)
	if id and C_Item and C_Item.GetItemQualityByID then
		local ok, q = pcall(C_Item.GetItemQualityByID, id)
		if ok and q then return q end
	end
	local _, _, q = C_Item.GetItemInfo(link)
	return q
end

local function CurrentZone()
	local _, instanceType = IsInInstance()
	return Plain((GetInstanceInfo())), instanceType
end

local lastBoss, lastBossTime
H:On("ENCOUNTER_END", function(_, name, _, _, success)
	if Plain(success) == 1 or Plain(success) == true then
		lastBoss, lastBossTime = Plain(name), GetTime()
	end
end)

local recentKeys = {}

-- ¿Se registra botín en este tipo de instancia? Bandas y mazmorras (se filtran en Botín).
local function Wanted(instanceType)
	return instanceType == "raid" or instanceType == "party"
end

local function Record(link, winner, class, extra, ctx)
	local id = ItemID(link)
	if not id or not winner then return end
	local q = Quality(link)
	if q and q < (H.db.lootMinQuality or 3) then return end
	local zone, instanceType = CurrentZone()
	if ctx then zone, instanceType = ctx.zone, ctx.itype end
	if not Wanted(instanceType) then return end
	local now = H.Now()
	local key = ("%d:%s:%d"):format(id, winner, math.floor(now / 120))
	-- evita duplicar la misma entrega vista por dos fuentes
	local dupKey = id .. winner
	if recentKeys[dupKey] and now - recentKeys[dupKey] < 180 then return end
	recentKeys[dupKey] = now
	local rec = {
		id = key, item = link, iid = id, q = q, w = winner, c = class,
		zone = zone, kind = instanceType, boss = (lastBossTime and GetTime() - lastBossTime < 600) and lastBoss or nil,
		at = now,
	}
	if extra then for k, v in pairs(extra) do rec[k] = v end end
	rec.core = H.RaidLog and H.RaidLog.DetectCore and H.RaidLog.DetectCore({}) or nil
	if H.CanEdit() then
		H.Sync:Publish("loot", key, rec)
	else
		rec.by = H.Me()
		H.G().loot[key] = rec
		H:Fire("GH_DATA_CHANGED", "loot", key)
	end
end

-- Entrega decidida por el consejo de botín: queda clasificada (principal, secundaria...)
-- y con la respuesta como nota.
function Loot.RecordAward(link, winner, class, assign, why)
	Record(link, winner, class, { a = assign, note = why, src = "council" })
end

local STATE_NAME = { [0] = "Necesidad", [1] = "Necesidad (sec.)", [2] = "Transfig.", [3] = "Codicia", [4] = "-", [5] = "Paso" }
Loot.STATE_NAME = STATE_NAME

-- Tiradas del juego. Dentro de la instancia los datos pueden llegar ocultos o sin ganador
-- todavía: esas entregas quedan pendientes y se reintentan unos minutos.
local done, pending = {}, {}

local function TryDrop(encounterID, lootListKey, ctx)
	local k = encounterID .. ":" .. lootListKey
	if done[k] then return true end
	if not C_LootHistory or not C_LootHistory.GetSortedInfoForDrop then return true end
	local ok, drop = pcall(C_LootHistory.GetSortedInfoForDrop, encounterID, lootListKey)
	if not ok or type(drop) ~= "table" then return false end
	local w = drop.winner
	if not w then return false end
	local link = Plain(drop.itemHyperlink)
	local name = H.FullName(Plain(w.playerName))
	if not link or not name then return false end
	done[k] = true
	local info = C_LootHistory.GetInfoForEncounter and select(2, pcall(C_LootHistory.GetInfoForEncounter, encounterID))
	local boss = type(info) == "table" and Plain(info.encounterName) or nil
	Record(link, name, Plain(w.playerClass), { roll = Plain(w.roll), st = Plain(w.state), boss = boss }, ctx)
	return true
end

local ticking = false
local function RetryPending()
	local left = false
	local now = GetTime()
	for k, p in pairs(pending) do
		if TryDrop(p.enc, p.key, p.ctx) or now - p.since > 900 then pending[k] = nil else left = true end
	end
	if left then C_Timer.After(5, RetryPending) else ticking = false end
end

local function Queue(encounterID, lootListKey)
	local zone, itype = CurrentZone()
	if not Wanted(itype) then return end
	local ctx = { zone = zone, itype = itype }
	if TryDrop(encounterID, lootListKey, ctx) then return end
	local k = encounterID .. ":" .. lootListKey
	pending[k] = pending[k] or { enc = encounterID, key = lootListKey, ctx = ctx, since = GetTime() }
	if not ticking then ticking = true; C_Timer.After(5, RetryPending) end
end

H:On("LOOT_HISTORY_UPDATE_DROP", function(encounterID, lootListKey)
	encounterID, lootListKey = Plain(encounterID), Plain(lootListKey)
	if not encounterID or not lootListKey then return end
	Queue(encounterID, lootListKey)
end)

-- Además, al terminar un jefe se repasan sus objetos (por si no llegó el aviso de cada tirada).
local function ScanEncounter(encounterID)
	if not C_LootHistory or not C_LootHistory.GetSortedDropsForEncounter then return end
	local ok, drops = pcall(C_LootHistory.GetSortedDropsForEncounter, encounterID)
	if not ok or type(drops) ~= "table" then return end
	for _, d in ipairs(drops) do
		local key = type(d) == "table" and Plain(d.lootListID)
		if key then Queue(encounterID, key) end
	end
end
H:On("ENCOUNTER_END", function(encounterID)
	encounterID = Plain(encounterID)
	if not encounterID then return end
	for _, delay in ipairs({ 5, 30, 90 }) do C_Timer.After(delay, function() ScanEncounter(encounterID) end) end
end)

-- Respaldo: "X recibe botín: [objeto]."
local PAT_OTHER, PAT_SELF, PAT_OTHER_MULTI, PAT_SELF_MULTI
H:On("GH_DB_READY", function()
	PAT_OTHER = H.FormatToPattern(LOOT_ITEM)
	PAT_SELF = H.FormatToPattern(LOOT_ITEM_SELF)
	PAT_OTHER_MULTI = H.FormatToPattern(LOOT_ITEM_MULTIPLE)
	PAT_SELF_MULTI = H.FormatToPattern(LOOT_ITEM_SELF_MULTIPLE)
end)

H:On("CHAT_MSG_LOOT", function(text)
	text = Plain(text)
	if not text or not IsInGroup() then return end
	local who, link
	if PAT_OTHER_MULTI then who, link = text:match(PAT_OTHER_MULTI) end
	if not who and PAT_OTHER then who, link = text:match(PAT_OTHER) end
	if not who then
		if PAT_SELF_MULTI then link = text:match(PAT_SELF_MULTI) end
		if not link and PAT_SELF then link = text:match(PAT_SELF) end
		if link then who = H.Me() end
	else
		who = H.FullName(who)
	end
	if not who or not link or not link:find("|Hitem:", 1, true) then return end
	local class
	local r = H.roster[who]
	if r then class = r.class elseif who == H.Me() then class = select(2, UnitClass("player")) end
	Record(link, who, class, { src = "chat" })
end)

-------------------------------------------------------------------------------
-- Edición (oficiales): nota y tipo de asignación (principal / secundaria / etc.)
-------------------------------------------------------------------------------
function Loot.Edit(key, changes)
	local cur = H.G().loot[key]
	if not cur then return end
	local copy = H.CopyTable(cur)
	for k, v in pairs(changes) do copy[k] = v end
	if H.CanEdit() then
		copy.ts = H.Now()
		H.Sync:Publish("loot", key, copy)
	else
		H.G().loot[key] = copy
		H:Fire("GH_DATA_CHANGED", "loot", key)
	end
end

-- Banda o mazmorra; las entregas viejas sin tipo se deducen de los jefes de la misma zona.
function Loot.Kind(r)
	return r.kind or H.RaidLog.ZoneKind(r.zone) or "raid"
end

function Loot.List(filter)
	local out = {}
	for key, r in pairs(H.G().loot) do
		if type(r) == "table" and not r.del and r.item then
			r.id = r.id or key
			-- apellido separado como si fuera el reino ("Beer-Wizard" » "Beer Wizard")
			if r.w and r.w:find("-", 1, true) then
				local spaced = r.w:gsub("%-", " ", 1)
				if H.roster and H.roster[spaced] then r.w = spaced end
			end
			if not filter or filter(r) then out[#out + 1] = r end
		end
	end
	table.sort(out, function(a, b) return (a.at or a.ts or 0) > (b.at or b.ts or 0) end)
	return out
end
H.LT(STATE_NAME)
