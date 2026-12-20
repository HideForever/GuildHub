-- GuildHub :: encuestas del gremio
-- Los editores las crean (colección "polls"); cada miembro vota una opción (colección "votes",
-- clave encuesta|votante: cada uno cambia sólo su voto). El resultado se ve en vivo.
local _, H = ...
local L = H.L
local UI = H.UI

local P = {}
H.Polls = P

local win
local sel = nil

local function Active(p) return not p.closed and (not p.ends or p.ends > H.Now()) end

function P.List()
	local list = H.Live("polls")
	table.sort(list, function(a, b)
		local aa, ba = Active(a), Active(b)
		if aa ~= ba then return aa end
		return (a.created or a.ts or 0) > (b.created or b.ts or 0)
	end)
	return list
end

-- Votos de una encuesta: counts[i], voters[i] = { nombres }, mine = índice o nil.
function P.Results(id)
	local counts, voters, total, mine = {}, {}, 0, nil
	local me = H.Me()
	for key, v in pairs(H.G().votes) do
		if type(v) == "table" and not v.del and tonumber(v.o) then
			local pid, who = key:match("^(.-)|(.+)$")
			if pid == id and H.roster[who] then
				local o = tonumber(v.o)
				counts[o] = (counts[o] or 0) + 1
				voters[o] = voters[o] or {}
				table.insert(voters[o], who)
				total = total + 1
				if who == me then mine = o end
			end
		end
	end
	return counts, voters, total, mine
end

function P.Vote(id, o)
	local me = H.Me()
	if not me then return end
	H.Sync:Publish("votes", id .. "|" .. me, { o = o })
end

function P.Unvoted()
	local n = 0
	for _, p in ipairs(P.List()) do
		if Active(p) then
			local _, _, _, mine = P.Results(p._key)
			if not mine then n = n + 1 end
		end
	end
	return n
end

-------------------------------------------------------------------------------
-- Ventana
-------------------------------------------------------------------------------
local DAYS = { { value = 1, text = "1 día" }, { value = 3, text = "3 días" }, { value = 7, text = "7 días" }, { value = 14, text = "14 días" } }

local function OpenNew()
	local w = win
	w.form:Show(); w.detail:Hide()
	w.fq:SetText(""); w.fo:SetText("")
end

