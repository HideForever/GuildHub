-- GuildHub :: listas BiS (lo mejor para cada uno) compartidas con el gremio
-- Cada uno arma su lista de objetos marcados como BiS o como mejora. Se comparte con el
-- gremio y en el cartel de cada objeto se ve quién lo busca. Lo que alguien ya recibió
-- (según el historial de botín) se marca como conseguido.
local _, H = ...
local L = H.L
local Plain = H.Plain

local Bis = {}
H.Bis = Bis
Bis.MAX = 80

local SLOT_ORDER = {
	INVTYPE_HEAD = 1, INVTYPE_NECK = 2, INVTYPE_SHOULDER = 3, INVTYPE_CLOAK = 4, INVTYPE_CHEST = 5, INVTYPE_ROBE = 5,
	INVTYPE_WRIST = 6, INVTYPE_HAND = 7, INVTYPE_WAIST = 8, INVTYPE_LEGS = 9, INVTYPE_FEET = 10, INVTYPE_FINGER = 11,
	INVTYPE_TRINKET = 12, INVTYPE_2HWEAPON = 13, INVTYPE_WEAPON = 13, INVTYPE_WEAPONMAINHAND = 13, INVTYPE_WEAPONOFFHAND = 14,
	INVTYPE_SHIELD = 14, INVTYPE_HOLDABLE = 14, INVTYPE_RANGED = 15, INVTYPE_RANGEDRIGHT = 15, INVTYPE_THROWN = 15, INVTYPE_RELIC = 15,
}
function Bis.SlotOf(id)
	local loc = C_Item.GetItemInfoInstant and select(4, C_Item.GetItemInfoInstant(id))
	loc = Plain(loc)
	return SLOT_ORDER[loc] or 99, loc and _G[loc] or nil
end

local function Entry(name)
	local e = H.G().bis[name]
	if type(e) ~= "table" or e.del or type(e.items) ~= "table" then return nil end
	return e
end

