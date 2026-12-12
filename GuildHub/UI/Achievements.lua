-- GuildHub :: logros
-- Casi todo se calcula con lo que ya guarda GuildHub (jefes registrados y botín): no se
-- manda nada nuevo. Lo único que se comparte son los logros que crean los oficiales.
--   Jefes: medalla de bronce (muerto), plata (15% más rápido que la primera victoria del gremio)
--          y oro (30% más rápido); además "sin bajas" y "a la primera".
--   Bandas: "banda limpia" (todos sus jefes en una sola noche).
--   Jugadores: logros por noche (inmortal, siempre listo...) y logros por estadísticas con
--          tres niveles (bronce, plata y oro), con un ranking de puntos.
--   Del gremio: logros propios que crean los oficiales y otorgan a mano.
--   Historial: cuándo se consiguió cada cosa.
local _, H = ...
local L = H.L
local UI = H.UI
local RL = H.RaidLog

local SILVER, GOLD = 0.85, 0.70
local MEDAL_ICON = {
	"Interface\\Icons\\INV_Misc_Coin_05", -- bronce
	"Interface\\Icons\\INV_Misc_Coin_03", -- plata
	"Interface\\Icons\\INV_Misc_Coin_01", -- oro
}
local MEDAL_NAME = { "Bronce", "Plata", "Oro" }
local MEDAL_COLOR = { "cd7f32", "c0c0c0", "ffd100" }

-- Logros por estadística: tres niveles cada uno.
local STATS = {
	{ key = "nights", name = "Fiel", icon = "Interface\\Icons\\INV_Misc_Ribbon_01", tiers = { 10, 25, 50 }, desc = "Noches de banda" },
	{ key = "streak", name = "Racha", icon = "Interface\\Icons\\Spell_Holy_BorrowedTime", tiers = { 4, 8, 16 }, desc = "Noches de banda seguidas del gremio sin faltar" },
	{ key = "kills", name = "Matajefes", icon = "Interface\\Icons\\Ability_Warrior_Rampage", tiers = { 25, 100, 250 }, desc = "Jefes muertos" },
	{ key = "distinct", name = "Coleccionista", icon = "Interface\\Icons\\INV_Misc_Head_Dragon_Black", tiers = { 5, 15, 30 }, desc = "Jefes distintos muertos" },
	{ key = "deathless", name = "Superviviente", icon = "Interface\\Icons\\Spell_Holy_GuardianSpirit", tiers = { 10, 50, 150 }, desc = "Jefes muertos sin morir" },
	{ key = "ki", name = "Muro de contención", icon = "Interface\\Icons\\Ability_Kick", tiers = { 50, 250, 1000 }, desc = "Interrupciones en jefes" },
	{ key = "topDps", name = "Máximo daño", icon = "Interface\\Icons\\Ability_DualWield", tiers = { 1, 10, 50 }, desc = "Veces primero en daño en una victoria" },
	{ key = "topHps", name = "Ángel de la guarda", icon = "Interface\\Icons\\Spell_Holy_FlashHeal", tiers = { 1, 10, 50 }, desc = "Veces primero en sanación en una victoria" },
	{ key = "loot", name = "Bolsillos llenos", icon = "Interface\\Icons\\INV_Misc_Bag_10_Blue", tiers = { 5, 20, 50 }, desc = "Objetos recibidos" },
	{ key = "wipes", name = "Perseverante", icon = "Interface\\Icons\\Spell_Shadow_Twilight", tiers = { 25, 100, 300 }, desc = "Intentos fallidos sin rendirse" },
}

-- Íconos para los logros que crean los oficiales.
local CUSTOM_ICONS = {
	"Interface\\Icons\\INV_Misc_Ribbon_01", "Interface\\Icons\\INV_Crown_01", "Interface\\Icons\\INV_Misc_Trophy_Argent",
	"Interface\\Icons\\INV_Banner_02", "Interface\\Icons\\INV_Misc_Gem_Pearl_04", "Interface\\Icons\\Spell_Holy_SealOfValor",
	"Interface\\Icons\\INV_Misc_Food_15", "Interface\\Icons\\INV_Fishingpole_02", "Interface\\Icons\\Ability_Mount_RidingHorse",
	"Interface\\Icons\\INV_Misc_Book_09", "Interface\\Icons\\Spell_Fire_Fire", "Interface\\Icons\\Spell_Nature_Polymorph",
	"Interface\\Icons\\INV_Misc_Bomb_04", "Interface\\Icons\\Achievement_Boss_Ragnaros", "Interface\\Icons\\INV_Misc_Coin_01",
	"Interface\\Icons\\Spell_Shadow_DeathScream",
}

local TABS = {
	{ key = "bosses", text = "Jefes y bandas" },
	{ key = "players", text = "Jugadores" },
	{ key = "stats", text = "Estadísticas" },
	{ key = "custom", text = "Del gremio" },
	{ key = "feed", text = "Historial" },
}

local state = { player = false, tab = "bosses", sort = "points", feed = "all", custom = nil }
local cache, cacheSig
local RefreshWin

local function FmtTime(s)
	s = math.floor((s or 0) + 0.5)
	return ("%d:%02d"):format(math.floor(s / 60), s % 60)
end

local function Member(name) return H.roster[name] ~= nil end

local function ConsOf(r, name)
	return H.Summary and H.Summary.ConsOf and H.Summary.ConsOf(r, name) or {}
end

local function Tier(n, tiers)
	for i = #tiers, 1, -1 do if n >= tiers[i] then return i, tiers[i + 1] end end
	return 0, tiers[1]
end

-------------------------------------------------------------------------------
-- Logros del gremio (los crean los oficiales; se comparten en la colección "ach")
--   "d:<id>" = { n = nombre, desc, icon }
--   "g:<id>|<jugador>" = { at, note }
-------------------------------------------------------------------------------
local function Store() return H.G().ach or {} end

