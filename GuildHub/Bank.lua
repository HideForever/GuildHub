-- GuildHub :: banco del gremio
--   * libro de movimientos de objetos y oro (el servidor guarda sólo los últimos
--     25 por pestaña; GuildHub los acumula sin límite)
--   * oro del banco a lo largo del tiempo (una foto por día)
--   * contenido de cada pestaña visible
-- Se lee cada vez que alguien con GuildHub abre el banco. Los editores lo
-- comparten con el gremio; los demás lo guardan sólo en su PC.
local _, H = ...
local Plain = H.Plain

local Bank = {}
H.Bank = Bank

local MONEY_TAB = (MAX_GUILDBANK_TABS or 8) + 1
local SLOTS = MAX_GUILDBANK_SLOTS_PER_TAB or 98

Bank.TYPE = {
	deposit = { text = "Depósito", color = "40ff40" },
	withdraw = { text = "Retiro", color = "ff6040" },
	move = { text = "Movido", color = "c0c0c0" },
	repair = { text = "Reparación", color = "ffa040" },
	withdrawForTab = { text = "Compra de pestaña", color = "ffd100" },
	buyTab = { text = "Compra de pestaña", color = "ffd100" },
	depositSummary = { text = "Aporte automático", color = "80ff80" },
}

local isOpen = false

local function AgoToTime(y, mo, d, h)
	local hours = (((Plain(y) or 0) * 365 + (Plain(mo) or 0) * 30 + (Plain(d) or 0)) * 24 + (Plain(h) or 0))
	return H.Now() - hours * 3600
end

-- Guarda elementos (compartidos si soy editor)
local function Store(items)
	if not next(items) then return end
	if H.CanEdit() then
		H.Sync:PublishMany("bank", items)
	else
		local g = H.G()
		for k, v in pairs(items) do v.ts = v.ts or H.Now(); v.by = v.by or H.Me(); g.bank[k] = v end
		H:Fire("GH_DATA_CHANGED", "bank")
	end
end

-------------------------------------------------------------------------------
-- Lectura de los registros
-------------------------------------------------------------------------------
local function ReadItemLog(tab)
	if not GetNumGuildBankTransactions then return {} end
	local out, seen = {}, {}
	local bank = H.G().bank
	for i = 1, (GetNumGuildBankTransactions(tab) or 0) do
		local typ, name, link, count, tab1, tab2, y, mo, d, h = GetGuildBankTransaction(tab, i)
		typ, name, link = Plain(typ), Plain(name), Plain(link)
		if typ and name then
			local t = AgoToTime(y, mo, d, h)
			local iid = link and tonumber(link:match("item:(%d+)")) or 0
			local sig = ("%s|%s|%d|%d|%d"):format(typ, name, iid, Plain(count) or 0, tab)
			seen[sig] = (seen[sig] or 0) + 1
			local key = ("I:%s|%d|%d"):format(sig, math.floor(t / 3600), seen[sig])
			if not bank[key] then
				out[key] = { k = "i", ty = typ, w = H.FullName(name), it = link, c = Plain(count), tab = tab,
					t1 = Plain(tab1), t2 = Plain(tab2), t = t }
			end
		end
	end
	return out
end

local function ReadMoneyLog()
	if not GetNumGuildBankMoneyTransactions then return {} end
	local out, seen = {}, {}
	local bank = H.G().bank
	for i = 1, (GetNumGuildBankMoneyTransactions() or 0) do
		local typ, name, amount, y, mo, d, h = GetGuildBankMoneyTransaction(i)
		typ, name, amount = Plain(typ), Plain(name), Plain(amount)
		if typ and amount then
			local t = AgoToTime(y, mo, d, h)
			local sig = ("%s|%s|%d"):format(typ, name or "?", amount)
			seen[sig] = (seen[sig] or 0) + 1
			local key = ("M:%s|%d|%d"):format(sig, math.floor(t / 3600), seen[sig])
			if not bank[key] then
				out[key] = { k = "m", ty = typ, w = name and H.FullName(name), amt = amount, t = t }
			end
		end
	end
	return out
end