-- Mi lista (copia ordenada por ranura).
function Bis.Mine()
	local e = Entry(H.Me())
	local out = {}
	for _, it in ipairs(e and e.items or {}) do out[#out + 1] = { id = it.id, n = it.n, k = it.k } end
	table.sort(out, function(a, b)
		local sa, sb = Bis.SlotOf(a.id), Bis.SlotOf(b.id)
		if sa ~= sb then return sa < sb end
		if a.k ~= b.k then return a.k == "b" end
		return (a.n or "") < (b.n or "")
	end)
	return out
end

local function Save(items)
	local clean = {}
	for i, it in ipairs(items) do
		if i > Bis.MAX then break end
		clean[#clean + 1] = { id = it.id, n = it.n, k = it.k == "u" and "u" or "b" }
	end
	H.Sync:Publish("bis", H.Me(), { items = clean, class = select(2, UnitClass("player")) })
end

function Bis.Add(id, name, kind)
	id = tonumber(id)
	if not id then return end
	local items = Bis.Mine()
	for _, it in ipairs(items) do if it.id == id then return false end end
	if #items >= Bis.MAX then H.Print(L("Tu lista BiS ya tiene %d objetos."), Bis.MAX) return false end
	if not name or name:find("^#") then name = C_Item.GetItemNameByID and Plain(C_Item.GetItemNameByID(id)) or name end
	items[#items + 1] = { id = id, n = name, k = kind or "b" }
	Save(items)
	return true
end

function Bis.Remove(id)
	local items, out = Bis.Mine(), {}
	for _, it in ipairs(items) do if it.id ~= id then out[#out + 1] = it end end
	Save(out)
end

function Bis.Toggle(id)
	local items = Bis.Mine()
	for _, it in ipairs(items) do if it.id == id then it.k = it.k == "u" and "b" or "u" end end
	Save(items)
end

function Bis.Has(id)
	for _, it in ipairs(Bis.Mine()) do if it.id == id then return it.k end end
end

-- Índices: objeto → quiénes lo buscan; jugador+objeto → ya lo recibió.
local byItem, gotSet
H:On("GH_DATA_CHANGED", function(coll)
	if coll == "bis" or coll == nil then byItem = nil end
	if coll == "loot" or coll == nil then gotSet = nil end
end)

local function Got()
	if gotSet then return gotSet end
	gotSet = {}
	for _, r in pairs(H.G().loot or {}) do
		if type(r) == "table" and not r.del and r.w and r.iid then gotSet[r.w .. "|" .. r.iid] = true end
	end
	return gotSet
end
function Bis.Got(name, id) return Got()[name .. "|" .. id] or false end

local function Index()
	if byItem then return byItem end
	byItem = {}
	for name, e in pairs(H.G().bis or {}) do
		if type(e) == "table" and not e.del and type(e.items) == "table" then
			for _, it in ipairs(e.items) do
				local id = tonumber(it.id)
				if id then
					local t = byItem[id]
					if not t then t = { id = id, n = it.n, b = {}, u = {} }; byItem[id] = t end
					if it.k == "u" then t.u[#t.u + 1] = name else t.b[#t.b + 1] = name end
					t.n = t.n or it.n
				end
			end
		end
	end
	for _, t in pairs(byItem) do table.sort(t.b); table.sort(t.u) end
	return byItem
end

-- Quiénes buscan un objeto: { b = {nombres}, u = {nombres} } o nil.
function Bis.Who(id) return Index()[id] end

-- Todos los objetos buscados por el gremio.
function Bis.All()
	local out = {}
	for _, t in pairs(Index()) do out[#out + 1] = t end
	return out
end

-- Líneas para el cartel del objeto.
local function Names(list, id)
	local parts = {}
	for i, n in ipairs(list) do
		if i > 6 then parts[#parts + 1] = ("+%d"):format(#list - 6) break end
		local r = H.roster[n]
		local e = H.G().bis[n]
		local class = (r and r.class) or (e and e.class)
		local s = class and H.ColorName(n, class) or H.Short(n)
		if Bis.Got(n, id) then s = "|cff888888" .. H.Short(n) .. "|r|TInterface\\RaidFrame\\ReadyCheck-Ready:11|t" end
		parts[#parts + 1] = s
	end
	return table.concat(parts, ", ")
end
function Bis.TooltipLines(tt, id)
	local w = Bis.Who(id)
	if not w then return false end
	if #w.b > 0 then tt:AddLine(L("|cff40ff40BiS:|r ") .. Names(w.b, id), 1, 1, 1, true) end
	if #w.u > 0 then tt:AddLine(L("|cff80c0ffMejora:|r ") .. Names(w.u, id), 1, 1, 1, true) end
	return true
end

-- Objetos del equipo de un texto exportado por WowSims (JSON). Se buscan los "id" dentro de
-- la lista "items" del equipo; si no hay JSON, valen enlaces de objetos o números sueltos.
function Bis.ParseSims(text)
	text = text or ""
	local ids, seen = {}, {}
	local function Put(id)
		id = tonumber(id)
		if id and id > 0 and not seen[id] then seen[id] = true; ids[#ids + 1] = id end
	end
	local s = text:find('"items"%s*:%s*%[')
	if s then
		local open = text:find("%[", s)
		local depth, i, stop = 0, open, #text
		while i <= #text do
			local c = text:sub(i, i)
			if c == "[" then depth = depth + 1 elseif c == "]" then depth = depth - 1; if depth == 0 then stop = i break end end
			i = i + 1
		end
		local block = text:sub(open, stop)
		for id in block:gmatch('"id"%s*:%s*(%d+)') do Put(id) end
	end
	if #ids == 0 then
		for id in text:gmatch("item:(%d+)") do Put(id) end
	end
	if #ids == 0 then
		for id in text:gmatch("%f[%d](%d%d%d%d+)%f[%D]") do Put(id) end
	end
	return ids
end

-- Agrega varios de una vez (una sola publicación). replace: vacía la lista antes.
-- Devuelve agregados, repetidos.
function Bis.Import(ids, kind, replace)
	local items = replace and {} or Bis.Mine()
	local have = {}
	for _, it in ipairs(items) do have[it.id] = true end
	local added, dup = 0, 0
	for _, id in ipairs(ids) do
		if have[id] then dup = dup + 1
		elseif #items < Bis.MAX then
			have[id] = true
			local f = H.FindItems and H.FindItems(tostring(id), 1)[1]
			local n = f and f.n and not f.n:find("^#") and f.n or nil
			items[#items + 1] = { id = id, n = n, k = kind or "b" }
			added = added + 1
			if C_Item.RequestLoadItemDataByID and not items[#items].n then pcall(C_Item.RequestLoadItemDataByID, id) end
		end
	end
	Save(items)
	return added, dup
end
