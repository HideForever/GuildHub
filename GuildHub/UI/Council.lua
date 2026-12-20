-- GuildHub :: ventanas del consejo de botín
--   * Respuesta: cada miembro de la banda elige qué quiere de cada objeto.
--   * Votación: el consejo ve candidatos, respuestas, equipo, tiradas y vota; el que
--     reparte entrega.
--   * Sesión: el que reparte junta los objetos y empieza.
local _, H = ...
local L = H.L
local UI = H.UI
local Plain = H.Plain
local LC = H.Council
local CUI = {}
H.CouncilUI = CUI

local respWin, voteWin, sessWin

local function ItemIcon(id) return H.Char.ItemIcon(id or 0) end

local function ItemTip(owner, link)
	GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
	if link and link:find("|H") then pcall(GameTooltip.SetHyperlink, GameTooltip, link) else pcall(GameTooltip.SetItemByID, GameTooltip, LC.ItemID(link) or 0) end
	GameTooltip:Show()
end

local function ItemDesc(link)
	local _, _, _, _, _, _, sub, _, loc = C_Item.GetItemInfo(link)
	local il = LC.ItemLevel(link)
	local parts = {}
	if il then parts[#parts + 1] = (L("nivel %d")):format(il) end
	loc = Plain(loc)
	if loc and loc ~= "" and _G[loc] then parts[#parts + 1] = _G[loc] end
	if Plain(sub) and Plain(sub) ~= "" then parts[#parts + 1] = Plain(sub) end
	return table.concat(parts, " · ")
end

local function ModeTag(item)
	if item.council then return L("|cff66c2ffConsejo|r") end
	return L("|cffff80ffReservas|r")
end

local function Colored(s, key)
	local t, c = LC.Resp(s, key)
	return "|cff" .. (c or "ffffff") .. t .. "|r"
end

local function Reservers(item)
	local list = {}
	for n, k in pairs(item.sr or {}) do list[#list + 1] = H.Short(n) .. (k >= 2 and " (2)" or "") end
	table.sort(list)
	return list
end

-------------------------------------------------------------------------------
-- «BiS» o «mejora» si el candidato tiene el objeto en su lista
local function BisTag(id, name)
	local who = id and H.Bis and H.Bis.Who(id)
	if not who then return nil end
	for _, n in ipairs(who.b or {}) do if n == name then return L("|cff40ff40BiS|r") end end
	for _, n in ipairs(who.u or {}) do if n == name then return L("|cff80c0ffmejora|r") end end
end

-- Ventana de respuesta (candidatos)
-------------------------------------------------------------------------------
local function BuildResponse()
	local w = UI.Window("GuildHubLootResponse", L("Botín: ¿qué querés?"), 640, 420)
	w.icon:SetTexture("Interface\\Icons\\INV_Misc_Bag_10_Blue")
	w:SetPoint("CENTER", 0, 120)
	w.timer = CreateFrame("StatusBar", nil, w)
	w.timer:SetPoint("TOPLEFT", 10, -36); w.timer:SetPoint("TOPRIGHT", -10, -36); w.timer:SetHeight(6)
	w.timer:SetStatusBarTexture(UI.WHITE); w.timer:SetStatusBarColor(UI.ACCENT[1], UI.ACCENT[2], UI.ACCENT[3], 0.8)
	w.timer:SetMinMaxValues(0, 1)
	local tbg = w.timer:CreateTexture(nil, "BACKGROUND"); tbg:SetAllPoints(); tbg:SetColorTexture(0, 0, 0, 0.5)
	w.info = UI.Text(w, "GameFontDisableSmall"); w.info:SetPoint("TOPLEFT", 12, -46); w.info:SetPoint("RIGHT", -12, 0)
	w.list = UI.List(w, 78, function(row)
		row.bg = row:CreateTexture(nil, "BACKGROUND", nil, 1); row.bg:SetPoint("TOPLEFT", 0, -2); row.bg:SetPoint("BOTTOMRIGHT", 0, 2)
		row.bg:SetColorTexture(1, 1, 1, 0.03)
		row.iconBtn = CreateFrame("Button", nil, row)
		row.iconBtn:SetSize(40, 40); row.iconBtn:SetPoint("TOPLEFT", 6, -8)
		row.iconBtn.tex = row.iconBtn:CreateTexture(nil, "ARTWORK"); row.iconBtn.tex:SetAllPoints(); row.iconBtn.tex:SetTexCoord(0.07, 0.93, 0.07, 0.93)
		row.iconBtn:SetScript("OnEnter", function(self) ItemTip(self, row.item and row.item.l) end)
		row.iconBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
		row.iconBtn:SetScript("OnClick", function() if row.item and IsModifiedClick("CHATLINK") then ChatEdit_InsertLink(row.item.l) end end)
		row.name = UI.Text(row, "GameFontHighlight"); row.name:SetPoint("TOPLEFT", 54, -8); row.name:SetWidth(300); row.name:SetWordWrap(false)
		row.desc = UI.Text(row, "GameFontDisableSmall"); row.desc:SetPoint("TOPLEFT", 54, -26); row.desc:SetWidth(300); row.desc:SetWordWrap(false)
		row.tag = UI.Text(row, "GameFontNormalSmall", nil, "RIGHT"); row.tag:SetPoint("TOPRIGHT", -10, -8)
		row.note = UI.Edit(row, 200, 20, { max = 120 })
		row.note:SetPoint("TOPRIGHT", -10, -24)
		local nh = UI.Text(row.note, "GameFontDisableSmall", L("Nota (opcional)")); nh:SetPoint("LEFT", 6, 0)
		row.note.edit:HookScript("OnTextChanged", function(self) nh:SetShown(self:GetText() == "") end)
		row.btns = {}
		row.state = UI.Text(row, "GameFontHighlight"); row.state:SetPoint("BOTTOMLEFT", 54, 10)
		row.change = UI.Button(row, L("Cambiar"), 80, 20, function()
			row.editing = true
			CUI.RefreshResponse()
		end)
	end, function(row, entry)
		local s, i, item = LC.session, entry.i, entry.item
		row.item = item
		row.iconBtn.tex:SetTexture(ItemIcon(item.id))
		row.name:SetText(item.l)
		row.desc:SetText(ItemDesc(item.l))
		row.tag:SetText(ModeTag(item) .. (next(item.sr or {}) and ("  |cffaaaaaa" .. L("Reservas: ") .. table.concat(Reservers(item), ", ") .. "|r") or ""))
		local answer = LC.MyAnswer(i)
		if item.award then
			for _, b in ipairs(row.btns) do b:Hide() end
			row.note:Hide(); row.change:Hide()
			row.state:SetText((L("Entregado a %s (%s)")):format(H.Short(item.award.w or "?"), item.award.why or ""))
			return
		end
		local showButtons = not answer or row.editing
		-- botones: los del que reparte + Reservado + Pasar
		local defs = {}
		for bi, b in ipairs(s.buttons) do defs[#defs + 1] = { key = "b" .. bi, text = b.t, color = b.c } end
		defs[#defs + 1] = { key = "rm", text = L("Reservado"), color = "ff80ff", tip = L("Si reservaste este objeto y GuildHub no lo detectó. El consejo ve que lo marcaste a mano.") }
		defs[#defs + 1] = { key = "pass", text = L("Pasar"), color = "aaaaaa" }
		local x = 54
		for bi, d in ipairs(defs) do
			local b = row.btns[bi]
			if not b then
				b = UI.Button(row, "", 80, 22)
				b:HookScript("OnEnter", function(self)
					if not self.tip then return end
					GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
					GameTooltip:SetText(self.tipTitle or "", 1, 1, 1)
					GameTooltip:AddLine(self.tip, nil, nil, nil, true)
					GameTooltip:Show()
				end)
				b:HookScript("OnLeave", function() GameTooltip:Hide() end)
				row.btns[bi] = b
			end
			b:SetText("|cff" .. (d.color or "ffffff") .. d.text .. "|r")
			local wdt = math.max(70, math.min(140, b.text:GetStringWidth() + 18))
			b:SetWidth(wdt)
			b:ClearAllPoints(); b:SetPoint("BOTTOMLEFT", x, 8)
			x = x + wdt + 4
			b:SetScript("OnClick", function()
				if LC.Respond(i, d.key, row.note:GetText()) ~= false then row.editing = false; CUI.RefreshResponse() end
			end)
			b.tip, b.tipTitle = d.tip, d.text
			b:SetShown(showButtons)
		end
		for bi = #defs + 1, #row.btns do row.btns[bi]:Hide() end
		row.note:SetShown(showButtons)
		row.state:SetShown(not showButtons)
		row.change:SetShown(not showButtons)
		if not showButtons then
			local auto = (answer == "r1" or answer == "r2" or answer == "auto") and L(" |cff888888(automático)|r") or ""
			row.state:SetText(L("Tu respuesta: ") .. Colored(s, answer) .. auto)
			row.change:ClearAllPoints(); row.change:SetPoint("LEFT", row.state, "RIGHT", 10, 0)
		end
	end)
	w.list:SetPoint("TOPLEFT", 6, -62); w.list:SetPoint("BOTTOMRIGHT", -6, 36)
	w.hint = UI.Text(w, "GameFontDisableSmall", L("Lo que reservaste se responde solo con «Reservado». Si no lo detectó, tocá «Reservado»."))
	w.hint:SetPoint("BOTTOMLEFT", 12, 14); w.hint:SetPoint("RIGHT", -110, 0)
	w.done = UI.Button(w, L("Listo"), 90, 22, function() w:Hide() end)
	w.done:SetPoint("BOTTOMRIGHT", -10, 8)
	w:SetScript("OnUpdate", function(self, e)
		self.acc = (self.acc or 0) + e
		if self.acc < 0.25 then return end
		self.acc = 0
		local s = LC.session
		if not s or s.over then self.timer:SetValue(0) return end
		local total = tonumber(s.opts.to) or 90
		local left = total - (GetTime() - (s.localStart or GetTime()))
		self.timer:SetValue(math.max(0, left / total))
		if left <= 0 and not s.timedOut then
			s.timedOut = true
			for i, item in ipairs(s.items) do
				if not LC.MyAnswer(i) and not item.award and item.cands[H.Me()] then LC.Respond(i, "timeout", nil, true) end
			end
			CUI.RefreshResponse()
		end
	end)
	return w
end

function CUI.RefreshResponse()
	if not respWin or not respWin:IsShown() then return end
	local s = LC.session
	if not s then respWin:Hide() return end
	local entries = {}
	for i, item in ipairs(s.items) do
		if item.cands[H.Me()] then entries[#entries + 1] = { i = i, item = item } end
	end
	respWin.list:SetItems(entries)
	local answered = 0
	for _, e in ipairs(entries) do if LC.MyAnswer(e.i) then answered = answered + 1 end end
	respWin.info:SetText((L("Reparte %s · %d de %d respondidos · el consejo decide los marcados «Consejo»; los de «Reservas» van primero a quien los reservó.")):format(H.Short(s.ml), answered, #entries))
end

function CUI.ShowResponse()
	if not LC.session then H.Print(L("No hay una sesión de botín en curso.")) return end
	respWin = respWin or BuildResponse()
	respWin:Show()
	CUI.RefreshResponse()
end

-------------------------------------------------------------------------------
-- Ventana de votación (consejo y el que reparte)
-------------------------------------------------------------------------------
local cur = 1   -- objeto elegido

local COLS = {
	{ "Jugador", 8, 150 }, { "Rango", 160, 90 }, { "Respuesta", 254, 170 }, { "Equipado", 428, 90 },
	{ "Tirada", 522, 46 }, { "Votos", 572, 46 },
}

local function CandMenu(c)
	local s = LC.session
	local items = { { text = H.Short(c.n), title = true } }
	if LC.IsML(nil, s) then
		items[#items + 1] = { text = L("Entregar"), fn = function() LC.Award(cur, c.n) end }
		items[#items + 1] = { text = L("Entregar para desencantar"), fn = function() LC.Award(cur, c.n, L("Desencantar"), "de") end }
		items[#items + 1] = { text = L("Entregar para el banco del gremio"), fn = function() LC.Award(cur, c.n, L("Banco"), "bank") end }
		items[#items + 1] = { text = L("Entregar como alter"), fn = function() LC.Award(cur, c.n, L("Alter"), "alt") end }
	end
	items[#items + 1] = { text = L("Susurrar"), fn = function() H.OpenWhisper(c.n) end }
	UI.ContextMenu(items)
end

local function BuildVoting()
	local w = UI.Window("GuildHubCouncil", L("Consejo de botín"), 900, 520)
	w.icon:SetTexture("Interface\\Icons\\INV_Misc_Coin_02")
	-- columna de objetos
	w.itemBtns = {}
	w.side = UI.Panel(w)
	w.side:SetPoint("TOPLEFT", 8, -38); w.side:SetPoint("BOTTOMLEFT", 8, 44); w.side:SetWidth(56)
	-- cabecera del objeto
	w.head = UI.Panel(w)
	w.head:SetPoint("TOPLEFT", w.side, "TOPRIGHT", 8, 0); w.head:SetPoint("RIGHT", -8, 0); w.head:SetHeight(74)
	w.hIcon = CreateFrame("Button", nil, w.head); w.hIcon:SetSize(44, 44); w.hIcon:SetPoint("TOPLEFT", 10, -10)
	w.hIcon.tex = w.hIcon:CreateTexture(nil, "ARTWORK"); w.hIcon.tex:SetAllPoints(); w.hIcon.tex:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	w.hIcon:SetScript("OnEnter", function(self) local s = LC.session; local it = s and s.items[cur]; if it then ItemTip(self, it.l) end end)
	w.hIcon:SetScript("OnLeave", function() GameTooltip:Hide() end)
	w.hName = UI.Text(w.head, "GameFontNormalLarge"); w.hName:SetPoint("TOPLEFT", 64, -10); w.hName:SetPoint("RIGHT", -200, 0); w.hName:SetWordWrap(false)
	w.hDesc = UI.Text(w.head, "GameFontDisableSmall"); w.hDesc:SetPoint("TOPLEFT", 64, -32); w.hDesc:SetPoint("RIGHT", -200, 0)
	w.hRes = UI.Text(w.head, "GameFontHighlightSmall"); w.hRes:SetPoint("TOPLEFT", 64, -50); w.hRes:SetPoint("RIGHT", -10, 0); w.hRes:SetWordWrap(false)
	w.hTag = UI.Text(w.head, "GameFontNormal", nil, "RIGHT"); w.hTag:SetPoint("TOPRIGHT", -12, -12)
	w.hSug = UI.Text(w.head, "GameFontHighlightSmall", nil, "RIGHT"); w.hSug:SetPoint("TOPRIGHT", -12, -32)
	-- candidatos
	w.body = UI.Panel(w)
	w.body:SetPoint("TOPLEFT", w.head, "BOTTOMLEFT", 0, -6); w.body:SetPoint("BOTTOMRIGHT", -8, 44)
	for _, col in ipairs(COLS) do
		local t = UI.Text(w.body, "GameFontNormalSmall", L(col[1])); t:SetPoint("TOPLEFT", col[2] + 4, -8)
	end
	w.list = UI.List(w.body, 26, function(row)
		row.name = UI.Text(row, "GameFontHighlightSmall"); row.name:SetPoint("LEFT", 8, 0); row.name:SetWidth(146); row.name:SetWordWrap(false)
		row.rank = UI.Text(row, "GameFontDisableSmall"); row.rank:SetPoint("LEFT", 160, 0); row.rank:SetWidth(88); row.rank:SetWordWrap(false)
		row.resp = UI.Text(row, "GameFontHighlightSmall"); row.resp:SetPoint("LEFT", 254, 0); row.resp:SetWidth(168); row.resp:SetWordWrap(false)
		row.gear = {}
		for g = 1, 2 do
			local b = CreateFrame("Button", nil, row)
			b:SetSize(20, 20); b:SetPoint("LEFT", 428 + (g - 1) * 44, 0)
			b.tex = b:CreateTexture(nil, "ARTWORK"); b.tex:SetAllPoints(); b.tex:SetTexCoord(0.07, 0.93, 0.07, 0.93)
			b.il = UI.Text(b, "GameFontHighlightSmall"); b.il:SetPoint("LEFT", b, "RIGHT", 2, 0)
			b:SetScript("OnEnter", function(self) if self.id then GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); pcall(GameTooltip.SetItemByID, GameTooltip, self.id); GameTooltip:Show() end end)
			b:SetScript("OnLeave", function() GameTooltip:Hide() end)
			row.gear[g] = b
		end
		row.roll = UI.Text(row, "GameFontHighlightSmall", nil, "CENTER"); row.roll:SetPoint("LEFT", 522, 0); row.roll:SetWidth(46)
		row.votes = UI.Text(row, "GameFontHighlightSmall", nil, "CENTER"); row.votes:SetPoint("LEFT", 572, 0); row.votes:SetWidth(46)
		row.noteIcon = row:CreateTexture(nil, "ARTWORK"); row.noteIcon:SetSize(14, 14); row.noteIcon:SetPoint("LEFT", 624, 0)
		row.noteIcon:SetTexture("Interface\\Buttons\\UI-GuildButton-PublicNote-Up")
		row.vote = UI.Button(row, L("Votar"), 64, 20)
		row.vote:SetPoint("LEFT", 646, 0)
		row.award = UI.Button(row, L("Entregar"), 74, 20)
		row.award:SetPoint("LEFT", row.vote, "RIGHT", 6, 0)
		row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
		row:SetScript("OnClick", function(self, button) if button == "RightButton" and self.item then CandMenu(self.item) end end)
		row:SetScript("OnEnter", function(self)
			local c, s = self.item, LC.session
			if not c or not s then return end
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:AddLine(H.ColorName(c.n, c.c))
			GameTooltip:AddLine(L("Respuesta: ") .. Colored(s, c.r))
			if c.note then GameTooltip:AddLine(L("Nota: ") .. c.note, 1, 0.82, 0, true) end
			local item = s.items[cur]
			local bt = item and BisTag(item.id, c.n)
			if bt then GameTooltip:AddLine(L("En su lista BiS como: ") .. bt) end
			local count = item and item.sr and item.sr[c.n]
			if count then GameTooltip:AddLine((L("Reservó este objeto %d vez/veces en la lista activa.")):format(count), 1, 0.5, 1) end
			if count and item then
				local spec, rnote = LC.ReserveInfo(item.id, c.n)
				if spec then GameTooltip:AddLine(L("Especialización de la reserva: ") .. spec, 0.8, 0.8, 0.8) end
				if rnote then GameTooltip:AddLine(L("Nota de la reserva: ") .. rnote, 1, 0.82, 0, true) end
			end
			if c.r == "rm" then GameTooltip:AddLine(L("Marcó «Reservado» a mano: revisá la lista de reservas."), 1, 0.6, 0.6, true) end
			if c.vc > 0 and not s.opts.anon then
				local v = {}
				for n in pairs(c.votes) do v[#v + 1] = H.Short(n) end
				GameTooltip:AddLine(L("Votos: ") .. table.concat(v, ", "), 0.7, 0.9, 1, true)
			end
			if LC.IsML(nil, s) then GameTooltip:AddLine(L("Clic derecho: entregar, desencantar, banco..."), 0.5, 0.8, 1) end
			GameTooltip:Show()
		end)
		row:SetScript("OnLeave", function() GameTooltip:Hide() end)
	end, function(row, c)
		local s = LC.session
		local item = s.items[cur]
		row.name:SetText(H.ColorName(c.n, c.c))
		local r = H.roster and H.roster[c.n]
		row.rank:SetText(r and r.rankName or "")
		local bt = item and BisTag(item.id, c.n)
		row.resp:SetText(Colored(s, c.r) .. (bt and (" · " .. bt) or ""))
		for g = 1, 2 do
			local b, d = row.gear[g], c.gear and c.gear[g]
			b.id = d and tonumber(d[1])
			if b.id then b.tex:SetTexture(ItemIcon(b.id)); b.il:SetText(tonumber(d[2]) or ""); b:Show() else b:Hide() end
		end
		row.roll:SetText(c.roll or "")
		local council = LC.IsCouncil(nil, s)
		local showVotes = council or not s.opts.hv
		row.votes:SetText(showVotes and (c.vc > 0 and ("|cff40ff40" .. c.vc .. "|r") or "0") or "-")
		row.noteIcon:SetShown(c.note ~= nil)
		local voted = c.votes[H.Me()]
		row.vote:SetShown(council and not item.award)
		row.vote:SetText(voted and L("Quitar") or L("Votar"))
		row.vote:SetScript("OnClick", function() LC.Vote(cur, c.n, not voted) end)
		row.award:SetShown(LC.IsML(nil, s) and not item.award)
		row.award:SetScript("OnClick", function()
			UI.Confirm((L("¿Entregar %s a %s?")):format(item.l, H.Short(c.n)), function() LC.Award(cur, c.n) end)
		end)
		if item.award and item.award.w == c.n then row.name:SetText("|TInterface\\RaidFrame\\ReadyCheck-Ready:14|t " .. H.ColorName(c.n, c.c)) end
	end)
	w.list:SetPoint("TOPLEFT", 4, -26); w.list:SetPoint("BOTTOMRIGHT", -4, 4)
	-- pie
	w.status = UI.Text(w, "GameFontDisableSmall"); w.status:SetPoint("BOTTOMLEFT", 14, 16)
	w.endBtn = UI.Button(w, L("Terminar sesión"), 130, 24, function()
		UI.Confirm(L("¿Terminar la sesión de botín? Los objetos sin entregar quedan sin repartir."), function() LC.End() end)
	end)
	w.endBtn:SetPoint("BOTTOMRIGHT", -10, 10)
	w.reroll = UI.Button(w, L("Tirar de nuevo"), 120, 24, function() LC.Reroll(cur) end, L("Nuevas tiradas para este objeto (para desempatar). Las ve todo el consejo."))
	w.reroll:SetPoint("RIGHT", w.endBtn, "LEFT", -8, 0)
	w.sugBtn = UI.Button(w, L("Entregar al sugerido"), 200, 24, function()
		local s = LC.session
		local item = s and s.items[cur]
		local who = item and LC.Suggest(item)
		if who then UI.Confirm((L("¿Entregar %s a %s?")):format(item.l, H.Short(who)), function() LC.Award(cur, who) end) end
	end)
	w.sugBtn:SetPoint("RIGHT", w.reroll, "LEFT", -8, 0)
	return w
end

local function ItemButton(w, i)
	local b = w.itemBtns[i]
	if b then return b end
	b = CreateFrame("Button", nil, w.side)
	b:SetSize(40, 40); b:SetPoint("TOP", 0, -8 - (i - 1) * 46)
	b.tex = b:CreateTexture(nil, "ARTWORK"); b.tex:SetAllPoints(); b.tex:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	b.sel = b:CreateTexture(nil, "OVERLAY"); b.sel:SetPoint("TOPLEFT", -3, 3); b.sel:SetPoint("BOTTOMRIGHT", 3, -3)
	b.sel:SetColorTexture(UI.ACCENT[1], UI.ACCENT[2], UI.ACCENT[3], 0.35); b.sel:SetDrawLayer("BACKGROUND")
	b.done = b:CreateTexture(nil, "OVERLAY"); b.done:SetSize(18, 18); b.done:SetPoint("BOTTOMRIGHT", 4, -4)
	b.done:SetTexture("Interface\\RaidFrame\\ReadyCheck-Ready")
	b:SetScript("OnClick", function() cur = i; CUI.RefreshVoting() end)
	b:SetScript("OnEnter", function(self) local s = LC.session; if s and s.items[i] then ItemTip(self, s.items[i].l) end end)
	b:SetScript("OnLeave", function() GameTooltip:Hide() end)
	w.itemBtns[i] = b
	return b
end

function CUI.RefreshVoting()
	if not voteWin or not voteWin:IsShown() then return end
	local w, s = voteWin, LC.session
	if not s then w:Hide() return end
	if not s.items[cur] then cur = 1 end
	for i, item in ipairs(s.items) do
		local b = ItemButton(w, i)
		b.tex:SetTexture(ItemIcon(item.id))
		b.sel:SetShown(i == cur)
		b.done:SetShown(item.award ~= nil)
		b:Show()
	end
	for i = #s.items + 1, #w.itemBtns do w.itemBtns[i]:Hide() end
	local item = s.items[cur]
	if not item then return end
	w.hIcon.tex:SetTexture(ItemIcon(item.id))
	w.hName:SetText(item.l)
	w.hDesc:SetText(ItemDesc(item.l))
	w.hTag:SetText(ModeTag(item))
	local res = Reservers(item)
	w.hRes:SetText(#res > 0 and (L("|cffff80ffReservado por:|r ") .. table.concat(res, ", ")) or L("|cff888888Nadie lo reservó.|r"))
	local who = H.Bis and H.Bis.Who(item.id)
	if who and (#who.b + #who.u) > 0 then
		local bt = {}
		if #who.b > 0 then bt[#bt + 1] = L("|cff40ff40BiS:|r ") .. table.concat(who.b, ", "):gsub("%-[^,]+", "") end
		if #who.u > 0 then bt[#bt + 1] = L("|cff80c0ffMejora:|r ") .. table.concat(who.u, ", "):gsub("%-[^,]+", "") end
		w.hRes:SetText(w.hRes:GetText() .. "   " .. table.concat(bt, "  "))
	end
	local isML = LC.IsML(nil, s)
	if item.award then
		w.hSug:SetText((L("|cff40ff40Entregado a %s|r (%s)")):format(H.Short(item.award.w or "?"), item.award.why or ""))
	else
		local sug = LC.Suggest(item)
		local _, tie = LC.SRWinner(item)
		local extra = (not item.council and tie) and L(" |cffffd100(empate de reservas: ganó la tirada)|r") or ""
		w.hSug:SetText(sug and (L("Sugerido: ") .. H.Short(sug) .. extra) or L("|cff888888Sin sugerencia todavía|r"))
	end
	w.list:SetItems(LC.Sorted(item, s))
	local total, answered = 0, 0
	for _, c in pairs(item.cands) do
		total = total + 1
		if c.r ~= "wait" then answered = answered + 1 end
	end
	w.status:SetText((L("Reparte %s · respondieron %d de %d · %s"))
		:format(H.Short(s.ml), answered, total, s.over and L("|cffff6060sesión terminada|r") or (LC.IsCouncil(nil, s) and L("sos del consejo") or L("mirando"))))
	w.endBtn:SetShown(isML and not s.over)
	w.reroll:SetShown(isML and not item.award and not s.over)
	local sug = not item.award and LC.Suggest(item)
	w.sugBtn:SetShown(isML and sug and not s.over and true or false)
	if sug then w.sugBtn:SetText((L("Entregar a %s")):format(H.Short(sug))) end
end

function CUI.ShowVoting()
	if not LC.session then H.Print(L("No hay una sesión de botín en curso.")) return end
	voteWin = voteWin or BuildVoting()
	voteWin:Show()
	CUI.RefreshVoting()
end

-------------------------------------------------------------------------------
-- Ventana de sesión (el que reparte arma la lista)
-------------------------------------------------------------------------------
local function AddFromBags()
	local out, seen = {}, {}
	local q = LC.Cfg().quality or 4
	local C = C_Container
	for bag = 0, 4 do
		for slot = 1, (C.GetContainerNumSlots(bag) or 0) do
			local link = Plain(C.GetContainerItemLink(bag, slot))
			local id = LC.ItemID(link)
			if id and not seen[id] then
				seen[id] = true
				local _, _, quality = C_Item.GetItemInfo(link)
				if (Plain(quality) or 0) >= math.min(q, 3) then
					out[#out + 1] = { text = ("|T%s:14|t %s"):format(ItemIcon(id), link), fn = function() LC.AddPending(link) end }
				end
			end
		end
	end
	if #out == 0 then out[1] = { text = L("No hay objetos de esa calidad en tus bolsas."), disabled = true } end
	table.insert(out, 1, { text = L("Agregar desde tus bolsas"), title = true })
	UI.ContextMenu(out)
end

local function BuildSession()
	local w = UI.Window("GuildHubCouncilSession", L("Sesión de botín"), 460, 430)
	w.icon:SetTexture("Interface\\Icons\\INV_Box_02")
	w.info = UI.Text(w, "GameFontDisableSmall",
		L("Juntá los objetos a repartir: se agregan solos al abrir el cadáver como maestro despojador, o desde tus bolsas, arrastrándolos acá o con Shift+clic con esta ventana abierta."))
	w.info:SetPoint("TOPLEFT", 12, -40); w.info:SetPoint("RIGHT", -12, 0)
	w.list = UI.List(w, 30, function(row)
		row.tex = row:CreateTexture(nil, "ARTWORK"); row.tex:SetSize(24, 24); row.tex:SetPoint("LEFT", 6, 0)
		row.name = UI.Text(row, "GameFontHighlightSmall"); row.name:SetPoint("LEFT", 36, 0); row.name:SetPoint("RIGHT", -110, 0); row.name:SetWordWrap(false)
		row.tag = UI.Text(row, "GameFontNormalSmall", nil, "RIGHT"); row.tag:SetPoint("RIGHT", -34, 0)
		row.del = UI.IconButton(row, "Interface\\Buttons\\UI-StopButton", 14, function() if row.index then LC.RemovePending(row.index) end end, L("Quitar"))
		row.del:SetPoint("RIGHT", -8, 0)
		row:SetScript("OnEnter", function(self) if self.item then ItemTip(self, self.item.l) end end)
		row:SetScript("OnLeave", function() GameTooltip:Hide() end)
	end, function(row, p)
		row.tex:SetTexture(ItemIcon(LC.ItemID(p.l)))
		row.name:SetText(p.l)
		row.tag:SetText(LC.IsCouncilItem(p.l) and L("|cff66c2ffConsejo|r") or L("|cffff80ffReservas|r"))
	end)
	w.list:SetPoint("TOPLEFT", 8, -80); w.list:SetPoint("BOTTOMRIGHT", -8, 80)
	w.empty = UI.Text(w, "GameFontDisable", L("Todavía no hay objetos."), "CENTER"); w.empty:SetPoint("CENTER", 0, 10)
	w:EnableMouse(true)
	local function Drop()
		local kind, _, link = GetCursorInfo()
		if kind == "item" and link then ClearCursor(); LC.AddPending(link) end
	end
	w:SetScript("OnReceiveDrag", Drop)
	w:SetScript("OnMouseUp", function() if GetCursorInfo() then Drop() end end)
	w.add = UI.Button(w, L("Agregar desde bolsas"), 160, 24, AddFromBags)
	w.add:SetPoint("BOTTOMLEFT", 10, 44)
	w.clear = UI.Button(w, L("Vaciar"), 80, 24, function() LC.ClearPending() end)
	w.clear:SetPoint("LEFT", w.add, "RIGHT", 6, 0)
	w.mode = UI.Dropdown(w, 170, function()
		return { { value = "srcouncil", text = L("Reservas + consejo") }, { value = "council", text = L("Sólo consejo") }, { value = "sr", text = L("Sólo reservas") } }
	end, function() return LC.Cfg().mode end, function(v) LC.Cfg().mode = v; CUI.RefreshSession() end)
	w.mode:SetPoint("BOTTOMRIGHT", -10, 46)
	w.start = UI.Button(w, L("Empezar sesión"), 150, 26, function() LC.Start() end)
	w.start:SetPoint("BOTTOMRIGHT", -10, 10)
	w.test = UI.Button(w, L("Probar solo"), 110, 26, function() LC.Test() end, L("Una sesión de prueba sólo para vos (fuera de grupo), para ver cómo funciona."))
	w.test:SetPoint("RIGHT", w.start, "LEFT", -8, 0)
	w.opts = UI.Button(w, L("Opciones"), 90, 26, function() H.settingsCat = "council"; UI.ShowPage("settings") end)
	w.opts:SetPoint("BOTTOMLEFT", 10, 10)
	return w
end

function CUI.RefreshSession()
	if not sessWin or not sessWin:IsShown() then return end
	sessWin.list:SetItems(LC.pending)
	sessWin.empty:SetShown(#LC.pending == 0)
	sessWin.mode:Refresh()
	sessWin.test:SetShown(not IsInGroup())
end

function CUI.ShowSession()
	sessWin = sessWin or BuildSession()
	sessWin:Show()
	CUI.RefreshSession()
end

-- Shift+clic en un objeto con la ventana de sesión abierta: agregarlo.
if hooksecurefunc and HandleModifiedItemClick then
	hooksecurefunc("HandleModifiedItemClick", function(link)
		if sessWin and sessWin:IsShown() and IsShiftKeyDown() and type(link) == "string" and link:find("|Hitem:") then
			LC.AddPending(link)
		end
	end)
end

-------------------------------------------------------------------------------
-- Enlaces con la lógica
-------------------------------------------------------------------------------
function CUI.OnStart(s)
	s.localStart = GetTime()
	cur = 1
	if s.items[1] and s.items[1].cands[H.Me()] then
		local need = false
		for i in ipairs(s.items) do if not LC.MyAnswer(i) then need = true end end
		if need or LC.IsML(nil, s) then CUI.ShowResponse() end
	end
	if LC.IsCouncil(nil, s) or LC.IsML(nil, s) then CUI.ShowVoting() end
	if sessWin then sessWin:Hide() end
end

function CUI.OnEnd()
	if respWin then respWin:Hide() end
	CUI.RefreshVoting()
end

-- Lo que abre el atajo o el botón: la ventana que corresponda.
function CUI.Toggle()
	local s = LC.session
	if s and not s.over then
		if LC.IsCouncil(nil, s) or LC.IsML(nil, s) then
			if voteWin and voteWin:IsShown() then voteWin:Hide() else CUI.ShowVoting() end
		else
			if respWin and respWin:IsShown() then respWin:Hide() else CUI.ShowResponse() end
		end
		return
	end
	if LC.CanLead() then
		if sessWin and sessWin:IsShown() then sessWin:Hide() else CUI.ShowSession() end
	elseif s then
		CUI.ShowVoting()
	else
		H.Print(L("No hay una sesión de botín en curso. La empieza el líder, un asistente o el maestro despojador."))
	end
end

local refresh = H.Debounce(0.2, function()
	CUI.RefreshResponse(); CUI.RefreshVoting(); CUI.RefreshSession()
end)
H:On("GH_COUNCIL", refresh)
H:On("GET_ITEM_INFO_RECEIVED", function()
	if (respWin and respWin:IsShown()) or (voteWin and voteWin:IsShown()) or (sessWin and sessWin:IsShown()) then refresh() end
end)

-------------------------------------------------------------------------------
-- Opciones (pestaña «Consejo de botín» en Botín)
-------------------------------------------------------------------------------
local TYPE_LABELS = {
	{ "weapon", "Armas" }, { "trinket", "Abalorios" }, { "set", "Piezas de conjunto y fichas" },
	{ "jewelry", "Collares y anillos" }, { "offhand", "Escudos y sostenidos" }, { "relic", "Reliquias" },
	{ "recipe", "Recetas" },
}
local ASSIGNS = { { value = "ms", text = "Principal" }, { value = "os", text = "Secundaria" }, { value = "alt", text = "Alter" } }

function CUI.BuildOptions(p)
	local cfg = LC.Cfg
	local colL = CreateFrame("Frame", nil, p)
	colL:SetPoint("TOPLEFT", 0, 0); colL:SetPoint("BOTTOMRIGHT", p, "BOTTOM", -4, 0)
	local colR = CreateFrame("Frame", nil, p)
	colR:SetPoint("TOPLEFT", p, "TOP", 4, 0); colR:SetPoint("BOTTOMRIGHT", 0, 0)
	p.checks, p.drops, p.edits = {}, {}, {}
	local function Check(parent, label, key, tip)
		local c = UI.Check(parent, label, function() return cfg()[key] end, function(v) cfg()[key] = v end, tip)
		p.checks[#p.checks + 1] = c
		return c
	end

	-- izquierda: qué es, modo y consejo
	local info = UI.Card(colL, L("Consejo de botín"), nil, 108)
	local b1 = UI.Button(info, L("Abrir (sesión o votación)"), 190, 24, function() CUI.Toggle() end)
	b1:SetPoint("TOPLEFT", 12, -32)
	local b2 = UI.Button(info, L("Probar solo"), 110, 24, function() LC.Test() end, L("Una sesión de prueba sólo para vos (fuera de grupo)."))
	b2:SetPoint("LEFT", b1, "RIGHT", 8, 0)
	UI.CardHint(info, L("Atajo: /gh consejo · también una tecla en Opciones > Atajos > GuildHub"))

	local mode = UI.Card(colL, L("Modo"), info, 190)
	p.mode = UI.Dropdown(mode, 200, function()
		return { { value = "srcouncil", text = L("Reservas + consejo") }, { value = "council", text = L("Sólo consejo") }, { value = "sr", text = L("Sólo reservas") } }
	end, function() return cfg().mode end, function(v) cfg().mode = v; CUI.RefreshOptions(p) end)
	p.mode:SetPoint("TOPLEFT", 12, -30)
	p.modeHelp = UI.Text(mode, "GameFontDisableSmall"); p.modeHelp:SetPoint("LEFT", p.mode, "RIGHT", 10, 0); p.modeHelp:SetPoint("RIGHT", -10, 0)
	local tl = UI.Text(mode, "GameFontNormalSmall", L("Van al consejo:")); tl:SetPoint("TOPLEFT", 12, -60)
	p.types = {}
	for i, t in ipairs(TYPE_LABELS) do
		local c = UI.Check(mode, L(t[2]), function() return cfg().types[t[1]] end, function(v) cfg().types[t[1]] = v end)
		local col, r = (i - 1) % 2, math.floor((i - 1) / 2)
		c:SetPoint("TOPLEFT", 14 + col * 200, -78 - r * 20)
		p.types[#p.types + 1] = c
	end
	p.items = UI.Edit(mode, 300, 22, { max = 600, onChange = function(t) cfg().items = t end })
	p.items:SetPoint("BOTTOMLEFT", 12, 10); p.items:SetPoint("RIGHT", -12, 0)
	local ih = UI.Text(p.items, "GameFontDisableSmall", L("Además, siempre al consejo: números o nombres de objetos, separados por comas")); ih:SetPoint("LEFT", 6, 0); ih:SetPoint("RIGHT", -6, 0); ih:SetWordWrap(false)
	p.items.edit:HookScript("OnTextChanged", function(self) ih:SetShown(self:GetText() == "") end)

	local who = UI.Card(colL, L("Quién es el consejo"), mode, 124)
	local rl = UI.Text(who, "GameFontHighlightSmall", L("Rangos del gremio hasta:")); rl:SetPoint("TOPLEFT", 12, -34)
	p.rank = UI.Dropdown(who, 170, function()
		local out = {}
		for i, n in pairs(H.RankNames()) do out[#out + 1] = { value = i, text = n } end
		table.sort(out, function(a, b) return a.value < b.value end)
		return out
	end, function() return cfg().minRank end, function(v) cfg().minRank = v end)
	p.rank:SetPoint("LEFT", rl, "RIGHT", 10, 0)
	p.leaders = Check(who, L("El líder y los asistentes de la banda también"), "leaders")
	p.leaders:SetPoint("TOPLEFT", 12, -60)
	p.names = UI.Edit(who, 300, 22, { max = 400, onChange = function(t) cfg().names = t end })
	p.names:SetPoint("BOTTOMLEFT", 12, 10); p.names:SetPoint("RIGHT", -12, 0)
	local nh = UI.Text(p.names, "GameFontDisableSmall", L("Otros miembros del consejo, separados por comas")); nh:SetPoint("LEFT", 6, 0); nh:SetPoint("RIGHT", -6, 0); nh:SetWordWrap(false)
	p.names.edit:HookScript("OnTextChanged", function(self) nh:SetShown(self:GetText() == "") end)

	-- derecha: respuestas y votación
	local resp = UI.Card(colR, L("Botones de respuesta"), nil, 214)
	local nl = UI.Text(resp, "GameFontHighlightSmall", L("Cantidad:")); nl:SetPoint("TOPLEFT", 12, -34)
	p.num = UI.Dropdown(resp, 70, function()
		local out = {}
		for i = 1, 6 do out[i] = { value = i, text = tostring(i) } end
		return out
	end, function() return cfg().numButtons end, function(v) cfg().numButtons = v; CUI.RefreshOptions(p) end)
	p.num:SetPoint("LEFT", nl, "RIGHT", 8, 0)
	local fx = UI.Text(resp, "GameFontDisableSmall", L("Siempre están además «Reservado» y «Pasar»."))
	fx:SetPoint("LEFT", p.num, "RIGHT", 10, 0); fx:SetPoint("RIGHT", -10, 0)
	p.btnRows = {}
	for i = 1, 6 do
		local e = UI.Edit(resp, 170, 20, { max = 30, onChange = function(t) cfg().buttons[i].t = t end })
		e:SetPoint("TOPLEFT", 12, -60 - (i - 1) * 24)
		local d = UI.Dropdown(resp, 110, function() return ASSIGNS end, function() return cfg().buttons[i].a end, function(v) cfg().buttons[i].a = v end)
		d:SetPoint("LEFT", e, "RIGHT", 8, 0)
		p.btnRows[i] = { e = e, d = d }
	end
	local asg = UI.Text(resp, "GameFontDisableSmall", L("A la derecha: cómo queda en el historial de botín."))
	asg:SetPoint("BOTTOMLEFT", 12, 8)

	local vote = UI.Card(colR, L("Votación y entrega"), resp, 348)
	local opts = {
		{ "selfVote", "Votar por uno mismo" }, { "multiVote", "Votar a varios" },
		{ "anon", "Votos anónimos" }, { "hideVotes", "Ocultar votos a los demás" },
		{ "note", "Pedir nota con la respuesta" }, { "announceSR", "Anunciar botín y reservas", "Al abrir el cadáver como maestro despojador (o líder), anuncia en la banda qué soltó y quién reservó cada objeto. Una sola vez por cadáver. Sólo avisa: entregar es siempre con tu clic." },
		{ "announce", "Anunciar en la banda" }, { "autoTrade", "Poner el objeto al comerciar", "Al abrir el comercio con el ganador, el objeto se pone solo en la ventana." },
		{ "autoAdd", "Juntar al abrir el cadáver", "Como maestro despojador, los objetos de la calidad elegida se agregan solos a la sesión." },
		{ "autoStart", "Y empezar la sesión sola" },
		{ "autoPass", "Pasar sola en armaduras que no puedo usar", "Opción personal: vale para tus respuestas." },
	}
	for i, o in ipairs(opts) do
		local c = Check(vote, L(o[2]), o[1], o[3] and L(o[3]) or nil)
		c:SetPoint("TOPLEFT", 12, -32 - (i - 1) * 22)
	end
	local tlab = UI.Text(vote, "GameFontHighlightSmall", L("Segundos para responder:")); tlab:SetPoint("BOTTOMLEFT", 12, 42)
	p.timeout = UI.Edit(vote, 50, 20, { numeric = true, max = 3, onChange = function(t) local n = tonumber(t); if n and n >= 10 then cfg().timeout = n end end })
	p.timeout:SetPoint("LEFT", tlab, "RIGHT", 8, 0)
	local ql = UI.Text(vote, "GameFontHighlightSmall", L("Calidad mínima:")); ql:SetPoint("BOTTOMLEFT", 12, 14)
	p.quality = UI.Dropdown(vote, 120, function()
		local out = {}
		for q = 2, 5 do
			local c = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
			out[#out + 1] = { value = q, text = (c and c.hex or "") .. (_G["ITEM_QUALITY" .. q .. "_DESC"] or q) .. "|r" }
		end
		return out
	end, function() return cfg().quality end, function(v) cfg().quality = v end)
	p.quality:SetPoint("LEFT", ql, "RIGHT", 8, 0)
end

local MODE_HELP = {
	srcouncil = "Lo reservado va a quien lo reservó; los tipos marcados abajo los decide el consejo.",
	council = "Todo lo decide el consejo (las reservas se ven como respuesta).",
	sr = "Todo por reservas: gana quien más veces lo reservó; empate: tirada.",
}

function CUI.RefreshOptions(p)
	local c = LC.Cfg()
	for _, ch in ipairs(p.checks) do ch:Refresh() end
	for _, ch in ipairs(p.types) do ch:Refresh(); ch:SetEnabled(c.mode == "srcouncil") ; ch:SetAlpha(c.mode == "srcouncil" and 1 or 0.4) end
	p.mode:Refresh(); p.rank:Refresh(); p.num:Refresh(); p.quality:Refresh()
	p.modeHelp:SetText(L(MODE_HELP[c.mode] or ""))
	p.items:SetAlpha(c.mode == "srcouncil" and 1 or 0.4)
	if not p.items.edit:HasFocus() then p.items:SetText(c.items or "") end
	if not p.names.edit:HasFocus() then p.names:SetText(c.names or "") end
	if not p.timeout.edit:HasFocus() then p.timeout:SetText(tostring(c.timeout or 90)) end
	for i, r in ipairs(p.btnRows) do
		local on = i <= (c.numButtons or 4)
		r.e:SetShown(on); r.d:SetShown(on)
		if on then
			if not r.e.edit:HasFocus() then r.e:SetText(c.buttons[i].t or "") end
			r.d:Refresh()
		end
	end
end

H.LT(ASSIGNS)