local function Build()
	local w = UI.Window("GuildHubPolls", L("Encuestas"), 760, 480)
	w.icon:SetTexture("Interface\\Icons\\INV_Misc_Note_04")
	local lp = UI.Panel(w)
	lp:SetPoint("TOPLEFT", 8, -36); lp:SetPoint("BOTTOMLEFT", 8, 40); lp:SetWidth(260)
	w.list = UI.List(lp, 34, function(row)
		row.q = UI.Text(row, "GameFontHighlightSmall"); row.q:SetPoint("TOPLEFT", 6, -3); row.q:SetPoint("RIGHT", -6, 0); row.q:SetWordWrap(false)
		row.meta = UI.Text(row, "GameFontDisableSmall"); row.meta:SetPoint("BOTTOMLEFT", 6, 3); row.meta:SetPoint("RIGHT", -6, 0); row.meta:SetWordWrap(false)
		row:SetScript("OnClick", function(self) if self.item then sel = self.item._key; w.form:Hide(); w:Update() end end)
	end, function(row, p)
		local on = Active(p)
		local _, _, total, mine = P.Results(p._key)
		row.q:SetText((sel == p._key and "|cffffd100" or "") .. (p.q or "?") .. "|r")
		row.meta:SetText((on and (mine and L("|cff40ff40votaste|r") or L("|cffff9933sin votar|r")) or L("|cff888888cerrada|r"))
			.. (" · " .. (L("%d votos")):format(total)) .. (on and p.ends and (" · " .. (L("cierra %s")):format(H.Date(p.ends, "%d/%m %H:%M"))) or ""))
	end)
	w.list:SetPoint("TOPLEFT", 4, -4); w.list:SetPoint("BOTTOMRIGHT", -4, 4)
	w.new = UI.Button(w, L("+ Nueva encuesta"), 140, 24, OpenNew)
	w.new:SetPoint("BOTTOMLEFT", 8, 10)

	-- detalle
	local dp = UI.Panel(w)
	dp:SetPoint("TOPLEFT", lp, "TOPRIGHT", 8, 0); dp:SetPoint("BOTTOMRIGHT", -8, 40)
	w.detail = dp
	w.dq = UI.Text(dp, "GameFontNormalLarge"); w.dq:SetPoint("TOPLEFT", 12, -12); w.dq:SetPoint("RIGHT", -12, 0); w.dq:SetJustifyH("LEFT")
	w.dmeta = UI.Text(dp, "GameFontDisableSmall"); w.dmeta:SetPoint("TOPLEFT", w.dq, "BOTTOMLEFT", 0, -6)
	w.opts = {}
	for i = 1, 8 do
		local b = CreateFrame("Button", nil, dp, "BackdropTemplate")
		b:SetSize(440, 30)
		UI.Backdrop(b, 0.5, 0.15)
		b.bar = b:CreateTexture(nil, "ARTWORK"); b.bar:SetPoint("TOPLEFT", 1, -1); b.bar:SetPoint("BOTTOMLEFT", 1, 1)
		b.bar:SetColorTexture(UI.ACCENT[1], UI.ACCENT[2], UI.ACCENT[3], 0.35)
		b.text = UI.Text(b, "GameFontHighlight"); b.text:SetPoint("LEFT", 10, 0); b.text:SetPoint("RIGHT", -90, 0); b.text:SetJustifyH("LEFT")
		b.count = UI.Text(b, "GameFontHighlightSmall", nil, "RIGHT"); b.count:SetPoint("RIGHT", -10, 0)
		b:SetScript("OnClick", function(self)
			local p = sel and H.G().polls[sel]
			if p and Active(p) then P.Vote(sel, self.idx) end
		end)
		b:SetScript("OnEnter", function(self)
			if not self.voters or #self.voters == 0 then return end
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetText(L("Votaron:"))
			local names = {}
			for _, n in ipairs(self.voters) do names[#names + 1] = H.ColorName(n, H.roster[n] and H.roster[n].class) end
			GameTooltip:AddLine(table.concat(names, ", "), 1, 1, 1, true)
			GameTooltip:Show()
		end)
		b:SetScript("OnLeave", function() GameTooltip:Hide() end)
		w.opts[i] = b
	end
	w.closePoll = UI.Button(dp, L("Cerrar encuesta"), 120, 22, function()
		local p = sel and H.G().polls[sel]
		if not p then return end
		local copy = H.CopyTable(p); copy._key = nil; copy.closed = true
		H.Sync:Publish("polls", sel, copy)
	end)
	w.closePoll:SetPoint("BOTTOMLEFT", 12, 10)
	w.del = UI.Button(dp, L("Borrar"), 80, 22, function()
		if not sel then return end
		UI.Confirm(L("¿Borrar esta encuesta?"), function() H.Sync:Delete("polls", sel); sel = nil end)
	end)
	w.del:SetPoint("LEFT", w.closePoll, "RIGHT", 6, 0)
	w.say = UI.Button(dp, L("Anunciar en el gremio"), 160, 22, function()
		local p = sel and H.G().polls[sel]
		if not p then return end
		local counts = P.Results(sel)
		local parts = {}
		for i, o in ipairs(p.opts or {}) do parts[#parts + 1] = ("%s (%d)"):format(o, counts[i] or 0) end
		H.SendChat(("[GuildHub] %s %s — %s"):format(Active(p) and L("Encuesta:") or L("Resultado:"), p.q or "?", table.concat(parts, " · ")), "GUILD")
	end, L("Publica la pregunta y el conteo en el chat del gremio. Para votar: GuildHub → Inicio → Encuestas."))
	w.say:SetPoint("BOTTOMRIGHT", -12, 10)
	w.none = UI.Text(dp, "GameFontDisable", L("Elegí una encuesta de la lista."), "CENTER"); w.none:SetPoint("CENTER")

	-- formulario
	local fp = UI.Panel(w)
	fp:SetAllPoints(dp)
	w.form = fp
	local l1 = UI.Text(fp, "GameFontNormal", L("Pregunta")); l1:SetPoint("TOPLEFT", 12, -12)
	w.fq = UI.Edit(fp, 440, 22, { max = 140 }); w.fq:SetPoint("TOPLEFT", 12, -30)
	local l2 = UI.Text(fp, "GameFontNormal", L("Opciones (una por línea, hasta 8)")); l2:SetPoint("TOPLEFT", 12, -62)
	w.fo = UI.Edit(fp, 440, 170, { multi = true, max = 600 }); w.fo:SetPoint("TOPLEFT", 12, -80)
	local l3 = UI.Text(fp, "GameFontNormal", L("Dura")); l3:SetPoint("TOPLEFT", 12, -264)
	w.fd = UI.Dropdown(fp, 120, function() return DAYS end, function() return w.days or 3 end, function(v) w.days = v end)
	w.fd:SetPoint("TOPLEFT", 60, -260)
	w.fsave = UI.Button(fp, L("Publicar"), 100, 24, function()
		local q = H.Trim(w.fq:GetText())
		local opts = {}
		for line in w.fo:GetText():gmatch("[^\n]+") do
			line = H.Trim(line)
			if line ~= "" and #opts < 8 then opts[#opts + 1] = line end
		end
		if q == "" or #opts < 2 then H.Print(L("Escribí la pregunta y al menos 2 opciones.")) return end
		local id = H.NewID()
		H.Sync:Publish("polls", id, { q = q, opts = opts, ends = H.Now() + (w.days or 3) * 86400, created = H.Now(), author = H.Me() })
		sel = id
		fp:Hide()
		w:Update()
	end)
	w.fsave:SetPoint("BOTTOMRIGHT", -12, 10)
	local fc = UI.Button(fp, L("Cancelar"), 90, 24, function() fp:Hide(); w:Update() end)
	fc:SetPoint("RIGHT", w.fsave, "LEFT", -6, 0)
	fp:Hide()

	function w:Update()
		local list = P.List()
		self.list:SetItems(list)
		self.new:SetShown(H.CanEdit())
		if self.form:IsShown() then self.detail:Hide() return end
		self.detail:Show()
		local p = sel and H.G().polls[sel]
		if p and p.del then p = nil end
		self.none:SetShown(not p)
		self.dq:SetShown(p ~= nil); self.dmeta:SetShown(p ~= nil)
		self.closePoll:SetShown(p ~= nil and H.CanEdit() and Active(p)); self.del:SetShown(p ~= nil and H.CanEdit()); self.say:SetShown(p ~= nil)
		for _, b in ipairs(self.opts) do b:Hide() end
		if not p then return end
		local counts, voters, total, mine = P.Results(sel)
		local on = Active(p)
		self.dq:SetText(p.q or "?")
		self.dmeta:SetText((L("Por %s · %d votos · %s")):format(H.Short(p.author or p.by or "?"), total,
			on and (p.ends and (L("cierra el %s · clic en una opción para votar (podés cambiar tu voto)")):format(H.Date(p.ends, "%d/%m %H:%M")) or "")
			or L("cerrada")))
		local y = -64
		for i, o in ipairs(p.opts or {}) do
			local b = self.opts[i]
			if not b then break end
			b.idx = i
			b.voters = voters[i]
			b:ClearAllPoints(); b:SetPoint("TOPLEFT", 12, y)
			y = y - 36
			local c = counts[i] or 0
			b.text:SetText((mine == i and "|TInterface\\RAIDFRAME\\ReadyCheck-Ready:14|t " or "") .. o)
			b.count:SetText(("%d  (%d%%)"):format(c, total > 0 and math.floor(c / total * 100 + 0.5) or 0))
			b.bar:SetWidth(math.max(1, (b:GetWidth() - 2) * (total > 0 and c / total or 0)))
			b:SetBackdropBorderColor(mine == i and UI.ACCENT[1] or 0.14, mine == i and UI.ACCENT[2] or 0.14, mine == i and UI.ACCENT[3] or 0.16, 1)
			b:SetEnabled(on)
			b:Show()
		end
	end
	local upd = H.Debounce(0.5, function() if w:IsShown() then w:Update() end end)
	H:On("GH_DATA_CHANGED", function(coll) if w:IsShown() and (not coll or coll == "polls" or coll == "votes") then upd() end end)
	return w
end

P.Active = Active

function P.Show(id)
	win = win or Build()
	if id then sel = id end
	if not sel then
		for _, p in ipairs(P.List()) do sel = p._key break end
	end
	win:Show()
	win:Update()
end

-- Aviso al entrar: encuestas abiertas sin tu voto.
H:On("GH_READY", function()
	C_Timer.After(25, function()
		if not IsInGuild() then return end
		local n = P.Unvoted()
		if n > 0 then H.Print(L("Hay %d encuesta(s) del gremio sin tu voto: /gh encuestas"), n) end
	end)
end)

H.LT(DAYS)
