-- GuildHub :: resúmenes
--   · Después de cada jefe: una ventanita con resultado, tiempo, muertes, los mejores, cómo te
--     fue a vos contra tu promedio y quién empezó sin frasco o sin comida.
--   · Resumen de la noche: jefes, tiempos, muertes, los mejores, botín y consumibles de cada
--     jugador en todos los jefes; se puede copiar para Discord.
--   · Mi progreso: tu DPS/HPS en cada jefe a lo largo del tiempo, contra tu promedio y tu mejor.
-- Todo sale de los encuentros que ya guarda GuildHub (no manda nada nuevo por la red).
local _, H = ...
local L = H.L
local UI = H.UI
local D = H.Data
local RL = H.RaidLog

local S = {}
H.Summary = S

local function FmtTime(s)
	s = math.floor((s or 0) + 0.5)
	if s >= 3600 then return ("%d:%02d:%02d"):format(math.floor(s / 3600), math.floor(s % 3600 / 60), s % 60) end
	return ("%d:%02d"):format(math.floor(s / 60), s % 60)
end

local function IsHealer(row)
	return (row.heal or 0) > (row.dmg or 0)
end

-- Los n mejores de un campo: "A 1.2k · B 1.1k".
local function Top(rec, field, n, filter)
	local list = {}
	for name, row in pairs(rec.p or {}) do
		local v = row[field]
		if v and v > 0 and (not filter or filter(row)) then list[#list + 1] = { name = name, c = row.c, v = v } end
	end
	table.sort(list, function(a, b) return a.v > b.v end)
	local out = {}
	for i = 1, math.min(n, #list) do out[i] = list[i] end
	return out
end

local function TopText(list, plain)
	local parts = {}
	for _, e in ipairs(list) do
		parts[#parts + 1] = (plain and H.Short(e.name) or H.ColorName(e.name, e.c)) .. " " .. H.Abbrev(e.v)
	end
	return table.concat(parts, " · ")
end

-- Categorías de consumibles que tenía cada jugador al empezar: { flask = true, ... }.
local function ConsOf(rec, name)
	local ids = rec.cons and rec.cons[name]
	local out = {}
	for _, id in ipairs(ids or {}) do
		local sname = C_Spell and C_Spell.GetSpellName and H.Plain(C_Spell.GetSpellName(id))
		local cat = D.ConsCat(id, sname)
		if cat then out[cat] = true end
	end
	return out
end

S.ConsOf = ConsOf

-- Cuánto dura cada tipo (para las noches viejas, que no guardaban el tiempo restante).
local CONS_DUR = { flask = 7200, elixir = 3600, food = 900, weapon = 1800 }

-- Cuenta cuántos consumibles tomó un jugador a lo largo de los jefes de la noche (en orden).
-- Uno es nuevo si no lo tenía en el jefe anterior, si le queda más tiempo que el que debía
-- quedarle, o (sin ese dato) si ya pasó lo que dura.
local function CountUsed(c, rec, name)
	local ids = rec.cons and rec.cons[name] or {}
	local left = rec.cl and rec.cl[name]
	local at = rec.at or 0
	c.track = c.track or {}
	c.used = c.used or {}
	local seen = {}
	for i, id in ipairs(ids) do
		local sname = C_Spell and C_Spell.GetSpellName and H.Plain(C_Spell.GetSpellName(id))
		local cat = D.ConsCat(id, sname)
		if cat then
			seen[id] = true
			local rem = left and tonumber(left[i])
			if rem and rem < 0 then rem = nil end
			local t = c.track[id]
			local new
			if not t then new = true
			elseif rem and t.rem then new = rem > t.rem - (at - t.at) + 60
			elseif t.on then new = at - t.start > (CONS_DUR[cat] or 3600)
			else new = true end
			if new then
				c.used[cat] = (c.used[cat] or 0) + 1
				t = { start = at }
			end
			t.on, t.at, t.rem = true, at, rem
			c.track[id] = t
		end
	end
	for id, t in pairs(c.track) do if not seen[id] then t.on = false end end
end

-- Encuentros de este jefe (por id o nombre) de un jugador, viejos primero.
local function History(name, boss, encID)
	return RL.Encounters(function(r)
		return (r.enc == encID and encID) or r.name == boss
	end), name
end

-- Promedio y mejor de un jugador en un jefe (sólo victorias), sin contar `skip`.
local function Personal(name, rec, field, skip)
	local sum, n, best, bestAt = 0, 0, nil, nil
	for _, r in ipairs((History(name, rec.name, rec.enc))) do
		local row = r.ok and r ~= skip and r.p and r.p[name]
		local v = row and row[field]
		if v and v > 0 then
			sum, n = sum + v, n + 1
			if not best or v > best then best, bestAt = v, r.at end
		end
	end
	return n > 0 and sum / n or nil, best, bestAt, n
end

local function Pct(a, b)
	if not a or not b or b <= 0 then return "" end
	local p = (a - b) / b * 100
	return p >= 0 and ("|cff40ff40+%.0f%%|r"):format(p) or ("|cffff4040%.0f%%|r"):format(p)
end

-------------------------------------------------------------------------------
-- Después de cada jefe
-------------------------------------------------------------------------------
local bossWin

local function AttemptOf(rec)
	local n = 0
	for _, r in ipairs(RL.Encounters(function(r) return r.enc == rec.enc end)) do
		if r.day == rec.day and (r.at or 0) <= (rec.at or 0) then n = n + 1 end
	end
	return math.max(1, n)
end

-------------------------------------------------------------------------------
-- Daño evitable y fuego amigo (con lo que el medidor del juego marca como evitable
-- y con quién pegó cada golpe).
-------------------------------------------------------------------------------
local avoidSet, avoidSig

-- Hechizos que el juego marcó como evitables en algún intento registrado.
local function AvoidableSpells()
	local all = RL.Encounters()
	local sig = #all
	if avoidSet and avoidSig == sig then return avoidSet end
	local set = {}
	for _, r in ipairs(all) do
		for _, h in ipairs(r.hurt or {}) do if h.av and h.id then set[h.id] = true end end
		for _, row in pairs(r.p or {}) do
			for _, e in ipairs(row.sp and row.sp.tk or {}) do if e.av and e.id then set[e.id] = true end end
		end
	end
	avoidSet, avoidSig = set, sig
	return set
end
S.AvoidableSpells = AvoidableSpells

-- Jugador de la banda por nombre corto o completo (para saber si un golpe vino de un compañero).
local function RaidMember(rec, who)
	if type(who) ~= "string" or who == "" then return nil end
	if rec.p[who] then return who end
	local full = H.FullName(who)
	if full and rec.p[full] then return full end
	for name in pairs(rec.p) do if H.Short(name) == who then return name end end
end

-- Para un intento: muertes evitables, daño evitable por jugador y fuego amigo.
function S.Avoid(rec)
	local set = AvoidableSpells()
	local out = { deaths = {}, av = {}, ff = {}, ffDeaths = {} }
	for _, d in ipairs(rec.deaths or {}) do
		local killer = RaidMember(rec, d.by)
		if killer and killer ~= d.n then
			out.ffDeaths[#out.ffDeaths + 1] = { n = d.n, by = killer, sn = d.sn, s = d.s, t = d.t }
		elseif d.s and set[d.s] then
			out.deaths[#out.deaths + 1] = { n = d.n, sn = d.sn, s = d.s, t = d.t }
		end
	end
	for name, row in pairs(rec.p or {}) do
		if (row.av or 0) > 0 then out.av[name] = row.av end
		for _, e in ipairs(row.sp and row.sp.tk or {}) do
			if e.uc and not e.mob and e.u then
				local src = RaidMember(rec, e.u)
				if src and src ~= name then
					out.ff[#out.ff + 1] = { from = src, to = name, a = e.a or 0, id = e.id }
				end
			end
		end
	end
	return out
end

local function SpellName(id, sn)
	if sn and sn ~= "" then return sn end
	return id and C_Spell and C_Spell.GetSpellName and H.Plain(C_Spell.GetSpellName(id)) or "?"
end

local function BossLines(rec, plain)
	local lines = {}
	local attempt = AttemptOf(rec)
	local result = rec.ok and (L("Victoria en %s")):format(FmtTime(rec.dur)) or (L("Derrota a los %s")):format(FmtTime(rec.dur))
	lines[#lines + 1] = (plain and "%s · " .. L("intento %d") or (rec.ok and "|cff40ff40%s|r" or "|cffff4040%s|r") .. "  |cffaaaaaa" .. L("intento %d") .. "|r"):format(result, attempt)
	local deaths = rec.deaths or {}
	if #deaths > 0 then
		local parts = {}
		for i, d in ipairs(deaths) do
			if i > 5 then parts[#parts + 1] = ("+%d"):format(#deaths - 5) break end
			local c = rec.p[d.n] and rec.p[d.n].c
			parts[#parts + 1] = (plain and H.Short(d.n) or H.ColorName(d.n, c)) .. (d.t and (" " .. FmtTime(d.t)) or "")
		end
		lines[#lines + 1] = (L("Muertes (%d): %s")):format(#deaths, table.concat(parts, ", "))
	else
		lines[#lines + 1] = L("Sin muertes.")
	end
	local av = S.Avoid(rec)
	if #av.deaths > 0 then
		local parts = {}
		for _, d in ipairs(av.deaths) do parts[#parts + 1] = (plain and H.Short(d.n) or H.ColorName(d.n, rec.p[d.n] and rec.p[d.n].c)) .. " (" .. SpellName(d.s, d.sn) .. ")" end
		lines[#lines + 1] = (L("Muertes evitables (%d): %s")):format(#av.deaths, table.concat(parts, ", "))
	end
	if #av.ffDeaths > 0 then
		local parts = {}
		for _, d in ipairs(av.ffDeaths) do parts[#parts + 1] = (L("%s por %s")):format(H.Short(d.n), H.Short(d.by)) end
		lines[#lines + 1] = L("Muertes por fuego amigo: ") .. table.concat(parts, ", ")
	end
	local dps = Top(rec, "dps", 3)
	if #dps > 0 then lines[#lines + 1] = L("Más DPS: ") .. TopText(dps, plain) end
	local hps = Top(rec, "hps", 3, IsHealer)
	if #hps > 0 then lines[#lines + 1] = L("Más HPS: ") .. TopText(hps, plain) end
	return lines
end

local function MyLine(rec)
	local me = H.Me()
	local row = me and rec.p and rec.p[me]
	if not row then return nil end
	local field = IsHealer(row) and "hps" or "dps"
	local v = row[field]
	if not v or v <= 0 then return nil end
	local avg, best = Personal(me, rec, field, rec)
	local label = field == "hps" and L("Tu HPS") or L("Tu DPS")
	if not avg then return ("%s: |cffffffff%s|r  |cff888888%s|r"):format(label, H.Abbrev(v), L("(primera vez que se registra)")) end
	local s = (L("%s: |cffffffff%s|r · tu promedio %s %s · tu mejor %s")):format(label, H.Abbrev(v), H.Abbrev(avg), Pct(v, avg), H.Abbrev(best))
	if rec.ok and v > best then s = s .. L("  |cffffd100¡récord personal!|r") end
	return s
end

local function MissingCons(rec)
	if not rec.cons then return nil end
	local noFlask, noFood = {}, {}
	for name, row in pairs(rec.p or {}) do
		local c = ConsOf(rec, name)
		if not c.flask and not c.elixir then noFlask[#noFlask + 1] = H.ColorName(name, row.c) end
		if not c.food then noFood[#noFood + 1] = H.ColorName(name, row.c) end
	end
	table.sort(noFlask); table.sort(noFood)
	local out = {}
	if #noFlask > 0 then out[#out + 1] = L("|cffff9933Sin frasco ni elixires:|r ") .. table.concat(noFlask, ", ") end
	if #noFood > 0 then out[#out + 1] = L("|cffff9933Sin comida:|r ") .. table.concat(noFood, ", ") end
	if #out == 0 then out[1] = L("|cff40ff40Todos empezaron con frasco o elixires y comida.|r") end
	return out
end

-------------------------------------------------------------------------------
-- Cartel de la derrota en vivo: reloj desde el wipe, quién sigue muerto, desconectado o
-- fuera de la instancia, los últimos intentos del jefe en barras, la primera muerte y, para
-- el líder y los asistentes, «Pull en 10» y «Descanso 5 min».
-------------------------------------------------------------------------------
local WIPE_LIVE = 900   -- después de 15 minutos ya no es «en vivo»
local breakEnd

local function CanLead()
	if not IsInRaid() then return IsInGroup() and H.Plain(UnitIsGroupLeader("player")) or false end
	return H.Plain(UnitIsGroupLeader("player")) or H.Plain(UnitIsGroupAssistant("player")) or false
end

-- Quién falta: muertos, desconectados y fuera de la instancia (nombres ya coloreados)
local function Waiting()
	local dead, off, away = {}, {}, {}
	if not IsInRaid() then return dead, off, away end
	local myZone = H.Plain(GetRealZoneText and GetRealZoneText())
	for i = 1, GetNumGroupMembers() do
		local name, _, _, _, _, class, zone, online, isDead = GetRaidRosterInfo(i)
		name, class, zone, online, isDead = H.Plain(name), H.Plain(class), H.Plain(zone), H.Plain(online), H.Plain(isDead)
		if name then
			local c = H.ColorName(name, class)
			if online == false then off[#off + 1] = c
			elseif zone and myZone and zone ~= myZone then away[#away + 1] = c
			elseif isDead or H.Plain(UnitIsDeadOrGhost("raid" .. i)) then dead[#dead + 1] = c end
		end
	end
	return dead, off, away
end

-- Últimos 8 intentos de ese jefe (el actual incluido)
local function LastTries(rec)
	local all = RL.Encounters(function(r) return r.enc == rec.enc end)
	local out = {}
	for i = math.max(1, #all - 7), #all do out[#out + 1] = all[i] end
	return out
end

local function FirstDeath(rec)
	local d = rec.deaths and rec.deaths[1]
	if not d then return nil end
	local c = rec.p[d.n] and rec.p[d.n].c
	return (L("Primera muerte: %s por %s a los %s")):format(H.ColorName(d.n, c), SpellName(d.s, d.sn), FmtTime(d.t or 0))
end

local function DrawTries(w, rec)
	local tries = LastTries(rec)
	local maxDur = 1
	for _, r in ipairs(tries) do maxDur = math.max(maxDur, r.dur or 0) end
	local byHP = RL.BossHP(rec.enc) ~= nil
	local W, Hh = w.chart:GetWidth(), 44
	local bw = math.floor(W / 8) - 6
	for i = 1, 8 do
		local b = w.bars[i]
		local r = tries[i]
		if r then
			local frac = byHP and (RL.Progress(r) or 0) or ((r.dur or 0) / maxDur)
			local cur = r == rec or (r.id and r.id == rec.id)
			b:ClearAllPoints()
			b:SetPoint("BOTTOMLEFT", w.chart, "BOTTOMLEFT", (i - 1) * (bw + 6), 14)
			b:SetSize(bw, math.max(2, frac * Hh))
			if r.ok then b.tex:SetVertexColor(0.25, 0.8, 0.25, 1) else b.tex:SetVertexColor(cur and 1 or 0.7, 0.25, 0.25, cur and 1 or 0.7) end
			b.edge:SetShown(cur)
			b.lab:SetText(byHP and (r.ok and L("vict.") or ("%d%%"):format(frac * 100)) or FmtTime(r.dur or 0))
			b.lab:SetTextColor(cur and 1 or 0.6, cur and 0.85 or 0.6, cur and 0.3 or 0.6)
			b:Show()
		else
			b:Hide()
		end
	end
	w.chartTitle:SetText(byHP and L("Últimos intentos · cuánto se le bajó al jefe") or L("Últimos intentos · duración (la vida del jefe se aprende con la primera victoria)"))
end

local function BuildWipe(w)
	local p = CreateFrame("Frame", nil, w)
	p:SetPoint("TOPLEFT", 12, -36); p:SetPoint("TOPRIGHT", -12, -36); p:SetHeight(180)
	w.wipe = p
	p.clock = UI.Text(p, "GameFontNormalLarge", ""); p.clock:SetPoint("TOPLEFT", 0, 0)
	p.brk = UI.Text(p, "GameFontHighlight", ""); p.brk:SetPoint("LEFT", p.clock, "RIGHT", 12, 0)
	p.pull = UI.Button(p, L("Pull en 10"), 90, 20, function() S.Pull(10) end, L("Cuenta regresiva de 10 segundos para toda la banda, tengan o no GuildHub."))
	p.pull:SetPoint("TOPRIGHT", 0, 2)
	p.rest = UI.Button(p, L("Descanso 5 min"), 110, 20, function() S.StartBreak(300) end, L("Lo anuncia en la banda y muestra el contador a los que tienen GuildHub."))
	p.rest:SetPoint("RIGHT", p.pull, "LEFT", -6, 0)
	p.first = UI.Text(p, "GameFontHighlightSmall", ""); p.first:SetPoint("TOPLEFT", 0, -26); p.first:SetPoint("RIGHT", 0, 0); p.first:SetJustifyH("LEFT")
	w.chart = CreateFrame("Frame", nil, p)
	w.chart:SetPoint("TOPLEFT", 0, -44); w.chart:SetPoint("TOPRIGHT", 0, -44); w.chart:SetHeight(76)
	local bg = w.chart:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); bg:SetColorTexture(0, 0, 0, 0.3)
	w.chartTitle = UI.Text(w.chart, "GameFontDisableSmall", ""); w.chartTitle:SetPoint("TOPLEFT", 4, -2)
	w.bars = {}
	for i = 1, 8 do
		local b = CreateFrame("Frame", nil, w.chart)
		b.tex = b:CreateTexture(nil, "ARTWORK"); b.tex:SetAllPoints(); b.tex:SetTexture(UI.WHITE)
		b.edge = b:CreateTexture(nil, "OVERLAY"); b.edge:SetPoint("TOPLEFT", -1, 1); b.edge:SetPoint("TOPRIGHT", 1, 1); b.edge:SetHeight(2); b.edge:SetColorTexture(1, 0.85, 0.3, 1)
		b.lab = b:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall"); b.lab:SetPoint("TOP", b, "BOTTOM", 0, -1)
		w.bars[i] = b
	end
	p.wait = UI.Text(p, "GameFontHighlightSmall", ""); p.wait:SetPoint("TOPLEFT", 0, -126); p.wait:SetPoint("RIGHT", 0, 0)
	p.wait:SetJustifyH("LEFT"); p.wait:SetJustifyV("TOP"); p.wait:SetHeight(50)
	local acc = 1
	p:SetScript("OnUpdate", function(self, e)
		acc = acc + e
		if acc < 0.5 then return end
		acc = 0
		local rec = w.rec
		if not rec then return end
		local since = H.Now() - ((rec.at or 0) + (rec.dur or 0))
		self.clock:SetText((L("|cffff4040Derrota|r hace %s")):format(FmtTime(math.max(0, since))))
		local left = breakEnd and breakEnd - GetTime()
		self.brk:SetText(left and left > 0 and (L("|cff60c0ffDescanso: %s|r")):format(FmtTime(left)) or "")
		local dead, off, away = Waiting()
		local parts = {}
		if #dead > 0 then parts[#parts + 1] = (L("|cffff6060Siguen muertos (%d):|r %s")):format(#dead, table.concat(dead, ", ")) end
		if #off > 0 then parts[#parts + 1] = (L("|cffaaaaaaDesconectados:|r %s")):format(table.concat(off, ", ")) end
		if #away > 0 then parts[#parts + 1] = (L("|cffffd100Fuera de la instancia:|r %s")):format(table.concat(away, ", ")) end
		self.wait:SetText(#parts > 0 and table.concat(parts, "\n") or L("|cff40ff40Están todos vivos y adentro.|r"))
		local lead = CanLead()
		self.pull:SetEnabled(lead); self.rest:SetEnabled(lead)
	end)
	p:SetScript("OnSizeChanged", function() if w.rec then DrawTries(w, w.rec) end end)
end

-- Cuenta regresiva: la del juego si existe; si no, avisos de banda 10, 5, 3, 2, 1
function S.Pull(secs)
	if not CanLead() then H.Print(L("Sólo el líder o un asistente puede hacerlo.")) return end
	if C_PartyInfo and C_PartyInfo.DoCountdown then
		local ok = pcall(C_PartyInfo.DoCountdown, secs)
		if ok then return end
	end
	local ch = IsInRaid() and "RAID_WARNING" or "PARTY"
	H.SendChat((L("Pull en %d")):format(secs), ch)
	for _, t in ipairs({ 5, 3, 2, 1 }) do
		if t < secs then C_Timer.After(secs - t, function() H.SendChat(tostring(t), ch) end) end
	end
	C_Timer.After(secs, function() H.SendChat(L("¡Pull!"), ch) end)
end

local function BreakTick(s)
	breakEnd = GetTime() + s
	local mine = breakEnd
	C_Timer.After(s, function()
		if breakEnd ~= mine then return end
		breakEnd = nil
		H.Print(L("Terminó el descanso.")); UI.Toast(L("Terminó el descanso."), "warn", 5)
		if PlaySound and SOUNDKIT and SOUNDKIT.RAID_WARNING then pcall(PlaySound, SOUNDKIT.RAID_WARNING) end
	end)
end

function S.StartBreak(s)
	if not CanLead() then H.Print(L("Sólo el líder o un asistente puede hacerlo.")) return end
	local ch = IsInRaid() and "RAID_WARNING" or "PARTY"
	H.SendChat((L("Descanso de %d minutos.")):format(s / 60), ch)
	BreakTick(s)
	if H.Comm and not H.MessagingLocked() then H.Comm:Send("BRK", { s = s }, IsInRaid() and "RAID" or "PARTY") end
end

if H.Comm then
	H.Comm:Register("BRK", function(sender, data)
		if type(data) ~= "table" or type(data.s) ~= "number" or data.s <= 0 or data.s > 1800 then return end
		if sender == H.Me() then return end
		BreakTick(data.s)
		H.Print((L("%s empezó un descanso de %d minutos.")):format(H.Short(sender), data.s / 60))
	end)
end

local function ShowBoss(rec)
	if not bossWin then
		local w = UI.Window("GuildHubBossSummary", "", 460, 300)
		w.icon:SetTexture("Interface\\Icons\\Achievement_Boss_Ragnaros")
		w.text = UI.ScrollText(w, "GameFontHighlightSmall")
		w.text:SetPoint("TOPLEFT", 12, -38); w.text:SetPoint("BOTTOMRIGHT", -12, 62)
		w.detail = UI.Button(w, L("Ver detalle"), 100, 22, function() if w.rec and H.ShowEncounterDetail then H.ShowEncounterDetail(w.rec) end end)
		w.detail:SetPoint("BOTTOMLEFT", 10, 34)
		w.say = UI.Button(w, L("Anunciar en banda"), 140, 22, function()
			local r = w.rec
			if not r then return end
			local ch = IsInRaid() and "RAID" or IsInGroup() and "PARTY"
			if not ch then H.Print(L("No estás en grupo.")) return end
			local l = BossLines(r, true)
			H.SendChat(("[GuildHub] %s: %s. %s"):format(r.name or "?", l[1], l[2] or ""), ch)
			if l[3] then H.SendChat("[GuildHub] " .. l[3], ch) end
		end)
		w.say:SetPoint("LEFT", w.detail, "RIGHT", 6, 0)
		w.night = UI.Button(w, L("Resumen de la noche"), 150, 22, function() S.ShowNight(w.rec and w.rec.day) end)
		w.night:SetPoint("LEFT", w.say, "RIGHT", 6, 0)
		w.auto = UI.Check(w, L("Mostrar después de cada jefe"), function() return H.db.bossPopup ~= false end,
			function(v) H.db.bossPopup = v and true or false end)
		w.auto:SetPoint("BOTTOMLEFT", 12, 12)
		BuildWipe(w)
		bossWin = w
	end
	local w = bossWin
	w.rec = rec
	w.title:SetText(("%s · %s"):format(rec.name or "?", rec.zone or ""))
	local live = not rec.ok and H.Now() - ((rec.at or 0) + (rec.dur or 0)) < WIPE_LIVE
	w.wipe:SetShown(live)
	w:SetHeight(live and 480 or 300)
	w.text:ClearAllPoints()
	w.text:SetPoint("TOPLEFT", 12, live and -222 or -38); w.text:SetPoint("BOTTOMRIGHT", -12, 62)
	if live then
		w.wipe.first:SetText(FirstDeath(rec) or L("|cff888888Sin muertes registradas.|r"))
		DrawTries(w, rec)
	end
	local lines = BossLines(rec)
	local mine = MyLine(rec)
	if mine then lines[#lines + 1] = mine end
	for _, l in ipairs(MissingCons(rec) or {}) do lines[#lines + 1] = l end
	if not rec.meter then lines[#lines + 1] = L("|cff888888Sin datos del medidor de daño en este intento.|r") end
	w.text:SetText(table.concat(lines, "\n\n"))
	w.detail:SetEnabled(H.ShowEncounterDetail ~= nil)
	w.auto:Refresh()
	w:Show()
end
S.ShowBoss = ShowBoss

H:On("GH_ENCOUNTER_SAVED", function(rec)
	if type(rec) ~= "table" or rec.kind ~= "raid" or H.db.bossPopup == false or not H.ModuleOn("analysis") then return end
	C_Timer.After(1, function()
		if InCombatLockdown() then return end
		local ok, err = pcall(ShowBoss, rec)
		if not ok then geterrorhandler()(err) end
	end)
end)
H:On("ENCOUNTER_START", function() if bossWin then bossWin:Hide() end end)

-------------------------------------------------------------------------------
-- Resumen de la noche
-------------------------------------------------------------------------------
local nightWin
local nightDay

local CONS_COLS = { { key = "flask", label = "Frasco" }, { key = "elixir", label = "Elixires" }, { key = "food", label = "Comida" }, { key = "weapon", label = "Arma" } }

local function CoreName(id)
	local r = id and H.G().rosters[id]
	return r and not r.del and r.name or nil
end

-- Noches de banda: fecha + core. Si un jefe no tiene core detectado, va con el grupo de ese
-- día que comparte al menos la mitad de la gente (así dos grupos del mismo día no se mezclan).
local nightsCache, nightsBy, nightsAt = nil, nil, -10
local function Nights()
	-- se pide varias veces seguidas al abrir el resumen: guardar por unos segundos
	if nightsCache and GetTime() - nightsAt < 3 then return nightsCache, nightsBy end
	local list = RL.Encounters(function(r) return RL.Kind(r) == "raid" end)
	local by, out, clusters = {}, {}, {}
	for _, r in ipairs(list) do
		local day = r.day or "?"
		local cl = clusters[day] or {}
		clusters[day] = cl
		local key
		if r.core then
			key = day .. "|" .. r.core
		else
			local bestHit = 0
			for _, c in ipairs(cl) do
				local hit, total = 0, 0
				for n in pairs(r.p or {}) do total = total + 1; if c.p[n] then hit = hit + 1 end end
				local f = total > 0 and hit / total or 0
				if f >= 0.5 and f > bestHit then key, bestHit = c.key, f end
			end
			key = key or (day .. "|#" .. (#cl + 1))
		end
		local c
		for _, x in ipairs(cl) do if x.key == key then c = x end end
		if not c then c = { key = key, p = {} }; cl[#cl + 1] = c end
		for n in pairs(r.p or {}) do c.p[n] = true end
		local n = by[key]
		if not n then
			n = { key = key, day = day, core = r.core, at = r.dayAt or r.at or 0, zl = {}, zones = {}, encs = {} }
			by[key] = n; out[#out + 1] = n
		end
		n.core = n.core or r.core
		n.encs[#n.encs + 1] = r
		if r.zone and not n.zones[r.zone] then n.zones[r.zone] = true; n.zl[#n.zl + 1] = r.zone end
	end
	table.sort(out, function(a, b) return a.at > b.at end)
	nightsCache, nightsBy, nightsAt = out, by, GetTime()
	return out, by
end

local function NightEncounters(key)
	local _, by = Nights()
	if by[key] then return by[key].encs end
	-- una fecha sola (sin core): todos los de ese día
	local out = {}
	for _, n in pairs(by) do if n.day == key then for _, r in ipairs(n.encs) do out[#out + 1] = r end end end
	table.sort(out, function(a, b) return (a.at or 0) < (b.at or 0) end)
	return out
end

local function NightData(day)
	local encs = NightEncounters(day)
	local d = { encs = encs, kills = 0, wipes = 0, combat = 0, deaths = {}, dps = {}, hps = {}, ki = {}, di = {}, cons = {}, bosses = {}, zones = {}, class = {} }
	local _, by = Nights()
	d.coreName = by[day] and CoreName(by[day].core)
	if #encs == 0 then return d end
	d.first, d.last = encs[1].at or 0, 0
	local bossOrder = {}
	for _, r in ipairs(encs) do
		if r.ok then d.kills = d.kills + 1 else d.wipes = d.wipes + 1 end
		d.combat = d.combat + (r.dur or 0)
		d.last = math.max(d.last, (r.at or 0) + (r.dur or 0))
		if r.zone and not d.zones[r.zone] then d.zones[r.zone] = true; d.zones[#d.zones + 1] = r.zone end
		local b = d.bosses[r.name]
		if not b then b = { name = r.name, tries = 0, deaths = 0 }; d.bosses[r.name] = b; bossOrder[#bossOrder + 1] = b end
		b.tries = b.tries + 1
		b.deaths = b.deaths + #(r.deaths or {})
		if r.ok then b.kill = r.dur end
		for name, row in pairs(r.p or {}) do
			d.class[name] = row.c or d.class[name]
			if row.dt then d.deaths[name] = (d.deaths[name] or 0) + row.dt end
			if row.ki then d.ki[name] = (d.ki[name] or 0) + row.ki end
			if row.di then d.di[name] = (d.di[name] or 0) + row.di end
			if r.ok and row.dps and row.dps > 0 and not IsHealer(row) then
				local e = d.dps[name] or { s = 0, n = 0 }; e.s, e.n = e.s + row.dps, e.n + 1; d.dps[name] = e
			end
			if r.ok and row.hps and row.hps > 0 and IsHealer(row) then
				local e = d.hps[name] or { s = 0, n = 0 }; e.s, e.n = e.s + row.hps, e.n + 1; d.hps[name] = e
			end
			if r.cons then
				local c = d.cons[name] or { pulls = 0 }
				d.cons[name] = c
				c.pulls = c.pulls + 1
				for cat in pairs(ConsOf(r, name)) do c[cat] = (c[cat] or 0) + 1 end
				CountUsed(c, r, name)
			end
		end
	end
	-- evitable y fuego amigo
	d.avDeaths, d.avDmg, d.ff, d.ffDeaths = {}, {}, {}, {}
	for _, r in ipairs(encs) do
		local av = S.Avoid(r)
		for _, x in ipairs(av.deaths) do x.boss = r.name; d.avDeaths[#d.avDeaths + 1] = x end
		for _, x in ipairs(av.ffDeaths) do x.boss = r.name; d.ffDeaths[#d.ffDeaths + 1] = x end
		for name, v in pairs(av.av) do d.avDmg[name] = (d.avDmg[name] or 0) + v end
		for _, x in ipairs(av.ff) do
			local k = x.from .. ">" .. x.to
			local e = d.ff[k]
			if not e then e = { from = x.from, to = x.to, a = 0 }; d.ff[k] = e end
			e.a = e.a + x.a
		end
	end
	d.bossList = bossOrder
	-- botín de la noche
	d.loot = {}
	for _, l in ipairs(H.Loot and H.Loot.List and H.Loot.List() or {}) do
		if (l.at or 0) >= d.first - 1800 and (l.at or 0) <= d.last + 3600 and (not l.kind or l.kind == "raid") then d.loot[#d.loot + 1] = l end
	end
	return d
end

local function Ranked(map, avg, n)
	local list = {}
	for name, v in pairs(map) do list[#list + 1] = { name = name, v = avg and v.s / v.n or v } end
	table.sort(list, function(a, b) return a.v > b.v end)
	for i = #list, n + 1, -1 do list[i] = nil end
	return list
end

-- Dónde se fue el tiempo de una noche: pelea, esperas entre intentos del mismo jefe,
-- traslados al jefe siguiente y descansos (una espera de 10 minutos o más).
local REST_GAP = 600
local function NightTimes(d)
	local t = { fight = 0, retry = 0, travel = 0, rest = 0, gaps = {} }
	local prev
	for _, r in ipairs(d.encs) do
		t.fight = t.fight + (r.dur or 0)
		if prev then
			local gap = (r.at or 0) - ((prev.at or 0) + (prev.dur or 0))
			if gap > 0 then
				local kind = gap >= REST_GAP and "rest" or (r.name == prev.name and "retry" or "travel")
				t[kind] = t[kind] + gap
				t.gaps[#t.gaps + 1] = { len = gap, after = prev, nextEnc = r, kind = kind, at = (prev.at or 0) + (prev.dur or 0) }
			end
		end
		prev = r
	end
	t.total = math.max(1, (d.last or 0) - (d.first or 0))
	t.perHour = #d.encs / (t.total / 3600)
	return t
end
S.NightTimes = NightTimes

-- Parte de pelea de las últimas noches (para comparar)
local function AvgFightShare(skipKey)
	local sum, n = 0, 0
	for i, night in ipairs((Nights())) do
		if i > 12 then break end
		if night.key ~= skipKey then
			local encs = night.encs
			if #encs >= 2 then
				local first, last, fight = encs[1].at or 0, 0, 0
				for _, r in ipairs(encs) do fight = fight + (r.dur or 0); last = math.max(last, (r.at or 0) + (r.dur or 0)) end
				if last > first then sum, n = sum + fight / (last - first), n + 1 end
			end
		end
	end
	return n > 0 and sum / n or nil
end

local GAP_NAME = { retry = "entre intentos", travel = "traslado", rest = "descanso" }

local function TimeLines(d, plain, key)
	local B = plain and "**" or "|cffffd100"
	local E = plain and "**" or "|r"
	local t = NightTimes(d)
	local function P(v) return ("%d%%"):format(v / t.total * 100 + 0.5) end
	local out = {}
	out[#out + 1] = (L("%sDónde se fue el tiempo:%s pelea %s (%s) · entre intentos %s (%s) · traslados %s (%s) · descansos %s (%s) · %.1f intentos por hora")):format(
		B, E, FmtTime(t.fight), P(t.fight), FmtTime(t.retry), P(t.retry), FmtTime(t.travel), P(t.travel), FmtTime(t.rest), P(t.rest), t.perHour)
	local avg = AvgFightShare(key)
	if avg then out[#out + 1] = (L("Pelea esta noche: %d%% del tiempo · en tus últimas noches: %d%%")):format(t.fight / t.total * 100 + 0.5, avg * 100 + 0.5) end
	local gaps = {}
	for _, g in ipairs(t.gaps) do gaps[#gaps + 1] = g end
	table.sort(gaps, function(a, b) return a.len > b.len end)
	if #gaps > 0 then
		local parts = {}
		for i = 1, math.min(5, #gaps) do
			local g = gaps[i]
			parts[#parts + 1] = ("%s %s (%s, %s %s)"):format(FmtTime(g.len), L(GAP_NAME[g.kind]), date("%H:%M", g.at), g.after.ok and L("después de matar a") or L("después de un intento a"), g.after.name or "?")
		end
		out[#out + 1] = (L("%sEsperas más largas:%s %s")):format(B, E, table.concat(parts, " · "))
	end
	return out
end

-- Franja de la noche: cada intento como bloque (verde victoria, rojo derrota) y las esperas
-- entre ellos (gris; más oscuro si fue descanso). La hora va debajo.
local function StripTip(self)
	local x = self.info
	if not x then return end
	GameTooltip:SetOwner(self, "ANCHOR_TOP")
	if x.enc then
		local r = x.enc
		GameTooltip:SetText(r.name or "?", 1, 1, 1)
		GameTooltip:AddLine((L("Intento %d · %s · %s")):format(x.n, r.ok and L("victoria") or L("derrota"), FmtTime(r.dur or 0)), r.ok and 0.4 or 1, r.ok and 1 or 0.4, 0.4)
		GameTooltip:AddLine(("%s – %s"):format(date("%H:%M", r.at or 0), date("%H:%M", (r.at or 0) + (r.dur or 0))), 0.7, 0.7, 0.7)
		GameTooltip:AddLine((L("Muertes: %d")):format(#(r.deaths or {})), 0.8, 0.8, 0.8)
	else
		local g = x.gap
		GameTooltip:SetText((L("Espera de %s")):format(FmtTime(g.len)), 1, 1, 1)
		GameTooltip:AddLine((L("%s, %s %s")):format(L(GAP_NAME[g.kind]), g.after.ok and L("después de matar a") or L("después de un intento a"), g.after.name or "?"), 0.8, 0.8, 0.8, true)
		if g.kind == "rest" then GameTooltip:AddLine(L("Las esperas de 10 minutos o más cuentan como descanso."), 0.6, 0.6, 0.6, true) end
	end
	GameTooltip:Show()
end

local function DrawStrip(w, d)
	local s = w.strip
	s.blocks = s.blocks or {}
	s.hours = s.hours or {}
	local used, usedH = 0, 0
	local W = math.max(1, s:GetWidth())
	if d and #d.encs > 0 then
		local t = NightTimes(d)
		local t0 = d.first
		local function X(at) return (at - t0) / t.total * W end
		local function Block(x1, x2, r, g, b, a, info)
			used = used + 1
			local f = s.blocks[used]
			if not f then
				f = CreateFrame("Frame", nil, s)
				f.tex = f:CreateTexture(nil, "ARTWORK"); f.tex:SetAllPoints(); f.tex:SetTexture(UI.WHITE)
				f:EnableMouse(true)
				f:SetScript("OnEnter", StripTip)
				f:SetScript("OnLeave", function() GameTooltip:Hide() end)
				s.blocks[used] = f
			end
			f:ClearAllPoints()
			f:SetPoint("TOPLEFT", s, "TOPLEFT", x1, 0)
			f:SetSize(math.max(2, x2 - x1), s:GetHeight())
			f.tex:SetVertexColor(r, g, b, a)
			f.info = info
			f:Show()
		end
		for _, g in ipairs(t.gaps) do
			local dark = g.kind == "rest"
			Block(X(g.at), X(g.at + g.len), dark and 0.18 or 0.32, dark and 0.18 or 0.32, dark and 0.22 or 0.36, 0.9, { gap = g })
		end
		local tries = {}
		for _, r in ipairs(d.encs) do
			tries[r.name] = (tries[r.name] or 0) + 1
			Block(X(r.at or 0), X((r.at or 0) + (r.dur or 0)), r.ok and 0.2 or 0.75, r.ok and 0.7 or 0.2, 0.2, 1, { enc = r, n = tries[r.name] })
		end
		-- horas en punto debajo de la franja
		local h = math.floor(t0 / 3600 + 1) * 3600
		while h < t0 + t.total do
			usedH = usedH + 1
			local fs = s.hours[usedH]
			if not fs then fs = s:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall"); s.hours[usedH] = fs end
			fs:ClearAllPoints()
			fs:SetPoint("TOP", s, "BOTTOMLEFT", X(h), -2)
			fs:SetText(date("%H:%M", h))
			fs:Show()
			h = h + 3600
		end
	end
	for i = used + 1, #s.blocks do s.blocks[i]:Hide() end
	for i = usedH + 1, #s.hours do s.hours[i]:Hide() end
end

local function NightText(d, plain)
	local function Name(n) return plain and H.Short(n) or H.ColorName(n, d.class[n]) end
	local function List(list, fmt)
		local parts = {}
		for _, e in ipairs(list) do parts[#parts + 1] = Name(e.name) .. " " .. (fmt and fmt(e.v) or tostring(e.v)) end
		return #parts > 0 and table.concat(parts, ", ") or "—"
	end
	local B = plain and "**" or "|cffffd100"
	local E = plain and "**" or "|r"
	local lines = {}
	local first = d.encs[1]
	lines[#lines + 1] = ("%s%s %s · %s%s%s"):format(B, H.DayName(first.dayAt or first.at), date("%d/%m", first.dayAt or first.at),
		d.coreName and (d.coreName .. " · ") or "", table.concat(d.zones, ", "), E)
	lines[#lines + 1] = (L("%d jefes muertos · %d derrotas · de %s a %s (%s) · en combate %s")):format(
		d.kills, d.wipes, date("%H:%M", d.first), date("%H:%M", d.last), FmtTime(d.last - d.first), FmtTime(d.combat))
	for _, line in ipairs(TimeLines(d, plain, nightDay)) do lines[#lines + 1] = line end
	lines[#lines + 1] = ""
	for _, b in ipairs(d.bossList) do
		lines[#lines + 1] = (b.kill and "· %s: " .. L("victoria en %s") or "· %s: " .. L("sin victoria%s")):format(b.name, b.kill and FmtTime(b.kill) or "")
			.. (L(" · %d intento(s) · %d muerte(s)")):format(b.tries, b.deaths)
	end
	lines[#lines + 1] = ""
	local totalDeaths = 0
	for _, v in pairs(d.deaths) do totalDeaths = totalDeaths + v end
	lines[#lines + 1] = (L("%sMuertes:%s %d en total · más muertes: %s")):format(B, E, totalDeaths, List(Ranked(d.deaths, false, 3)))
	if #d.avDeaths > 0 or next(d.avDmg) then
		local byName = {}
		for _, x in ipairs(d.avDeaths) do byName[x.n] = (byName[x.n] or 0) + 1 end
		lines[#lines + 1] = (L("%sMuertes evitables:%s %d · %s")):format(B, E, #d.avDeaths, List(Ranked(byName, false, 3)))
		lines[#lines + 1] = (L("%sMás daño evitable recibido:%s %s")):format(B, E, List(Ranked(d.avDmg, false, 3), H.Abbrev))
	end
	local ffList = {}
	for _, e in pairs(d.ff) do ffList[#ffList + 1] = e end
	table.sort(ffList, function(a, b) return a.a > b.a end)
	if #ffList > 0 or #d.ffDeaths > 0 then
		local parts = {}
		for i = 1, math.min(3, #ffList) do parts[#parts + 1] = ("%s > %s %s"):format(Name(ffList[i].from), Name(ffList[i].to), H.Abbrev(ffList[i].a)) end
		lines[#lines + 1] = (L("%sFuego amigo:%s %s%s")):format(B, E, #parts > 0 and table.concat(parts, ", ") or "—",
			#d.ffDeaths > 0 and (L(" · %d muerte(s)")):format(#d.ffDeaths) or "")
	end
	lines[#lines + 1] = (L("%sMás DPS (promedio en victorias):%s %s")):format(B, E, List(Ranked(d.dps, true, 5), H.Abbrev))
	lines[#lines + 1] = (L("%sMás HPS (promedio en victorias):%s %s")):format(B, E, List(Ranked(d.hps, true, 5), H.Abbrev))
	lines[#lines + 1] = (L("%sMás interrupciones:%s %s")):format(B, E, List(Ranked(d.ki, false, 3)))
	lines[#lines + 1] = (L("%sMás disipaciones:%s %s")):format(B, E, List(Ranked(d.di, false, 3)))
	if #d.loot > 0 then
		lines[#lines + 1] = ""
		lines[#lines + 1] = (L("%sBotín (%d):%s")):format(B, #d.loot, E)
		for _, l in ipairs(d.loot) do
			local item = l.item or "?"
			if plain then item = "[" .. (item:match("%[(.-)%]") or "?") .. "]" end
			lines[#lines + 1] = ("  %s: %s"):format(item, Name(l.w or "?"))
		end
	end
	return table.concat(lines, "\n")
end

local function NightItems()
	local items = {}
	for i, n in ipairs((Nights())) do
		if i > 40 then break end
		local core = CoreName(n.core)
		items[#items + 1] = { value = n.key, text = ("%s %s · %s%s"):format(H.DayName(n.at), date("%d/%m", n.at),
			core and ("|cffffd100" .. core .. "|r · ") or "", table.concat(n.zl, ", ")) }
	end
	if #items == 0 then items[1] = { value = false, text = L("Sin noches registradas") } end
	return items
end

local function BuildNight()
	local w = UI.Window("GuildHubNightSummary", L("Resumen de la noche"), 860, 570)
	w.icon:SetTexture("Interface\\Icons\\INV_Misc_Note_02")
	w.pick = UI.Dropdown(w, 300, NightItems, function() return nightDay or false end, function(v) nightDay = v; w:Update() end)
	w.pick:SetPoint("TOPLEFT", 10, -36)
	w.copy = UI.Button(w, L("Copiar para Discord"), 150, 22, function()
		if w.data and #w.data.encs > 0 then UI.ShowCopy(L("Resumen de la noche (Discord)"), NightText(w.data, true)) end
	end)
	w.copy:SetPoint("TOPRIGHT", -10, -36)
	w.avoid = UI.Button(w, L("Evitables y fuego amigo"), 170, 22, function() if nightDay then S.ShowAvoid(nightDay) end end,
		L("Quién murió por algo evitable, cuánto daño evitable recibió cada uno y los golpes entre compañeros."))
	w.avoid:SetPoint("RIGHT", w.copy, "LEFT", -6, 0)
	-- la noche en una franja
	w.strip = CreateFrame("Frame", nil, w)
	w.strip:SetPoint("TOPLEFT", 12, -68); w.strip:SetPoint("TOPRIGHT", -12, -68); w.strip:SetHeight(20)
	local sbg = w.strip:CreateTexture(nil, "BACKGROUND"); sbg:SetAllPoints(); sbg:SetColorTexture(0, 0, 0, 0.4)
	w.strip:SetScript("OnSizeChanged", function() if w.data then DrawStrip(w, w.data) end end)
	local left = UI.Panel(w)
	left:SetPoint("TOPLEFT", 8, -110); left:SetPoint("BOTTOMLEFT", 8, 36); left:SetWidth(440)
	w.text = UI.ScrollText(left, "GameFontHighlightSmall")
	w.text:SetPoint("TOPLEFT", 8, -8); w.text:SetPoint("BOTTOMRIGHT", -8, 8)
	-- consumibles por jugador
	local right = UI.Panel(w)
	right:SetPoint("TOPLEFT", left, "TOPRIGHT", 8, 0); right:SetPoint("BOTTOMRIGHT", -8, 36)
	local t = UI.Text(right, "GameFontNormal", L("Consumibles tomados esa noche")); t:SetPoint("TOPLEFT", 8, -6)
	local hx = { 8, 150, 196, 242, 288, 334 }
	local hdr = { L("Jugador"), L("Jefes") }
	for _, c in ipairs(CONS_COLS) do hdr[#hdr + 1] = L(c.label) end
	for i, h in ipairs(hdr) do local x = UI.Text(right, "GameFontNormalSmall", h); x:SetPoint("TOPLEFT", hx[i], -26) end
	w.cons = UI.List(right, 18, function(row)
		row.cells = {}
		for i = 1, #hx do
			local c = UI.Text(row, "GameFontHighlightSmall"); c:SetPoint("LEFT", hx[i] - 4, 0)
			if i == 1 then c:SetWidth(136); c:SetWordWrap(false) end
			row.cells[i] = c
		end
		row:SetScript("OnEnter", function(self)
			local it = self.item
			if not it then return end
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetText(H.ColorName(it.name, it.c))
			for _, col in ipairs(CONS_COLS) do
				GameTooltip:AddLine((L("%s: tomó %d · activo al empezar %d de %d jefes")):format(L(col.label), it.used[col.key] or 0, it[col.key] or 0, it.pulls), 1, 1, 1)
			end
			GameTooltip:Show()
		end)
		row:SetScript("OnLeave", function() GameTooltip:Hide() end)
	end, function(row, it)
		row.cells[1]:SetText(H.ColorName(it.name, it.c))
		row.cells[2]:SetText(it.pulls)
		for i, col in ipairs(CONS_COLS) do
			-- número: cuántos tomó; color: en cuántos jefes lo tenía activo
			local n = it[col.key] or 0
			local f = it.pulls > 0 and n / it.pulls or 0
			local color = f >= 0.99 and "40ff40" or f >= 0.5 and "ffd100" or n > 0 and "ff9933" or "ff4040"
			row.cells[i + 2]:SetText(("|cff%s%d|r"):format(color, it.used[col.key] or 0))
		end
	end)
	w.cons:SetPoint("TOPLEFT", 4, -42); w.cons:SetPoint("BOTTOMRIGHT", -4, 4)
	w.noCons = UI.Text(right, "GameFontDisable", L("Sin datos de consumibles esa noche."), "CENTER"); w.noCons:SetPoint("CENTER")
	w.foot = UI.Text(w, "GameFontDisableSmall",
		L("Consumibles: cuántos frascos, elixires, comidas y aceites o piedras tomó cada uno esa noche. Color: verde si lo tenía activo al empezar todos los jefes, amarillo en la mitad o más, rojo en ninguno. Pasá el mouse para ver el detalle."))
	w.foot:SetPoint("BOTTOMLEFT", 12, 12); w.foot:SetPoint("RIGHT", -12, 0); w.foot:SetJustifyH("LEFT")

	function w:Update()
		self.pick:Refresh()
		local d = nightDay and NightData(nightDay)
		self.data = d
		DrawStrip(self, d)
		if not d or #d.encs == 0 then
			self.text:SetText(L("|cff888888No hay jefes registrados esa noche.|r"))
			self.cons:SetItems({}); self.noCons:Show()
			return
		end
		self.text:SetText(NightText(d))
		local rows = {}
		for name, c in pairs(d.cons) do
			local it = { name = name, c = d.class[name], pulls = c.pulls, used = c.used or {} }
			for _, col in ipairs(CONS_COLS) do it[col.key] = c[col.key] end
			rows[#rows + 1] = it
		end
		-- los que menos usaron, arriba
		table.sort(rows, function(a, b)
			local fa = ((a.flask or 0) + (a.elixir or 0) + (a.food or 0)) / math.max(1, a.pulls)
			local fb = ((b.flask or 0) + (b.elixir or 0) + (b.food or 0)) / math.max(1, b.pulls)
			if fa ~= fb then return fa < fb end
			return a.name < b.name
		end)
		self.cons:SetItems(rows)
		self.noCons:SetShown(#rows == 0)
	end
	return w
end

-------------------------------------------------------------------------------
-- Ventana de evitables y fuego amigo de una noche
-------------------------------------------------------------------------------
local avoidWin
function S.ShowAvoid(day)
	if not avoidWin then
		local w = UI.Window("GuildHubAvoid", L("Evitables y fuego amigo"), 700, 440)
		w.icon:SetTexture("Interface\\Icons\\Spell_Fire_SelfDestruct")
		local p = UI.Panel(w)
		p:SetPoint("TOPLEFT", 8, -36); p:SetPoint("BOTTOMRIGHT", -8, 40)
		local hx = { { L("Jugador"), 8 }, { L("Muertes evitables"), 170 }, { L("Daño evitable"), 290 }, { L("Fuego amigo recibido"), 400 }, { L("Fuego amigo causado"), 540 } }
		for _, h in ipairs(hx) do local t = UI.Text(p, "GameFontNormalSmall", h[1]); t:SetPoint("TOPLEFT", h[2], -6) end
		w.list = UI.List(p, 20, function(row)
			row.cells = {}
			for i, h in ipairs(hx) do
				local c = UI.Text(row, "GameFontHighlightSmall"); c:SetPoint("LEFT", h[2] - 4, 0)
				row.cells[i] = c
			end
			row:SetScript("OnEnter", function(self)
				local it = self.item
				if not it or #it.lines == 0 then return end
				GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
				GameTooltip:SetText(H.Short(it.name))
				for _, l in ipairs(it.lines) do GameTooltip:AddLine(l, 1, 1, 1, true) end
				GameTooltip:Show()
			end)
			row:SetScript("OnLeave", function() GameTooltip:Hide() end)
		end, function(row, it)
			row.cells[1]:SetText(H.ColorName(it.name, it.c))
			row.cells[2]:SetText(it.deaths > 0 and ("|cffff4040%d|r"):format(it.deaths) or "0")
			row.cells[3]:SetText(it.dmg > 0 and H.Abbrev(it.dmg) or "—")
			row.cells[4]:SetText(it.ffIn > 0 and H.Abbrev(it.ffIn) or "—")
			row.cells[5]:SetText(it.ffOut > 0 and ("|cffff9933%s|r"):format(H.Abbrev(it.ffOut)) or "—")
		end)
		w.list:SetPoint("TOPLEFT", 4, -24); w.list:SetPoint("BOTTOMRIGHT", -4, 4)
		w.empty = UI.Text(p, "GameFontDisable", L("Nada evitable ni fuego amigo registrado esa noche (o el medidor no tenía esos datos)."), "CENTER")
		w.empty:SetPoint("CENTER"); w.empty:SetWidth(500)
		w.foot = UI.Text(w, "GameFontDisableSmall",
			L("Evitable: lo que el propio juego marca como daño evitable. Fuego amigo: golpes de un compañero de banda. Pasá el mouse por un jugador para ver el detalle."))
		w.foot:SetPoint("BOTTOMLEFT", 12, 12); w.foot:SetPoint("RIGHT", -12, 0); w.foot:SetJustifyH("LEFT")
		avoidWin = w
	end
	local w = avoidWin
	local d = NightData(day or nightDay)
	local P = {}
	local function Get(name)
		local x = P[name]
		if not x then x = { name = name, c = d.class[name], deaths = 0, dmg = 0, ffIn = 0, ffOut = 0, lines = {} }; P[name] = x end
		return x
	end
	for _, x in ipairs(d.avDeaths or {}) do
		local e = Get(x.n); e.deaths = e.deaths + 1
		e.lines[#e.lines + 1] = (L("Murió por %s (%s%s)")):format(SpellName(x.s, x.sn), x.boss or "?", x.t and (" " .. FmtTime(x.t)) or "")
	end
	for _, x in ipairs(d.ffDeaths or {}) do
		local e = Get(x.n)
		e.lines[#e.lines + 1] = (L("|cffff9933Lo mató %s|r (%s)")):format(H.Short(x.by), x.boss or "?")
	end
	for name, v in pairs(d.avDmg or {}) do Get(name).dmg = v end
	for _, x in pairs(d.ff or {}) do
		local a, b = Get(x.to), Get(x.from)
		a.ffIn = a.ffIn + x.a; b.ffOut = b.ffOut + x.a
		a.lines[#a.lines + 1] = (L("Recibió %s de %s")):format(H.Abbrev(x.a), H.Short(x.from))
	end
	local rows = {}
	for _, x in pairs(P) do rows[#rows + 1] = x end
	table.sort(rows, function(a, b)
		if a.deaths ~= b.deaths then return a.deaths > b.deaths end
		if a.dmg ~= b.dmg then return a.dmg > b.dmg end
		return a.name < b.name
	end)
	w.list:SetItems(rows)
	w.empty:SetShown(#rows == 0)
	w:Show()
end

function S.ShowNight(day)
	nightWin = nightWin or BuildNight()
	if day then nightDay = day end
	if not nightDay or not nightDay:find("|", 1, true) then
		local nights = Nights()
		local pick = nights[1]
		-- con una fecha: la noche de esa fecha en la que estuve
		if nightDay then
			pick = nil
			for _, n in ipairs(nights) do
				if n.day == nightDay then
					local mine = false
					for _, r in ipairs(n.encs) do if r.p and r.p[H.Me() or ""] then mine = true end end
					if mine or not pick then pick = n end
					if mine then break end
				end
			end
		end
		nightDay = pick and pick.key or nightDay
	end
	nightWin:Show()
	nightWin:Update()
end

-- Al salir de la banda: avisar (y abrir) el resumen de la noche, una vez por noche.
local wasInRaid = false
H:On("PLAYER_ENTERING_WORLD", function()
	C_Timer.After(4, function()
		local inside, kind = IsInInstance()
		local inRaid = H.Plain(inside) and H.Plain(kind) == "raid"
		if wasInRaid and not inRaid and H.db and H.ModuleOn("analysis") then
			local days = RL.Days(1)
			local d = days[1]
			local g = H.G()
			if d and g.nightShown ~= d.day and H.Now() - (d.at or 0) < 12 * 3600 then
				g.nightShown = d.day
				H.Print(L("Resumen de la noche listo: /gh noche"))
				if H.db.nightAuto ~= false and not InCombatLockdown() then S.ShowNight(d.day) end
			end
		end
		wasInRaid = inRaid
	end)
end)

-------------------------------------------------------------------------------
-- Mi progreso
-------------------------------------------------------------------------------
local mineWin
local mine = { boss = false, field = false }

local function MyBosses()
	local me = H.Me()
	local seen, items = {}, {}
	for _, r in ipairs(RL.Encounters(function(r) return r.ok and r.p and me and r.p[me] ~= nil end)) do
		if not seen[r.name] then
			seen[r.name] = true
			items[#items + 1] = { value = r.name, text = r.name .. (r.zone and ("  |cff888888" .. r.zone .. "|r") or "") }
		end
	end
	table.sort(items, function(a, b) return a.value < b.value end)
	if #items == 0 then items[1] = { value = false, text = L("Sin victorias registradas") } end
	return items
end

local FIELDS = { { value = "dps", text = "DPS" }, { value = "hps", text = "HPS" }, { value = "dt", text = "Muertes" }, { value = "ki", text = "Interrupciones" } }

local function BuildMine()
	local w = UI.Window("GuildHubMyProgress", L("Mi progreso"), 760, 470)
	w.icon:SetTexture("Interface\\Icons\\INV_Misc_Spyglass_03")
	w.boss = UI.Dropdown(w, 280, MyBosses, function() return mine.boss end, function(v) mine.boss = v; w:Update() end)
	w.boss:SetPoint("TOPLEFT", 10, -36)
	w.field = UI.Dropdown(w, 140, function() return FIELDS end, function() return mine.field end, function(v) mine.field = v; w:Update() end)
	w.field:SetPoint("LEFT", w.boss, "RIGHT", 8, 0)
	w.stats = UI.Text(w, "GameFontHighlight")
	w.stats:SetPoint("TOPLEFT", 12, -68); w.stats:SetPoint("RIGHT", -12, 0); w.stats:SetJustifyH("LEFT")
	w.chart = UI.LineChart(w)
	w.chart:SetPoint("TOPLEFT", 10, -112); w.chart:SetPoint("TOPRIGHT", -10, -112); w.chart:SetHeight(200)
	local lp = UI.Panel(w)
	lp:SetPoint("TOPLEFT", w.chart, "BOTTOMLEFT", 0, -8); lp:SetPoint("BOTTOMRIGHT", -10, 10)
	w.list = UI.List(lp, 18, function(row)
		row.a = UI.Text(row, "GameFontHighlightSmall"); row.a:SetPoint("LEFT", 6, 0); row.a:SetWidth(140)
		row.b = UI.Text(row, "GameFontHighlightSmall"); row.b:SetPoint("LEFT", 150, 0); row.b:SetWidth(90)
		row.c = UI.Text(row, "GameFontHighlightSmall"); row.c:SetPoint("LEFT", 244, 0); row.c:SetWidth(80)
		row.d = UI.Text(row, "GameFontDisableSmall"); row.d:SetPoint("LEFT", 330, 0); row.d:SetPoint("RIGHT", -6, 0)
	end, function(row, it)
		row.a:SetText(H.Date(it.at, "%d/%m/%Y %H:%M"))
		row.b:SetText(it.text)
		row.c:SetText(it.diff)
		row.d:SetText(it.note or "")
	end)
	w.list:SetPoint("TOPLEFT", 4, -4); w.list:SetPoint("BOTTOMRIGHT", -4, 4)

	function w:Update()
		local me = H.Me()
		if not mine.boss then
			local items = MyBosses()
			mine.boss = items[1] and items[1].value
		end
		self.boss:Refresh()
		local runs = {}
		local healer = 0
		for _, r in ipairs(RL.Encounters(function(r) return r.ok and r.name == mine.boss and r.p and me and r.p[me] ~= nil end)) do
			runs[#runs + 1] = r
			if IsHealer(r.p[me]) then healer = healer + 1 end
		end
		if not mine.field then mine.field = (healer * 2 > #runs) and "hps" or "dps" end
		self.field:Refresh()
		local f = mine.field
		local count = f == "dt" or f == "ki"
		local function Fmt(v) return count and tostring(math.floor(v + 0.5)) or H.Abbrev(v) end
		local vals, labels, sum, best, bestAt = {}, {}, 0, nil, nil
		for i, r in ipairs(runs) do
			local v = r.p[me][f] or 0
			vals[i], labels[i] = v, date("%d/%m", r.at or 0)
			sum = sum + v
			if not best or (count and f == "dt" and v < best) or (not (count and f == "dt") and v > best) then best, bestAt = v, r.at end
		end
		local n = #runs
		if n == 0 then
			self.stats:SetText(L("|cff888888Todavía no hay victorias tuyas registradas en este jefe.|r"))
			self.chart:SetSeries({}, {}); self.list:SetItems({})
			return
		end
		local avg = sum / n
		-- tendencia: últimas 3 contra las 3 anteriores
		local trend = ""
		if n >= 4 then
			local k = math.min(3, math.floor(n / 2))
			local a, b = 0, 0
			for i = n - k + 1, n do a = a + vals[i] end
			for i = n - 2 * k + 1, n - k do b = b + vals[i] end
			trend = (L("   ·   Últimas %d contra las %d anteriores: %s")):format(k, k, f == "dt" and Pct(b, a) or Pct(a, b))
		end
		self.stats:SetText((L("Victorias: |cffffffff%d|r   ·   Promedio: |cffffffff%s|r   ·   Mejor: |cffffffff%s|r (%s)%s")):format(
			n, Fmt(avg), Fmt(best), date("%d/%m/%Y", bestAt or 0), trend))
		local cr, cg, cb = H.ClassColor(select(2, UnitClass("player")))
		local avgPts = {}
		for i = 1, n do avgPts[i] = avg end
		self.chart:SetSeries({ { name = H.Short(me), points = vals, r = cr, g = cg, b = cb }, { name = L("promedio"), points = avgPts, r = 0.6, g = 0.6, b = 0.6 } }, labels, count and function(v) return ("%.0f"):format(v) end or nil)
		local items = {}
		for i = n, 1, -1 do
			local r, v = runs[i], vals[i]
			local note = {}
			if v == best then note[#note + 1] = L("mejor") end
			if r.dur then note[#note + 1] = (L("duró %s")):format(FmtTime(r.dur)) end
			items[#items + 1] = { at = r.at, text = Fmt(v), diff = f == "dt" and "" or Pct(v, avg), note = table.concat(note, " · ") }
		end
		self.list:SetItems(items)
	end
	return w
end

function S.ShowMine()
	mineWin = mineWin or BuildMine()
	mineWin:Show()
	mineWin:Update()
end

H.LT(CONS_COLS); H.LT(FIELDS)