local function ReadTab(tab)
	if not GetGuildBankItemLink then return nil end
	local name, icon, viewable = GetGuildBankTabInfo(tab)
	if not Plain(viewable) then return nil end
	local parts, counts = {}, {}
	for slot = 1, SLOTS do
		local link = Plain(GetGuildBankItemLink(tab, slot))
		local id = link and tonumber(link:match("item:(%d+)"))
		if id then
			local _, count = GetGuildBankItemInfo(tab, slot)
			counts[id] = (counts[id] or 0) + (Plain(count) or 1)
		end
	end
	for id, c in pairs(counts) do parts[#parts + 1] = id .. ":" .. c end
	table.sort(parts)
	return { k = "t", tab = tab, name = Plain(name), icon = Plain(icon), items = table.concat(parts, ","), t = H.Now() }
end

local function Snapshot()
	if not isOpen then return end
	local items = {}
	-- oro (una foto por día)
	local money = GetGuildBankMoney and Plain(GetGuildBankMoney())
	if money then
		local key = "G:" .. date("%Y%m%d")
		local cur = H.G().bank[key]
		if not cur or cur.v ~= money then items[key] = { k = "g", v = money, t = H.Now() } end
	end
	for k, v in pairs(ReadMoneyLog()) do items[k] = v end
	local nTabs = GetNumGuildBankTabs and GetNumGuildBankTabs() or 0
	for tab = 1, nTabs do
		for k, v in pairs(ReadItemLog(tab)) do items[k] = v end
		local contents = ReadTab(tab)
		if contents then
			local key = "T:" .. tab
			local cur = H.G().bank[key]
			if not cur or cur.items ~= contents.items or cur.name ~= contents.name then items[key] = contents end
		end
	end
	Store(items)
end
local QueueSnapshot = H.Debounce(2, Snapshot)

local function OnOpen()
	isOpen = true
	local nTabs = GetNumGuildBankTabs and GetNumGuildBankTabs() or 0
	-- pedir registros y contenido de todas las pestañas (de a una, espaciadas)
	for tab = 1, nTabs do
		C_Timer.After(tab * 0.4, function()
			if not isOpen then return end
			if QueryGuildBankTab then pcall(QueryGuildBankTab, tab) end
			if QueryGuildBankLog then pcall(QueryGuildBankLog, tab) end
		end)
	end
	C_Timer.After((nTabs + 1) * 0.4, function()
		if isOpen and QueryGuildBankLog then pcall(QueryGuildBankLog, MONEY_TAB) end
	end)
	C_Timer.After((nTabs + 3) * 0.4, QueueSnapshot)
end

H:On("GUILDBANKFRAME_OPENED", OnOpen)
H:On("GUILDBANKFRAME_CLOSED", function() QueueSnapshot(); C_Timer.After(2.5, function() isOpen = false end) end)
H:On("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", function(kind)
	if Enum.PlayerInteractionType and Plain(kind) == Enum.PlayerInteractionType.GuildBanker and not isOpen then OnOpen() end
end)
H:On("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", function(kind)
	if Enum.PlayerInteractionType and Plain(kind) == Enum.PlayerInteractionType.GuildBanker then
		QueueSnapshot(); C_Timer.After(2.5, function() isOpen = false end)
	end
end)
H:On("GUILDBANKLOG_UPDATE", QueueSnapshot)
H:On("GUILDBANKBAGSLOTS_CHANGED", QueueSnapshot)
H:On("GUILDBANK_UPDATE_MONEY", QueueSnapshot)

-------------------------------------------------------------------------------
-- Consultas
-------------------------------------------------------------------------------
-- Movimientos ordenados (más recientes primero). Colapsa duplicados vistos por
-- dos lectores con una hora de diferencia.
function Bank.Ledger(filter)
	local list = {}
	for key, e in pairs(H.G().bank) do
		if type(e) == "table" and not e.del and (e.k == "i" or e.k == "m") then
			e._key = key
			if not filter or filter(e) then list[#list + 1] = e end
		end
	end
	table.sort(list, function(a, b) return (a.t or 0) > (b.t or 0) end)
	local out, last = {}, {}
	for _, e in ipairs(list) do
		local sig = table.concat({ e.k, e.ty or "", e.w or "", e.it or "", tostring(e.c or e.amt or 0), tostring(e.tab or 0) }, "|")
		local prev = last[sig]
		if not (prev and math.abs((prev.t or 0) - (e.t or 0)) <= 3600 and prev._key:match("|(%d+)$") == e._key:match("|(%d+)$")) then
			out[#out + 1] = e
			last[sig] = e
		end
	end
	return out
end

function Bank.GoldHistory(days)
	local since = H.Now() - (days or 90) * 86400
	local pts = {}
	for key, e in pairs(H.G().bank) do
		if type(e) == "table" and not e.del and e.k == "g" and (e.t or 0) >= since then pts[#pts + 1] = { key = key, v = e.v, t = e.t } end
	end
	table.sort(pts, function(a, b) return a.key < b.key end)
	return pts
end

function Bank.Tabs()
	local tabs = {}
	for key, e in pairs(H.G().bank) do
		if type(e) == "table" and not e.del and e.k == "t" then tabs[#tabs + 1] = e end
	end
	table.sort(tabs, function(a, b) return (a.tab or 0) < (b.tab or 0) end)
	return tabs
end

function Bank.Money(copper)
	copper = math.floor(copper or 0)
	local g, s, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
	if GetCoinTextureString then return GetCoinTextureString(copper) end
	return ("%dg %ds %dc"):format(g, s, c)
end
H.LT(Bank.TYPE)
