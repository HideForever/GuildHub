-- GuildHub :: pestaña «Listas BiS» dentro de Botín
-- Izquierda: mi lista (buscador para agregar, BiS o mejora, quitar). Derecha: lo que busca
-- todo el gremio, con buscador por objeto o jugador.
local _, H = ...
local L = H.L
local UI = H.UI
local Plain = H.Plain

local BU = {}
H.BisUI = BU

local function ItemLink(id, n)
	local _, link = C_Item.GetItemInfo(id)
	link = Plain(link)
	if link then return link end
	return "|cffa335ee[" .. (n or ("#" .. id)) .. "]|r"
end

local function ItemRow(row)
	row.icon = row:CreateTexture(nil, "ARTWORK"); row.icon:SetSize(20, 20); row.icon:SetPoint("LEFT", 4, 0)
	row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	row:SetScript("OnEnter", function(self)
		if not self.item then return end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		pcall(GameTooltip.SetItemByID, GameTooltip, self.item.id)
		GameTooltip:Show()
	end)
	row:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

function BU.Build(p)
	-- mi lista
	local left = UI.Panel(p)
	left:SetPoint("TOPLEFT", 0, -4); left:SetPoint("BOTTOMLEFT", 0, 0); left:SetWidth(400)
	local lt = UI.Text(left, "GameFontNormal", L("Mi lista BiS")); lt:SetPoint("TOPLEFT", 12, -10)
	p.imp = UI.Button(left, L("Importar de WowSims"), 150, 20, function() BU.ShowImport() end,
		L("Pegá el equipo exportado del simulador y la lista se arma sola."))
	p.imp:SetPoint("TOPRIGHT", -8, -6)
	p.count = UI.Text(left, "GameFontDisableSmall"); p.count:SetPoint("RIGHT", p.imp, "LEFT", -8, 0)
	p.kind = "b"
	p.add = UI.ItemSearch(left, 250, function(id, n)
		if H.Bis.Add(id, n, p.kind) then UI.RefreshCurrent() end
	end, L("Agregar objeto: escribí su nombre"), { gear = true })
	p.add:SetPoint("TOPLEFT", 12, -32)
	p.kindBtn = UI.Button(left, "", 110, 22, function() p.kind = p.kind == "b" and "u" or "b"; BU.Refresh(p) end,
		L("Cómo se agrega el próximo objeto: BiS (lo mejor) o Mejora (sirve mientras tanto)."))
	p.kindBtn:SetPoint("LEFT", p.add, "RIGHT", 6, 0)
	p.mine = UI.List(left, 26, function(row)
		ItemRow(row)
		row.name = UI.Text(row, "GameFontHighlightSmall"); row.name:SetPoint("LEFT", 30, 0); row.name:SetPoint("RIGHT", -150, 0); row.name:SetWordWrap(false)
		row.slot = UI.Text(row, "GameFontDisableSmall"); row.slot:SetPoint("RIGHT", -110, 0); row.slot:SetWidth(70); row.slot:SetJustifyH("RIGHT")
		row.k = UI.Button(row, "", 60, 18, function() if row.item then H.Bis.Toggle(row.item.id); UI.RefreshCurrent() end end, L("Cambiar entre BiS y Mejora."))
		row.k:SetPoint("RIGHT", -28, 0)
		row.x = UI.Button(row, "x", 22, 18, function() if row.item then H.Bis.Remove(row.item.id); UI.RefreshCurrent() end end, L("Quitar de mi lista."))
		row.x:SetPoint("RIGHT", -4, 0)
		row:SetScript("OnClick", function(self)
			if self.item and IsModifiedClick("CHATLINK") and ChatEdit_InsertLink then ChatEdit_InsertLink(ItemLink(self.item.id, self.item.n)) end
		end)
	end, function(row, it)
		row.icon:SetTexture(C_Item.GetItemIconByID and C_Item.GetItemIconByID(it.id) or nil)
		local got = H.Bis.Got(H.Me(), it.id)
		row.name:SetText(ItemLink(it.id, it.n) .. (got and " |TInterface\\RaidFrame\\ReadyCheck-Ready:12|t" or ""))
		row.slot:SetText(select(2, H.Bis.SlotOf(it.id)) or "")
		row.k.text:SetText(it.k == "u" and L("|cff80c0ffMejora|r") or L("|cff40ff40BiS|r"))
	end)
	p.mine:SetPoint("TOPLEFT", 6, -62); p.mine:SetPoint("BOTTOMRIGHT", -6, 30)
	p.mineEmpty = UI.Text(left, "GameFontDisable", L("Todavía no armaste tu lista. Buscá un objeto arriba para agregarlo."), "CENTER")
	p.mineEmpty:SetPoint("CENTER", p.mine, "CENTER"); p.mineEmpty:SetWidth(330)
	local hint = UI.Text(left, "GameFontDisableSmall")
	hint:SetPoint("BOTTOMLEFT", 12, 10); hint:SetPoint("RIGHT", -12, 0); hint:SetJustifyH("LEFT")
	hint:SetText(L("Se comparte con el gremio y se ve en el cartel de cada objeto.") .. " |TInterface\\RaidFrame\\ReadyCheck-Ready:12|t " .. L("ya lo recibiste."))

	-- el gremio
	local right = UI.Panel(p)
	right:SetPoint("TOPLEFT", left, "TOPRIGHT", 8, 0); right:SetPoint("BOTTOMRIGHT")
	local rt = UI.Text(right, "GameFontNormal", L("Lo que busca el gremio")); rt:SetPoint("TOPLEFT", 12, -10)
	p.gcount = UI.Text(right, "GameFontDisableSmall"); p.gcount:SetPoint("TOPRIGHT", -12, -12)
	p.search = UI.Edit(right, 160, 22, { search = true, onChange = function() BU.Refresh(p) end })
	p.search:SetPoint("TOPLEFT", 12, -32)
	local sh = UI.Text(p.search, "GameFontDisableSmall", L("Filtrar por objeto o jugador")); sh:SetPoint("LEFT", 8, 0); sh:SetPoint("RIGHT", -6, 0); sh:SetWordWrap(false)
	p.search.edit:HookScript("OnTextChanged", function(self) sh:SetShown(self:GetText() == "") end)
	p.onlyRaid = false
	p.raidChk = UI.Check(right, L("Sólo los de mi banda"), function() return p.onlyRaid end, function(v) p.onlyRaid = v; BU.Refresh(p) end)
	p.spec = false
	p.specDrop = UI.Dropdown(right, 170, function() return BU.SpecItems() end, function() return p.spec end, function(v) p.spec = v; BU.Refresh(p) end)
	p.specDrop:SetPoint("LEFT", p.search, "RIGHT", 8, 0)
	p.raidChk:SetPoint("LEFT", p.specDrop, "RIGHT", 10, 0)
	p.guild = UI.List(right, 26, function(row)
		ItemRow(row)
		row.name = UI.Text(row, "GameFontHighlightSmall"); row.name:SetPoint("LEFT", 30, 0); row.name:SetWidth(220); row.name:SetWordWrap(false)
		row.who = UI.Text(row, "GameFontHighlightSmall"); row.who:SetPoint("LEFT", 256, 0); row.who:SetPoint("RIGHT", -6, 0); row.who:SetWordWrap(false); row.who:SetJustifyH("LEFT")
		row:SetScript("OnClick", function(self)
			if self.item and IsModifiedClick("CHATLINK") and ChatEdit_InsertLink then ChatEdit_InsertLink(ItemLink(self.item.id, self.item.n)) end
		end)
	end, function(row, it)
		row.icon:SetTexture(C_Item.GetItemIconByID and C_Item.GetItemIconByID(it.id) or nil)
		row.name:SetText(ItemLink(it.id, it.n))
		row.who:SetText(it.whoText)
	end)
	p.guild:SetPoint("TOPLEFT", 6, -62); p.guild:SetPoint("BOTTOMRIGHT", -6, 6)
	p.guildEmpty = UI.Text(right, "GameFontDisable", L("Nadie del gremio armó su lista todavía."), "CENTER")
	p.guildEmpty:SetPoint("CENTER", p.guild, "CENTER")