local function CustomDefs()
	local out = {}
	for key, d in pairs(Store()) do
		local id = type(d) == "table" and not d.del and key:match("^d:(.+)$")
		if id then out[#out + 1] = { id = id, n = d.n, desc = d.desc, icon = d.icon, at = d.created or d.ts, by = d.by } end
	end
	table.sort(out, function(a, b) return (a.n or "") < (b.n or "") end)
	return out
end

local function CustomGrants()
	local out = {}
	for key, g in pairs(Store()) do
		if type(g) == "table" and not g.del then
			local id, who = key:match("^g:(.-)|(.+)$")
			if id then out[#out + 1] = { id = id, who = who, at = g.at or g.ts, note = g.note, by = g.by } end
		end
	end
	return out
end

-------------------------------------------------------------------------------
-- Cálculo
-------------------------------------------------------------------------------
local function Signature(encs)
	local n = 0
	for _, v in pairs(Store()) do if type(v) == "table" then n = n + (v.ts or 0) % 100000 end end
	local loot = 0
	for _ in pairs(H.G().loot or {}) do loot = loot + 1 end
	return #encs .. ":" .. (encs[#encs] and (encs[#encs].at or 0) or 0) .. ":" .. loot .. ":" .. n
end

local function Compute()
	local encs = RL.Encounters(function(r) return RL.Kind(r) == "raid" end)
	local sig = Signature(encs)
	if cache and cacheSig == sig then return cache end

	local feed = {}
	local function Feed(at, kind, icon, text, who) feed[#feed + 1] = { at = at or 0, kind = kind, icon = icon, text = text, who = who } end

	local bosses, bossList, zones = {}, {}, {}
	local nights = {}         -- [day] = { encs = {...} }
	local firstKill = {}      -- [bossKey] = rec
	for _, r in ipairs(encs) do
		local key = tostring(r.enc or r.name or "?")
		local b = bosses[key]
		if not b then
			b = { key = key, name = r.name or "?", zone = r.zone or "?", kills = 0, enc = tonumber(r.enc) }
			bosses[key] = b; bossList[#bossList + 1] = b
			local z = zones[b.zone]
			if not z then z = { name = b.zone, bosses = {} }; zones[b.zone] = z end
			z.bosses[key] = true
		end
		local n = nights[r.day or "?"]
		if not n then n = { day = r.day or "?", encs = {}, tries = {} }; nights[r.day or "?"] = n end
		n.encs[#n.encs + 1] = r
		n.last = r.at
		n.tries[key] = (n.tries[key] or 0) + 1
		if r.ok then
			b.kills = b.kills + 1
			if not firstKill[key] then
				firstKill[key] = r
				b.first, b.firstAt, b.firstDur = r, r.at, r.dur
				Feed(r.at, "boss", MEDAL_ICON[1], (L("Primera victoria del gremio: %s")):format(b.name))
			elseif r.dur and b.firstDur then
				if not b.silverAt and r.dur <= b.firstDur * SILVER then
					b.silverAt = r.at
					Feed(r.at, "boss", MEDAL_ICON[2], (L("Medalla de plata: %s en %s")):format(b.name, FmtTime(r.dur)))
				end
				if not b.goldAt and r.dur <= b.firstDur * GOLD then
					b.goldAt = r.at
					Feed(r.at, "boss", MEDAL_ICON[3], (L("Medalla de oro: %s en %s")):format(b.name, FmtTime(r.dur)))
				end
			end
			if r.dur and (not b.best or r.dur < b.best) then b.best, b.bestAt = r.dur, r.at end
			if #(r.deaths or {}) == 0 and r.meter and not b.deathless then
				b.deathless = r.at
				Feed(r.at, "boss", "Interface\\Icons\\Spell_Holy_DivineIntervention", (L("Sin bajas: %s")):format(b.name))
			end
			if n.tries[key] == 1 and not b.oneShot then b.oneShot = r.at end
		end
	end
	for _, b in ipairs(bossList) do
		if b.kills > 0 then
			b.medal = 1
			if b.firstDur and b.best then
				if b.best <= b.firstDur * GOLD then b.medal = 3 elseif b.best <= b.firstDur * SILVER then b.medal = 2 end
			end
		end
	end
	table.sort(bossList, function(a, b)
		if a.zone ~= b.zone then return a.zone < b.zone end
		if a.enc and b.enc and a.enc ~= b.enc then return a.enc < b.enc end
		return (a.firstAt or math.huge) < (b.firstAt or math.huge)
	end)
	-- noches en orden
	local nightList = {}
	for _, n in pairs(nights) do nightList[#nightList + 1] = n end
	table.sort(nightList, function(a, b) return (a.last or 0) < (b.last or 0) end)
	-- banda limpia: una noche con todos los jefes conocidos de la zona muertos
	for _, n in ipairs(nightList) do
		local killed = {}
		for _, r in ipairs(n.encs) do if r.ok then killed[tostring(r.enc or r.name or "?")] = true end end
		for _, z in pairs(zones) do
			local all, count = true, 0
			for key in pairs(z.bosses) do count = count + 1; if not killed[key] then all = false end end
			if all and count >= 1 and not z.clear then
				z.clear, z.clearAt = n.day, n.last
				Feed(n.last, "boss", "Interface\\Icons\\INV_Misc_Head_Dragon_01", (L("Banda limpia: %s en una noche")):format(z.name))
			end
		end
	end

	-- jugadores
	local P = {}
	local function Pl(name)
		local p = P[name]
		if not p then
			p = { name = name, nights = 0, immortal = 0, ready = 0, kicker = 0, records = 0, pioneer = 0, medalist = 0,
				kills = 0, tries = 0, wipes = 0, deaths = 0, ki = 0, dmg = 0, heal = 0, deathless = 0, topDps = 0, topHps = 0,
				loot = 0, distinct = 0, streak = 0, cur = 0, seen = {}, bestDps = 0, bestHps = 0 }
			P[name] = p
		end
		return p
	end
	local SK = {}
	for _, s in ipairs(STATS) do SK[s.key] = s end
	-- sube un valor y anota en el historial cuando pasa un nivel
	local function Add(p, key, amount, at)
		local old = p[key] or 0
		local new = old + amount
		p[key] = new
		local s = SK[key]
		if s then
			for i, t in ipairs(s.tiers) do
				if old < t and new >= t then
					Feed(at, "player", s.icon, (L("%s consiguió «%s» (%s)")):format(H.Short(p.name), L(s.name), L(MEDAL_NAME[i])), p.name)
				end
			end
		end
	end
	local best = {}  -- [bossKey][name] = mejor valor
	for _, r in ipairs(encs) do
		local key = tostring(r.enc or r.name or "?")
		local b = bosses[key]
		best[key] = best[key] or {}
		local topD, topDName, topH, topHName = 0, nil, 0, nil
		for name, row in pairs(r.p or {}) do
			if Member(name) then
				local p = Pl(name)
				p.tries = p.tries + 1
				p.deaths = p.deaths + (row.dt or 0)
				p.dmg = p.dmg + (tonumber(row.dmg) or 0)
				p.heal = p.heal + (tonumber(row.heal) or 0)
				Add(p, "ki", tonumber(row.ki) or 0, r.at)
				if r.ok then
					Add(p, "kills", 1, r.at)
					if not p.seen[key] then p.seen[key] = true; Add(p, "distinct", 1, r.at) end
					if r.meter and (row.dt or 0) == 0 then Add(p, "deathless", 1, r.at) end
					if firstKill[key] == r then p.pioneer = p.pioneer + 1 end
					if b.firstDur and r.dur and r.dur <= b.firstDur * GOLD then p.medalist = p.medalist + 1 end
					local dps, hps = tonumber(row.dps) or 0, tonumber(row.hps) or 0
					if dps > p.bestDps then p.bestDps = dps end
					if hps > p.bestHps then p.bestHps = hps end
					if dps > topD then topD, topDName = dps, name end
					if hps > topH then topH, topHName = hps, name end
					local v = ((row.heal or 0) > (row.dmg or 0)) and row.hps or row.dps
					if v and v > 0 then
						local prev = best[key][name]
						if prev and v > prev then p.records = p.records + 1 end
						if not prev or v > prev then best[key][name] = v end
					end
				else
					Add(p, "wipes", 1, r.at)
				end
			end
		end
		if r.ok and r.meter then
			if topDName then Add(Pl(topDName), "topDps", 1, r.at) end
			if topHName then Add(Pl(topHName), "topHps", 1, r.at) end
		end
	end
	for idx, n in ipairs(nightList) do
		local stats = {}
		for _, r in ipairs(n.encs) do
			for name, row in pairs(r.p or {}) do
				if Member(name) then
					local s = stats[name] or { kills = 0, deaths = 0, pulls = 0, ready = 0, ki = 0 }
					stats[name] = s
					if r.ok then s.kills = s.kills + 1 end
					s.deaths = s.deaths + (row.dt or 0)
					s.ki = s.ki + (row.ki or 0)
					if r.cons then
						s.pulls = s.pulls + 1
						local c = ConsOf(r, name)
						if (c.flask or c.elixir) and c.food then s.ready = s.ready + 1 end
					end
				end
			end
		end
		local topKi, topName = 4, nil
		for name, s in pairs(stats) do
			local p = Pl(name)
			Add(p, "nights", 1, n.last)
			-- racha: noches seguidas del gremio
			p.cur = (p.lastNight == idx - 1) and p.cur + 1 or 1
			p.lastNight = idx
			if p.cur > p.streak then Add(p, "streak", p.cur - p.streak, n.last) end
			if s.kills >= 3 and s.deaths == 0 then p.immortal = p.immortal + 1 end
			if s.pulls >= 3 and s.ready == s.pulls then p.ready = p.ready + 1 end
			if s.ki > topKi then topKi, topName = s.ki, name end
		end
		if topName then Pl(topName).kicker = Pl(topName).kicker + 1 end
	end
	-- botín recibido
	if H.Loot and H.Loot.List then
		local list = H.Loot.List()
		for i = #list, 1, -1 do
			local r = list[i]
			if r.w and Member(r.w) and r.a ~= "de" and r.a ~= "bank" then Add(Pl(r.w), "loot", 1, r.at or r.ts) end
		end
	end
	-- logros del gremio
	local defs = {}
	for _, d in ipairs(CustomDefs()) do defs[d.id] = d end
	for _, g in ipairs(CustomGrants()) do
		local d = defs[g.id]
		if d then
			local p = Pl(g.who)
			p.custom = p.custom or {}
			p.custom[#p.custom + 1] = { def = d, at = g.at, note = g.note }
			Feed(g.at, "custom", d.icon or CUSTOM_ICONS[1], (L("%s recibió «%s» del gremio")):format(H.Short(g.who), d.n or "?"), g.who)
		end
	end
	for _, p in pairs(P) do
		local tiers = 0
		for _, s in ipairs(STATS) do tiers = tiers + Tier(p[s.key] or 0, s.tiers) end
		p.points = p.immortal + p.ready + p.kicker + p.records + p.pioneer * 2 + p.medalist + tiers + (p.custom and #p.custom * 3 or 0)
	end
	table.sort(feed, function(a, b) return a.at > b.at end)
	cache = { bosses = bossList, zones = zones, players = P, feed = feed, nights = #nightList, encs = encs }
	cacheSig = sig
	return cache
end

-- Logros de un jugador: lista para mostrar.
local function PlayerAchievements(p)
	p = p or {}
	local out = {}
	for _, c in ipairs(p.custom or {}) do
		out[#out + 1] = { icon = c.def.icon or CUSTOM_ICONS[1], name = "|cff66c2ff" .. (c.def.n or "?") .. "|r",
			desc = (c.def.desc or "") .. (c.note and c.note ~= "" and (" · " .. c.note) or "") .. " · " .. H.Date(c.at or 0, "%d/%m/%Y"), n = 1, custom = true }
	end
	for _, s in ipairs(STATS) do
		local v = p[s.key] or 0
		local t, nextT = Tier(v, s.tiers)
		out[#out + 1] = { icon = s.icon, name = L(s.name), n = t, tier = true,
			desc = L(s.desc) .. ": " .. v .. (nextT and ((L(" (próximo nivel: %d)")):format(nextT)) or L(" (nivel máximo)")) }
	end
	local once = {
		{ "Interface\\Icons\\Spell_Holy_DivineIntervention", "Inmortal", "Una noche con 3 o más jefes muertos sin morir ni una vez.", p.immortal },
		{ "Interface\\Icons\\INV_Potion_62", "Siempre listo", "Una noche con frasco o elixires y comida en todos los jefes (mínimo 3).", p.ready },
		{ "Interface\\Icons\\Ability_Kick", "Rompe-lanzamientos", "Más interrupciones de la noche (5 o más).", p.kicker },
		{ "Interface\\Icons\\Spell_Holy_SealOfValor", "Récord personal", "Superaste tu mejor DPS o HPS en un jefe.", p.records },
		{ "Interface\\Icons\\INV_Banner_02", "Pionero", "Estuviste en la primera victoria del gremio contra un jefe.", p.pioneer },
		{ MEDAL_ICON[3], "Medallista", "Estuviste en una victoria con tiempo de oro.", p.medalist },
	}
	for _, o in ipairs(once) do out[#out + 1] = { icon = o[1], name = L(o[2]), desc = L(o[3]), n = o[4] or 0 } end
	return out
end

-------------------------------------------------------------------------------
-- Ventana
-------------------------------------------------------------------------------
local function PlayerItems()
	local data = Compute()
	local items = {}
	for name in pairs(data.players) do items[#items + 1] = { value = name, text = H.ColorName(name, H.roster[name] and H.roster[name].class) } end
	table.sort(items, function(a, b) return a.value < b.value end)
	if #items == 0 then items[1] = { value = false, text = L("Sin datos todavía") } end
	return items
end

local function MemberItems()
	local out = {}
	for name, r in pairs(H.roster or {}) do out[#out + 1] = { value = name, text = H.ColorName(name, r.class) } end
	table.sort(out, function(a, b) return a.value < b.value end)
	return out
end

local function BuildBosses(f)
	local hint = UI.Text(f, "GameFontDisableSmall",
		L("Medallas por jefe: bronce al matarlo, plata si se mata un 15% más rápido que la primera victoria del gremio y oro si es un 30% más rápido. Todo sale de los jefes que registró GuildHub."))
	hint:SetPoint("TOPLEFT", 4, -4); hint:SetPoint("RIGHT", -4, 0); hint:SetJustifyH("LEFT")
	local lp = UI.Panel(f)
	lp:SetPoint("TOPLEFT", 0, -36); lp:SetPoint("BOTTOMRIGHT")
	f.bosses = UI.List(lp, 42, function(row)
		row.icon = row:CreateTexture(nil, "ARTWORK"); row.icon:SetSize(32, 32); row.icon:SetPoint("LEFT", 4, 0)
		row.name = UI.Text(row, "GameFontHighlight"); row.name:SetPoint("TOPLEFT", 42, -4); row.name:SetPoint("RIGHT", -6, 0); row.name:SetJustifyH("LEFT"); row.name:SetWordWrap(false)
		row.sub = UI.Text(row, "GameFontDisableSmall"); row.sub:SetPoint("BOTTOMLEFT", 42, 5); row.sub:SetPoint("RIGHT", -6, 0); row.sub:SetJustifyH("LEFT"); row.sub:SetWordWrap(false)
		row:SetScript("OnEnter", function(self)
			local it = self.item
			if not it or not it.tip then return end
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetText(it.title)
			for _, l in ipairs(it.tip) do GameTooltip:AddLine(l, 1, 1, 1, true) end
			GameTooltip:Show()
		end)
		row:SetScript("OnLeave", function() GameTooltip:Hide() end)
	end, function(row, it)
		row.icon:SetTexture(it.icon)
		row.icon:SetDesaturated(it.locked and true or false)
		row.name:SetText(it.title)
		row.sub:SetText(it.sub)
	end)
	f.bosses:SetPoint("TOPLEFT", 4, -4); f.bosses:SetPoint("BOTTOMRIGHT", -4, 4)
end

local function BuildPlayers(f)
	local rp = UI.Panel(f)
	rp:SetPoint("TOPLEFT", 0, 0); rp:SetPoint("BOTTOMLEFT"); rp:SetWidth(540)
	f.pick = UI.Dropdown(rp, 220, PlayerItems, function() return state.player or H.Me() or false end, function(v) state.player = v; RefreshWin() end)
	f.pick:SetPoint("TOPLEFT", 8, -6)
	f.points = UI.Text(rp, "GameFontHighlight", nil, "RIGHT"); f.points:SetPoint("TOPRIGHT", -10, -10)
	f.mine = UI.List(rp, 40, function(row)
		row.icon = row:CreateTexture(nil, "ARTWORK"); row.icon:SetSize(30, 30); row.icon:SetPoint("LEFT", 4, 0)
		row.name = UI.Text(row, "GameFontHighlight"); row.name:SetPoint("TOPLEFT", 40, -4); row.name:SetPoint("RIGHT", -90, 0); row.name:SetJustifyH("LEFT")
		row.desc = UI.Text(row, "GameFontDisableSmall"); row.desc:SetPoint("BOTTOMLEFT", 40, 4); row.desc:SetPoint("RIGHT", -90, 0); row.desc:SetJustifyH("LEFT"); row.desc:SetWordWrap(false)
		row.n = UI.Text(row, "GameFontNormal", nil, "RIGHT"); row.n:SetPoint("RIGHT", -8, 0)
	end, function(row, a)
		row.icon:SetTexture(a.icon); row.icon:SetDesaturated(a.n == 0)
		row.name:SetText(a.n > 0 and a.name or ("|cff888888" .. a.name .. "|r"))
		row.desc:SetText(a.desc)
		if a.custom then row.n:SetText(L("|cff66c2ffGremio|r"))
		elseif a.tier then
			row.n:SetText(a.n > 0 and ("|T%s:16|t |cff%s%s|r"):format(MEDAL_ICON[a.n], MEDAL_COLOR[a.n], L(MEDAL_NAME[a.n])) or "—")
		else row.n:SetText(a.n > 0 and ("x" .. a.n) or "—") end
	end)
	f.mine:SetPoint("TOPLEFT", 4, -34); f.mine:SetPoint("BOTTOMRIGHT", -4, 4)

	local tp = UI.Panel(f)
	tp:SetPoint("TOPLEFT", rp, "TOPRIGHT", 8, 0); tp:SetPoint("BOTTOMRIGHT")
	local tt = UI.Text(tp, "GameFontNormal", L("Ranking de puntos")); tt:SetPoint("TOPLEFT", 8, -6)
	local th = UI.Text(tp, "GameFontDisableSmall", L("Cada nivel de bronce, plata u oro suma un punto; los logros del gremio, tres.")); th:SetPoint("TOPLEFT", 8, -24); th:SetPoint("RIGHT", -8, 0); th:SetJustifyH("LEFT")
	f.rank = UI.BarChart(tp, 18, function(item) state.player = item.key; RefreshWin() end)
	f.rank:SetPoint("TOPLEFT", 4, -50); f.rank:SetPoint("BOTTOMRIGHT", -4, 4)
end

-- Estadísticas: columnas ordenables
local SCOLS = {
	{ key = "name", text = "Jugador", x = 8, w = 150, left = true },
	{ key = "nights", text = "Noches", x = 160, w = 56 },
	{ key = "streak", text = "Racha", x = 218, w = 50 },
	{ key = "kills", text = "Victorias", x = 270, w = 64 },
	{ key = "wipes", text = "Fallidos", x = 336, w = 60 },
	{ key = "deaths", text = "Muertes", x = 398, w = 58 },
	{ key = "ki", text = "Interrup.", x = 458, w = 64 },
	{ key = "bestDps", text = "Mejor DPS", x = 524, w = 74 },
	{ key = "bestHps", text = "Mejor HPS", x = 600, w = 74 },
	{ key = "loot", text = "Objetos", x = 676, w = 56 },
	{ key = "points", text = "Puntos", x = 734, w = 56 },
}

local function BuildStats(f)
	f.totals = UI.Text(f, "GameFontHighlightSmall"); f.totals:SetPoint("TOPLEFT", 4, -4); f.totals:SetPoint("RIGHT", -4, 0); f.totals:SetJustifyH("LEFT")
	local sp = UI.Panel(f)
	sp:SetPoint("TOPLEFT", 0, -24); sp:SetPoint("BOTTOMRIGHT")
	for _, c in ipairs(SCOLS) do
		local b = CreateFrame("Button", nil, sp)
		b:SetPoint("TOPLEFT", c.x, -6); b:SetSize(c.w, 18)
		b.t = UI.Text(b, "GameFontNormalSmall", L(c.text), c.left and "LEFT" or "RIGHT"); b.t:SetAllPoints()
		b:SetScript("OnClick", function() state.sort = c.key; RefreshWin() end)
		UI.Tooltip(b, L("Clic para ordenar"))
	end
	f.stats = UI.List(sp, 22, function(row)
		row.cells = {}
		for i, c in ipairs(SCOLS) do
			local t = UI.Text(row, "GameFontHighlightSmall", nil, c.left and "LEFT" or "RIGHT")
			t:SetPoint("LEFT", c.x, 0); t:SetWidth(c.w); t:SetWordWrap(false)
			row.cells[i] = t
		end
		row:SetScript("OnClick", function(self) if self.item then state.player = self.item.name; state.tab = "players"; RefreshWin() end end)
	end, function(row, p)
		for i, c in ipairs(SCOLS) do
			local v = p[c.key]
			if c.key == "name" then v = H.ColorName(p.name, H.roster[p.name] and H.roster[p.name].class)
			elseif c.key == "bestDps" or c.key == "bestHps" then v = (v and v > 0) and H.Abbrev(v) or "—"
			else v = tostring(v or 0) end
			row.cells[i]:SetText(v)
		end
	end)
	f.stats:SetPoint("TOPLEFT", 4, -28); f.stats:SetPoint("BOTTOMRIGHT", -4, 4)
end

-- Logros del gremio: lista de logros a la izquierda; quién lo tiene a la derecha.
local function NewId() return tostring(H.Now()) .. tostring(math.random(100, 999)) end

local editWin
local function EditCustom(def)
	local w = editWin
	if not w then
		w = UI.Window("GuildHubAchEdit", L("Logro del gremio"), 420, 250)
		w:SetFrameStrata("DIALOG")
		local nl = UI.Text(w, "GameFontHighlightSmall", L("Nombre:")); nl:SetPoint("TOPLEFT", 14, -46)
		w.name = UI.Edit(w, 300, 22, { max = 40 }); w.name:SetPoint("TOPLEFT", 100, -42)
		local dl = UI.Text(w, "GameFontHighlightSmall", L("Descripción:")); dl:SetPoint("TOPLEFT", 14, -78)
		w.desc = UI.Edit(w, 300, 22, { max = 120 }); w.desc:SetPoint("TOPLEFT", 100, -74)
		local il = UI.Text(w, "GameFontHighlightSmall", L("Ícono:")); il:SetPoint("TOPLEFT", 14, -112)
		w.icons = {}
		for i, ic in ipairs(CUSTOM_ICONS) do
			local b = UI.IconButton(w, ic, 30, function() w.icon = ic; for _, x in ipairs(w.icons) do x.sel:SetShown(x.ic == ic) end end)
			b.ic = ic
			b:SetPoint("TOPLEFT", 100 + ((i - 1) % 8) * 36, -106 - math.floor((i - 1) / 8) * 36)
			b.sel = b:CreateTexture(nil, "BACKGROUND"); b.sel:SetPoint("TOPLEFT", -3, 3); b.sel:SetPoint("BOTTOMRIGHT", 3, -3)
			b.sel:SetColorTexture(UI.ACCENT[1], UI.ACCENT[2], UI.ACCENT[3], 0.6)
			w.icons[i] = b
		end
		w.save = UI.Button(w, L("Guardar"), 120, 24, function()
			local n = (w.name.edit:GetText() or ""):gsub("^%s+", ""):gsub("%s+$", "")
			if n == "" then return end
			local id = w.id or NewId()
			local cur = H.G().ach["d:" .. id]
			H.Sync:Publish("ach", "d:" .. id, { n = n, desc = w.desc.edit:GetText(), icon = w.icon or CUSTOM_ICONS[1], created = cur and cur.created or H.Now() })
			state.custom = id
			w:Hide()
		end)
		w.save:SetPoint("BOTTOMRIGHT", -12, 12)
		editWin = w
	end
	w.id = def and def.id or nil
	w.name:SetText(def and def.n or ""); w.desc:SetText(def and def.desc or "")
	w.icon = def and def.icon or CUSTOM_ICONS[1]
	for _, x in ipairs(w.icons) do x.sel:SetShown(x.ic == w.icon) end
	w:ClearAllPoints(); w:SetPoint("CENTER")
	w:Show()
end

local function BuildCustom(f)
	local lp = UI.Panel(f)
	lp:SetPoint("TOPLEFT"); lp:SetPoint("BOTTOMLEFT", 0, 34); lp:SetWidth(420)
	local lt = UI.Text(lp, "GameFontNormal", L("Logros creados por el gremio")); lt:SetPoint("TOPLEFT", 8, -6)
	f.defs = UI.List(lp, 40, function(row)
		row.icon = row:CreateTexture(nil, "ARTWORK"); row.icon:SetSize(30, 30); row.icon:SetPoint("LEFT", 4, 0)
		row.name = UI.Text(row, "GameFontHighlight"); row.name:SetPoint("TOPLEFT", 40, -4); row.name:SetPoint("RIGHT", -60, 0); row.name:SetJustifyH("LEFT"); row.name:SetWordWrap(false)
		row.desc = UI.Text(row, "GameFontDisableSmall"); row.desc:SetPoint("BOTTOMLEFT", 40, 4); row.desc:SetPoint("RIGHT", -60, 0); row.desc:SetJustifyH("LEFT"); row.desc:SetWordWrap(false)
		row.n = UI.Text(row, "GameFontNormal", nil, "RIGHT"); row.n:SetPoint("RIGHT", -8, 0)
		row.sel = row:CreateTexture(nil, "BACKGROUND"); row.sel:SetAllPoints(); row.sel:SetColorTexture(UI.ACCENT[1], UI.ACCENT[2], UI.ACCENT[3], 0.15)
		row:SetScript("OnClick", function(self) if self.item then state.custom = self.item.id; RefreshWin() end end)
	end, function(row, d)
		row.icon:SetTexture(d.icon or CUSTOM_ICONS[1])
		row.name:SetText(d.n or "?")
		row.desc:SetText(d.desc or "")
		row.n:SetText(tostring(d.count or 0))
		row.sel:SetShown(state.custom == d.id)
	end)
	f.defs:SetPoint("TOPLEFT", 4, -26); f.defs:SetPoint("BOTTOMRIGHT", -4, 4)
	f.noDefs = UI.Text(lp, "GameFontDisable", L("Todavía no hay logros del gremio."), "CENTER"); f.noDefs:SetPoint("CENTER")

	local rp = UI.Panel(f)
	rp:SetPoint("TOPLEFT", lp, "TOPRIGHT", 8, 0); rp:SetPoint("BOTTOMRIGHT", 0, 34)
	f.cTitle = UI.Text(rp, "GameFontNormal"); f.cTitle:SetPoint("TOPLEFT", 8, -6); f.cTitle:SetPoint("RIGHT", -8, 0); f.cTitle:SetJustifyH("LEFT")
	f.holders = UI.List(rp, 24, function(row)
		row.name = UI.Text(row, "GameFontHighlightSmall"); row.name:SetPoint("LEFT", 8, 0); row.name:SetWidth(170); row.name:SetWordWrap(false)
		row.when = UI.Text(row, "GameFontDisableSmall"); row.when:SetPoint("LEFT", 180, 0); row.when:SetWidth(80)
		row.note = UI.Text(row, "GameFontDisableSmall"); row.note:SetPoint("LEFT", 262, 0); row.note:SetPoint("RIGHT", -30, 0); row.note:SetWordWrap(false)
		row.del = UI.IconButton(row, "Interface\\Buttons\\UI-StopButton", 14, function()
			if row.item then H.Sync:Delete("ach", "g:" .. row.item.id .. "|" .. row.item.who) end
		end, L("Quitar este logro"))
		row.del:SetPoint("RIGHT", -8, 0)
	end, function(row, g)
		row.name:SetText(H.ColorName(g.who, H.roster[g.who] and H.roster[g.who].class))
		row.when:SetText(H.Date(g.at or 0, "%d/%m/%Y"))
		row.note:SetText(g.note or "")
		row.del:SetShown(H.CanEdit())
	end)
	f.holders:SetPoint("TOPLEFT", 4, -26); f.holders:SetPoint("BOTTOMRIGHT", -4, 4)
	f.noHolders = UI.Text(rp, "GameFontDisable", L("Nadie lo tiene todavía."), "CENTER"); f.noHolders:SetPoint("CENTER")

	-- pie: acciones de oficiales
	f.newBtn = UI.Button(f, L("Nuevo logro"), 120, 24, function() EditCustom(nil) end)
	f.newBtn:SetPoint("BOTTOMLEFT", 0, 2)
	f.editBtn = UI.Button(f, L("Editar"), 80, 24, function()
		for _, d in ipairs(CustomDefs()) do if d.id == state.custom then EditCustom(d) end end
	end)
	f.editBtn:SetPoint("LEFT", f.newBtn, "RIGHT", 6, 0)
	f.delBtn = UI.Button(f, L("Borrar"), 80, 24, function()
		local id = state.custom
		if not id then return end
		UI.Confirm(L("¿Borrar este logro del gremio? Se quita a todos los que lo tienen."), function()
			for _, g in ipairs(CustomGrants()) do if g.id == id then H.Sync:Delete("ach", "g:" .. id .. "|" .. g.who) end end
			H.Sync:Delete("ach", "d:" .. id)
			state.custom = nil
		end)
	end)
	f.delBtn:SetPoint("LEFT", f.editBtn, "RIGHT", 6, 0)
	f.grantWho = UI.Dropdown(f, 180, MemberItems, function() return f.grantName end, function(v) f.grantName = v end)
	f.grantWho:SetPoint("LEFT", f.delBtn, "RIGHT", 24, 0)
	f.grantNote = UI.Edit(f, 170, 22, { max = 80 }); f.grantNote:SetPoint("LEFT", f.grantWho, "RIGHT", 6, 0)
	local gh = UI.Text(f.grantNote, "GameFontDisableSmall", L("Nota (opcional)")); gh:SetPoint("LEFT", 6, 0)
	f.grantNote.edit:HookScript("OnTextChanged", function(self) gh:SetShown(self:GetText() == "") end)
	f.grantBtn = UI.Button(f, L("Otorgar"), 90, 24, function()
		if not state.custom or not f.grantName then return end
		H.Sync:Publish("ach", "g:" .. state.custom .. "|" .. f.grantName, { at = H.Now(), note = f.grantNote.edit:GetText() })
		f.grantNote:SetText("")
	end)
	f.grantBtn:SetPoint("LEFT", f.grantNote, "RIGHT", 6, 0)
end

local FEED_FILTER = {
	{ value = "all", text = "Todo" }, { value = "boss", text = "Jefes y bandas" },
	{ value = "player", text = "Jugadores" }, { value = "custom", text = "Del gremio" }, { value = "me", text = "Sólo los míos" },
}

local function BuildFeed(f)
	f.feedD = UI.Dropdown(f, 170, function() return FEED_FILTER end, function() return state.feed end, function(v) state.feed = v; RefreshWin() end)
	f.feedD:SetPoint("TOPLEFT", 4, -2)
	f.feedN = UI.Text(f, "GameFontDisableSmall"); f.feedN:SetPoint("LEFT", f.feedD, "RIGHT", 10, 0)
	local fp = UI.Panel(f)
	fp:SetPoint("TOPLEFT", 0, -30); fp:SetPoint("BOTTOMRIGHT")
	f.feed = UI.List(fp, 26, function(row)
		row.icon = row:CreateTexture(nil, "ARTWORK"); row.icon:SetSize(20, 20); row.icon:SetPoint("LEFT", 6, 0)
		row.when = UI.Text(row, "GameFontDisableSmall"); row.when:SetPoint("LEFT", 32, 0); row.when:SetWidth(90)
		row.text = UI.Text(row, "GameFontHighlightSmall"); row.text:SetPoint("LEFT", 124, 0); row.text:SetPoint("RIGHT", -8, 0); row.text:SetWordWrap(false)
	end, function(row, e)
		row.icon:SetTexture(e.icon)
		row.when:SetText(H.Date(e.at, "%d/%m/%Y"))
		row.text:SetText(e.text)
	end)
	f.feed:SetPoint("TOPLEFT", 4, -4); f.feed:SetPoint("BOTTOMRIGHT", -4, 4)
	f.noFeed = UI.Text(fp, "GameFontDisable", L("Sin logros todavía: se llenan con los jefes que registra GuildHub."), "CENTER"); f.noFeed:SetPoint("CENTER")
end

local function Build(f)
	f.panes, f.tabs = {}, {}
	local x = 0
	for _, t in ipairs(TABS) do
		local b = UI.Button(f, L(t.text), 140, 24, function() state.tab = t.key; RefreshWin() end)
		b:SetPoint("TOPLEFT", x, 0)
		x = x + 146
		b.key = t.key
		f.tabs[#f.tabs + 1] = b
		local pane = CreateFrame("Frame", nil, f)
		pane:SetPoint("TOPLEFT", 0, -32); pane:SetPoint("BOTTOMRIGHT")
		f.panes[t.key] = pane
	end
	BuildBosses(f.panes.bosses)
	BuildPlayers(f.panes.players)
	BuildStats(f.panes.stats)
	BuildCustom(f.panes.custom)
	BuildFeed(f.panes.feed)
end

local function RefreshBosses(f, data)
	local items = {}
	local lastZone
	for _, b in ipairs(data.bosses) do
		if b.zone ~= lastZone then
			lastZone = b.zone
			local z = data.zones[b.zone]
			items[#items + 1] = {
				icon = "Interface\\Icons\\INV_Misc_Head_Dragon_01", locked = not z.clear,
				title = "|cffffd100" .. b.zone .. "|r",
				sub = z.clear and (L("Banda limpia: todos sus jefes en una noche (%s).")):format(z.clear) or L("Banda limpia: todavía no (todos sus jefes en una sola noche)."),
			}
		end
		local tip = {}
		if b.first then
			local names = {}
			for n in pairs(b.first.p or {}) do if Member(n) then names[#names + 1] = H.Short(n) end end
			table.sort(names)
			tip[#tip + 1] = (L("Primera victoria: %s (%s)")):format(H.Date(b.firstAt, "%d/%m/%Y"), FmtTime(b.firstDur))
			tip[#tip + 1] = "|cffaaaaaa" .. table.concat(names, ", ") .. "|r"
			tip[#tip + 1] = (L("Plata: %s o menos · Oro: %s o menos")):format(FmtTime(b.firstDur * SILVER), FmtTime(b.firstDur * GOLD))
		end
		local flags = {}
		if b.deathless then flags[#flags + 1] = L("|cff40ff40sin bajas|r") end
		if b.oneShot then flags[#flags + 1] = L("|cff40ff40a la primera|r") end
		items[#items + 1] = {
			icon = b.medal and MEDAL_ICON[b.medal] or "Interface\\Icons\\INV_Misc_QuestionMark", locked = not b.medal,
			title = "    " .. b.name .. (b.medal and ("  |cffaaaaaa(" .. L(MEDAL_NAME[b.medal]) .. ")|r") or ""),
			sub = "    " .. (b.best and (L("Mejor tiempo: %s (%s) · %d victorias")):format(FmtTime(b.best), H.Date(b.bestAt, "%d/%m/%Y"), b.kills) or L("Sin victorias todavía"))
				.. (#flags > 0 and ("  ·  " .. table.concat(flags, " · ")) or ""),
			tip = #tip > 0 and tip or nil,
		}
	end
	f.bosses:SetItems(items)
end

local function RefreshPlayers(f, data)
	local who = state.player or H.Me()
	f.pick:Refresh()
	local p = who and data.players[who]
	f.mine:SetItems(PlayerAchievements(p))
	f.points:SetText((L("Puntos: |cffffd100%d|r")):format(p and p.points or 0))
	local list = {}
	for name, pl in pairs(data.players) do
		if pl.points > 0 then
			local r, g, b = H.ClassColor(H.roster[name] and H.roster[name].class)
			list[#list + 1] = { key = name, label = H.Short(name), value = pl.points, text = tostring(pl.points), r = r, g = g, b = b, selected = name == who }
		end
	end
	table.sort(list, function(a, b) if a.value ~= b.value then return a.value > b.value end return a.label < b.label end)
	for i = #list, 26, -1 do list[i] = nil end
	f.rank:SetData(list)
end

local function RefreshStats(f, data)
	local list = {}
	local kills, wipes = 0, 0
	for _, r in ipairs(data.encs) do if r.ok then kills = kills + 1 else wipes = wipes + 1 end end
	local distinct = 0
	for _, b in ipairs(data.bosses) do if b.kills > 0 then distinct = distinct + 1 end end
	for _, p in pairs(data.players) do if Member(p.name) and (p.tries > 0 or p.loot > 0) then list[#list + 1] = p end end
	local key = state.sort
	table.sort(list, function(a, b)
		if key == "name" then return a.name < b.name end
		local va, vb = a[key] or 0, b[key] or 0
		if va ~= vb then return va > vb end
		return a.name < b.name
	end)
	f.totals:SetText((L("Gremio: |cffffffff%d|r noches de banda · |cffffffff%d|r victorias · |cffffffff%d|r intentos fallidos · |cffffffff%d|r jefes distintos · clic en un jugador para ver sus logros"))
		:format(data.nights, kills, wipes, distinct))
	f.stats:SetItems(list)
end

local function RefreshCustom(f)
	local defs = CustomDefs()
	local grants = CustomGrants()
	local count = {}
	for _, g in ipairs(grants) do count[g.id] = (count[g.id] or 0) + 1 end
	local found
	for _, d in ipairs(defs) do d.count = count[d.id] or 0; if d.id == state.custom then found = d end end
	if not found and defs[1] then state.custom = defs[1].id; found = defs[1] end
	local holders = {}
	if found then for _, g in ipairs(grants) do if g.id == found.id then holders[#holders + 1] = g end end end
	table.sort(holders, function(a, b) return (a.at or 0) > (b.at or 0) end)
	f.defs:SetItems(defs)
	f.noDefs:SetShown(#defs == 0)
	f.cTitle:SetText(found and ((L("Quién tiene «%s»")):format(found.n or "?")) or L("Elegí un logro"))
	f.holders:SetItems(holders)
	f.noHolders:SetShown(found ~= nil and #holders == 0)
	local edit = H.CanEdit() and true or false
	local on = edit and found ~= nil
	f.newBtn:SetShown(edit); f.editBtn:SetShown(on); f.delBtn:SetShown(on)
	f.grantWho:SetShown(on); f.grantNote:SetShown(on); f.grantBtn:SetShown(on)
	if on then f.grantWho:Refresh() end
end

local function RefreshFeed(f, data)
	local out = {}
	local me = H.Me()
	for _, e in ipairs(data.feed) do
		local ok = state.feed == "all" or e.kind == state.feed or (state.feed == "me" and e.who == me)
		if ok then out[#out + 1] = e end
		if #out >= 500 then break end
	end
	f.feedD:Refresh()
	f.feedN:SetText((L("%d entradas")):format(#out))
	f.feed:SetItems(out)
	f.noFeed:SetShown(#out == 0)
end

local function Refresh(f)
	local data = Compute()
	for _, b in ipairs(f.tabs) do b:SetAlpha(b.key == state.tab and 1 or 0.6) end
	for key, pane in pairs(f.panes) do pane:SetShown(key == state.tab) end
	local p = f.panes[state.tab]
	if state.tab == "bosses" then RefreshBosses(p, data)
	elseif state.tab == "players" then RefreshPlayers(p, data)
	elseif state.tab == "stats" then RefreshStats(p, data)
	elseif state.tab == "custom" then RefreshCustom(p)
	else RefreshFeed(p, data) end
end

local achWin
function RefreshWin() if achWin and achWin:IsShown() then Refresh(achWin.content) end end

function H.ShowAchievements(name)
	if not achWin then
		local w = UI.Window("GuildHubAchievements", L("Logros y medallas"), 920, 600)
		w.icon:SetTexture("Interface\\Icons\\INV_Misc_Ribbon_01")
		local c = CreateFrame("Frame", nil, w)
		c:SetPoint("TOPLEFT", 10, -38); c:SetPoint("BOTTOMRIGHT", -10, 10)
		w.content = c
		Build(c)
		local later = H.Debounce(1, RefreshWin)
		H:On("GH_DATA_CHANGED", function(coll) if coll == "raids" or coll == "ach" or coll == "loot" or not coll then later() end end)
		H:On("GH_ROSTER_UPDATED", function() if state.tab == "custom" then later() end end)
		achWin = w
	end
	if name then state.player = name; state.tab = "players" end
	achWin:Show()
	Refresh(achWin.content)
end
H.LT(MEDAL_NAME)
H.LT(FEED_FILTER)