end

-- Importar desde WowSims: se pega el JSON exportado del simulador y se arma la lista.
local impWin
function BU.ShowImport()
	if not impWin then
		local w = UI.Window("GuildHubBisImport", L("Importar lista BiS desde WowSims"), 560, 430)
		w:SetFrameStrata("DIALOG")
		w.icon:SetTexture("Interface\\Icons\\INV_Misc_Note_01")
		local steps = UI.Text(w, "GameFontHighlightSmall", L("1. En WowSims armá el equipo que querés (o cargá una lista BiS del simulador).\n2. Arriba a la derecha: Exportar → JSON, y copiá el texto.\n3. Pegalo abajo con Ctrl+V y tocá «Importar».\nTambién sirven enlaces de objetos o sus números, uno por línea."))
		steps:SetPoint("TOPLEFT", 12, -36); steps:SetPoint("RIGHT", -12, 0); steps:SetJustifyH("LEFT")
		w.box = UI.Edit(w, 536, 250, { multi = true })
		w.box:SetPoint("TOPLEFT", 12, -104)
		w.count = UI.Text(w, "GameFontDisableSmall")
		w.count:SetPoint("TOPLEFT", w.box, "BOTTOMLEFT", 2, -6)
		w.box.edit:HookScript("OnTextChanged", H.Debounce(0.3, function()
			local n = #H.Bis.ParseSims(w.box.edit:GetText())
			w.count:SetText(n > 0 and (L("Se encontraron %d objetos.")):format(n) or "")
		end))
		w.replace = true
		w.repChk = UI.Check(w, L("Reemplazar mi lista (si no, se suman a lo que ya tengo)"), function() return w.replace end, function(v) w.replace = v end)
		w.repChk:SetPoint("BOTTOMLEFT", 12, 12)
		w.go = UI.Button(w, L("Importar"), 110, 24, function()
			local ids = H.Bis.ParseSims(w.box.edit:GetText())
			if #ids == 0 then H.Print(L("No encontré objetos en el texto. Pegá el JSON exportado de WowSims.")) return end
			local function Do()
				local added, dup = H.Bis.Import(ids, "b", w.replace)
				H.Print(L("Lista BiS: %d objetos agregados%s."), added, dup > 0 and (L(" (%d ya estaban)")):format(dup) or "")
				w.box:SetText("")
				w:Hide()
				UI.RefreshCurrent()
			end
			if w.replace and #H.Bis.Mine() > 0 then
				UI.Confirm((L("¿Reemplazar tu lista BiS (%d objetos) por los %d del texto?")):format(#H.Bis.Mine(), #ids), Do)
			else Do() end
		end)
		w.go:SetPoint("BOTTOMRIGHT", -12, 10)
		impWin = w
	end
	impWin.repChk:Refresh()
	impWin:Show()
	impWin.box.edit:SetFocus()
end

local function InGroupSet()
	local s = {}
	if not IsInGroup() then return s end
	local raid = IsInRaid()
	for i = 1, raid and GetNumGroupMembers() or GetNumSubgroupMembers() do
		local n = H.UnitFullName(raid and ("raid" .. i) or ("party" .. i))
		if n then s[n] = true end
	end
	s[H.Me()] = true
	return s
end

-- Filtro por especialización (la principal de cada uno: la que eligió en su ficha o, si no
-- usa GuildHub, la que sale de sus talentos). También por rol.
local function ClassOf(n)
	local r = H.roster[n]
	local e = H.G().bis[n]
	return (r and r.class) or (e and e.class)
end

local function SpecInfo(n)
	local class = ClassOf(n)
	if not class then return nil end
	local main = H.SpecOf and H.SpecOf(n, class)
	if not main then return class, nil, nil end
	for _, s in ipairs(H.Data.SPECS[class] or {}) do
		if s.key == main then return class, s, s.role end
	end
	return class, nil, nil
end

local ROLE_ORDER = { "TANK", "HEALER", "MELEE", "RANGED" }
local ROLE_ICON = { TANK = "Interface\\Icons\\INV_Shield_06", HEALER = "Interface\\Icons\\Spell_Holy_FlashHeal",
	MELEE = "Interface\\Icons\\INV_Sword_04", RANGED = "Interface\\Icons\\INV_Weapon_Bow_02" }

-- Sólo las especializaciones que tiene alguien con lista, para que el menú sea corto.
function BU.SpecItems()
	local D = H.Data
	local out = { { value = false, text = L("Todas las especializaciones") } }
	for _, role in ipairs(ROLE_ORDER) do
		out[#out + 1] = { value = "R:" .. role, text = ("|T%s:14|t %s"):format(ROLE_ICON[role], (L("Rol: %s")):format(D.ROLE_NAME[role] or role)) }
	end
	local seen, specs = {}, {}
	for n, e in pairs(H.G().bis or {}) do
		if type(e) == "table" and not e.del and type(e.items) == "table" and #e.items > 0 then
			local class, s = SpecInfo(n)
			if class and s and not seen[class .. ":" .. s.key] then
				seen[class .. ":" .. s.key] = true
				local cname = D.CLASS_NAME and D.CLASS_NAME[class] or class
				local cr, cg, cb = H.ClassColor(class)
				specs[#specs + 1] = { value = class .. ":" .. s.key, sort = cname .. " " .. s.name,
					text = ("|T%s:14|t |cff%02x%02x%02x%s|r: %s"):format(s.icon, (cr or 1) * 255, (cg or 1) * 255, (cb or 1) * 255, cname, s.name) }
			end
		end
	end
	table.sort(specs, function(a, b) return a.sort < b.sort end)
	for _, s in ipairs(specs) do out[#out + 1] = s end
	return out
end

local function SpecMatch(n, filter)
	if not filter then return true end
	local class, s, role = SpecInfo(n)
	local r = filter:match("^R:(.+)$")
	if r then return role == r end
	return s ~= nil and (class .. ":" .. s.key) == filter
end

local function NameList(list, id, only, spec)
	local parts = {}
	for _, n in ipairs(list) do
		if (not only or only[n]) and SpecMatch(n, spec) then
			local r = H.roster[n]
			local e = H.G().bis[n]
			local class = (r and r.class) or (e and e.class)
			local s = class and H.ColorName(n, class) or H.Short(n)
			if H.Bis.Got(n, id) then s = "|cff888888" .. H.Short(n) .. "|r" end
			parts[#parts + 1] = s
		end
	end
	return parts
end

function BU.Refresh(p)
	p.kindBtn.text:SetText(p.kind == "u" and L("Como: |cff80c0ffMejora|r") or L("Como: |cff40ff40BiS|r"))
	p.raidChk:Refresh()
	p.specDrop:Refresh()
	local mine = H.Bis.Mine()
	p.mine:SetItems(mine)
	p.mineEmpty:SetShown(#mine == 0)
	p.count:SetText((L("%d de %d")):format(#mine, H.Bis.MAX))
	local q = H.Trim(p.search:GetText()):lower()
	local only = p.onlyRaid and InGroupSet() or nil
	local out = {}
	for _, t in ipairs(H.Bis.All()) do
		local b, u = NameList(t.b, t.id, only, p.spec), NameList(t.u, t.id, only, p.spec)
		local n = #b + #u
		if n > 0 then
			local match = q == ""
			if not match then
				local name = (t.n or (C_Item.GetItemNameByID and Plain(C_Item.GetItemNameByID(t.id))) or ""):lower()
				match = name:find(q, 1, true) ~= nil
				if not match then
					for _, who in ipairs(t.b) do if who:lower():find(q, 1, true) then match = true break end end
					for _, who in ipairs(t.u) do if who:lower():find(q, 1, true) then match = true break end end
				end
			end
			if match then
				local txt = {}
				if #b > 0 then txt[#txt + 1] = L("|cff40ff40BiS:|r ") .. table.concat(b, ", ") end
				if #u > 0 then txt[#txt + 1] = L("|cff80c0ffMejora:|r ") .. table.concat(u, ", ") end
				out[#out + 1] = { id = t.id, n = t.n, count = n, nb = #b, whoText = table.concat(txt, "   ") }
			end
		end
	end
	table.sort(out, function(a, b)
		if a.count ~= b.count then return a.count > b.count end
		if a.nb ~= b.nb then return a.nb > b.nb end
		return (a.n or "") < (b.n or "")
	end)
	p.guild:SetItems(out)
	p.guildEmpty:SetShown(#out == 0)
	local people = 0
	for n, e in pairs(H.G().bis or {}) do if type(e) == "table" and not e.del and type(e.items) == "table" and #e.items > 0 and SpecMatch(n, p.spec) then people = people + 1 end end
	p.gcount:SetText((L("%d objetos · %d listas")):format(#out, people))
end

-- nombres que llegan del servidor: redibujar
local soon = H.Debounce(0.6, function() if UI.IsPageShown("loot") then UI.RefreshCurrent() end end)
H:On("GET_ITEM_INFO_RECEIVED", function() if BU.visible then soon() end end)
