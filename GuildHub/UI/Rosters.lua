-- GuildHub :: Cores / rosters y organizador de banda
-- Vista inicial: lista de cores. Al elegir uno se abre su detalle (ficha + integrantes + composición).
local _, H = ...
local L = H.L
local UI = H.UI
local D = H.Data

local sel = { roster = nil, view = "list", mode = "plan", tab = "card" }
local ROLE_ORDER = { "TANK", "HEALER", "MELEE", "RANGED" }
local SIZES = { 10, 20, 25, 40 }

local function Rosters()
	local list = H.Live("rosters")
	table.sort(list, function(a, b) return (a.name or "") < (b.name or "") end)
	return list
end

local function Current()
	local r = sel.roster and H.G().rosters[sel.roster]
	if r and not r.del then return r end
end

local function CountMembers(r)
	local n = 0
	for _ in pairs(r.members or {}) do n = n + 1 end
	return n
end

-- Presentes en la banda/grupo actual: [name] = { class, group, online }
local function GroupNow()
	local out = {}
	if IsInRaid() then
		for i = 1, GetNumGroupMembers() do
			local name, _, sub, _, _, class, _, online = GetRaidRosterInfo(i)
			name = H.FullName(H.Plain(name))
			if name then out[name] = { class = H.Plain(class), group = H.Plain(sub), online = H.Plain(online) } end
		end
	elseif IsInGroup() then
		local me = H.Me()
		if me then out[me] = { class = select(2, UnitClass("player")), group = 1, online = true } end
		for i = 1, 4 do
			local u = "party" .. i
			if UnitExists(u) then
				local n = H.UnitFullName(u)
				if n then out[n] = { class = select(2, UnitClass(u)), group = 1, online = true } end
			end
		end
	end
	return out
end

local function MemberRole(name, m, class)
	if m and m.role then return m.role end
	return (H.RoleOf(name, class))
end

local function MainSpec(name)
	local p = H.G().profiles[name]
	return p and p.main or nil
end

local function SaveRoster(r)
	local copy = H.CopyTable(r)
	copy._key = nil
	H.Sync:Publish("rosters", r.id, copy)
end

-------------------------------------------------------------------------------
-- Ficha del core: descripción, horarios, botín, requisitos y reglas.
-------------------------------------------------------------------------------
local LOOT_SYSTEMS = {
	{ value = "", text = "Sin definir" },
	{ value = "sr", text = "Soft reserve" },
	{ value = "msos", text = "MS > OS (+1)" },
	{ value = "dkp", text = "DKP / puntos" },
	{ value = "council", text = "Loot council" },
	{ value = "gdkp", text = "GDKP / subasta" },
	{ value = "group", text = "Botín de grupo / por turnos" },
	{ value = "personal", text = "Botín personal" },
	{ value = "other", text = "Otro" },
}

local function LootItems()
	local out = {}
	for _, it in ipairs(LOOT_SYSTEMS) do out[#out + 1] = { value = it.value, text = L(it.text) } end
	return out
end

local function LootName(v)
	if not v or v == "" then return nil end
	for _, it in ipairs(LOOT_SYSTEMS) do if it.value == v then return L(it.text) end end
	return nil
end

local function SizeItems()
	local out = { { value = false, text = L("Sin definir") } }
	for _, n in ipairs(SIZES) do out[#out + 1] = { value = n, text = (L("%d jugadores")):format(n) } end
	return out
end

local function CardText(r)
	local c = r.card or {}
	local parts = {}
	local function Add(title, body)
		body = body and H.Trim(body)
		if body and body ~= "" then parts[#parts + 1] = ("|cffffd100%s|r\n%s"):format(title, body) end
	end
	Add(L("Descripción"), c.desc)
	Add(L("Días y horario"), c.days)
	local loot, note = LootName(c.loot), H.Trim(c.lootNote)
	if loot or note ~= "" then
		Add(L("Sistema de botín"), (loot and ("|cffffffff" .. loot .. "|r") or "") .. (note ~= "" and ((loot and " — " or "") .. note) or ""))
	end
	Add(L("Requisitos"), c.req)
	Add(L("Reglas"), c.rules)
	if #parts == 0 then return nil end
	return table.concat(parts, "\n\n")
end

-- Próximo evento del calendario asignado a este core.
local function NextEvent(r)
	if not r or not H.UpcomingEvents then return nil end
	for _, ev in ipairs(H.UpcomingEvents()) do
		if ev.core == r.id then return ev end
	end
end

-------------------------------------------------------------------------------
-- Ventana emergente: crear / editar core (nombre, tamaño y ficha)
-------------------------------------------------------------------------------
local coreEditor
local function OpenCoreEditor(r)
	if not H.CanEdit() then return end
	local w = coreEditor
	if not w then
		w = UI.Window("GuildHubCoreEditor", "", 560, 530)
		w:SetFrameStrata("DIALOG")
		w.icon:SetTexture("Interface\\Icons\\INV_Misc_Head_Dragon_01")
		local function Label(text, y, x)
			local t = UI.Text(w, "GameFontNormalSmall", text)
			t:SetPoint("TOPLEFT", x or 14, y)
			return t
		end
		Label(L("Nombre del core"), -40)
		Label(L("Cantidad de jugadores"), -40, 330)
		w.name = UI.Edit(w, 300, 22, { max = 40 }); w.name:SetPoint("TOPLEFT", 14, -56)
		w.size = UI.Dropdown(w, 216, SizeItems, function() return w.sizeValue or false end, function(v) w.sizeValue = v end)
		w.size:SetPoint("TOPLEFT", 330, -56)
		Label(L("Descripción"), -90)
		w.desc = UI.Edit(w, 532, 60, { multi = true, max = 400 }); w.desc:SetPoint("TOPLEFT", 14, -106)
		Label(L("Días y horario (ej.: miércoles y domingos 21:00 a 00:00)"), -174)
		w.days = UI.Edit(w, 532, 22, { max = 120 }); w.days:SetPoint("TOPLEFT", 14, -190)
		Label(L("Sistema de botín y aclaración"), -222)
		w.loot = UI.Dropdown(w, 200, LootItems, function() return w.lootValue or "" end, function(v) w.lootValue = v end)
		w.loot:SetPoint("TOPLEFT", 14, -238)
		w.lootNote = UI.Edit(w, 322, 22, { max = 120 }); w.lootNote:SetPoint("LEFT", w.loot, "RIGHT", 10, 0)
		Label(L("Requisitos (nivel de objeto, consumibles, encantamientos...)"), -270)
		w.req = UI.Edit(w, 532, 44, { multi = true, max = 300 }); w.req:SetPoint("TOPLEFT", 14, -286)
		Label(L("Reglas"), -338)
		w.rules = UI.Edit(w, 532, 120, { multi = true, max = 1500 }); w.rules:SetPoint("TOPLEFT", 14, -354)
		local function T(box, max)
			local s = H.Trim(box:GetText())
			return s ~= "" and s:sub(1, max) or nil
		end
		w.save = UI.Button(w, L("Guardar"), 110, 24, function()
			if not H.CanEdit() then w:Hide() return end
			local name = T(w.name, 40)
			if not name then H.Print(L("Escribí un nombre para el core.")) return end
			local card = {
				desc = T(w.desc, 400), days = T(w.days, 120),
				loot = (w.lootValue and w.lootValue ~= "") and w.lootValue or nil, lootNote = T(w.lootNote, 120),
				req = T(w.req, 300), rules = T(w.rules, 1500),
				by = H.Me(), at = H.Now(),
			}
			local cur = w.roster and H.G().rosters[w.roster]
			if cur and not cur.del then
				cur.name, cur.size, cur.card = name, w.sizeValue or nil, card
				SaveRoster(cur)
				H.Print(L("Core '%s' guardado."), name)
			else
				local id = H.NewID()
				H.Sync:Publish("rosters", id, { id = id, name = name, size = w.sizeValue or nil, members = {}, card = card })
				sel.roster, sel.view, sel.tab = id, "detail", "members"
				H.Print(L("Core '%s' creado. Agregá a los integrantes."), name)
			end
			w:Hide()
			UI.RefreshCurrent()
		end)
		w.save:SetPoint("BOTTOMRIGHT", -12, 10)
		local cancel = UI.Button(w, L("Cancelar"), 100, 24, function() w:Hide() end)
		cancel:SetPoint("RIGHT", w.save, "LEFT", -6, 0)
		coreEditor = w
	end
	local c = r and r.card or {}
	w.roster = r and r.id or nil
	w.title:SetText(r and (L("Editar core: %s")):format(r.name or "?") or L("Crear core"))
	w.name:SetText(r and r.name or "")
	w.sizeValue = r and r.size or 40
	w.desc:SetText(c.desc); w.days:SetText(c.days); w.lootNote:SetText(c.lootNote)
	w.req:SetText(c.req); w.rules:SetText(c.rules)
	w.lootValue = c.loot or ""
	w.size:Refresh(); w.loot:Refresh()
	w:Show()
	w:Raise()
	if not r then w.name.edit:SetFocus() end
end

-------------------------------------------------------------------------------
-- Composición (beneficios y cooldowns según clase y especialización)
-------------------------------------------------------------------------------
-- Cuántos jugadores de la clase lo aportan seguro (spec que lo tiene) y cuántos
-- podrían (no declararon especialización).
local function SpecCount(entries, class, specs)
	local yes, unk = 0, 0
	for _, e in ipairs(entries) do
		if e.class == class then
			if not specs then
				yes = yes + 1
			elseif not e.spec then
				unk = unk + 1
			else
				for _, s in ipairs(specs) do if s == e.spec then yes = yes + 1 break end end
			end
		end
	end
	return yes, unk
end

local function SpecNames(class, specs)
	local names = {}
	for _, k in ipairs(specs or {}) do
		local s = D.Spec(class, k)
		names[#names + 1] = s and s.name or k
	end
	return table.concat(names, "/")
end

local OK = "|TInterface\\RaidFrame\\ReadyCheck-Ready:14|t "
local NO = "|TInterface\\RaidFrame\\ReadyCheck-NotReady:14|t "
local MAYBE = "|TInterface\\RaidFrame\\ReadyCheck-Waiting:14|t "

-------------------------------------------------------------------------------
-- Reclutamiento: un mensaje general del gremio y uno por core con lo que le falta.
-- Los textos se guardan en esta PC (por gremio); cada envío es un clic.
-------------------------------------------------------------------------------
local Recruit = {}
H.Recruit = Recruit

local function RecruitDB()
	local gk = H.GuildKey() or "?"
	H.db.recruit = H.db.recruit or {}
	H.db.recruit[gk] = H.db.recruit[gk] or { cores = {} }
	return H.db.recruit[gk]
end

local function DesiredRoles(size)
	size = tonumber(size) or 25
	if size <= 10 then return 2, 3 elseif size <= 20 then return 2, 4 elseif size <= 25 then return 3, 6 end
	return 4, 10
end

-- Lo que le falta a un core: roles y clases que dan beneficios que nadie aporta.
local function CoreNeeds(r, entries)
	local roles = { TANK = 0, HEALER = 0, MELEE = 0, RANGED = 0 }
	for _, e in ipairs(entries) do roles[e.role] = (roles[e.role] or 0) + 1 end
	local size = r.size or 25
	local wantT, wantH = DesiredRoles(size)
	local need = {}
	local t, h = wantT - roles.TANK, wantH - roles.HEALER
	local d = (size - wantT - wantH) - roles.MELEE - roles.RANGED
	if t > 0 then need[#need + 1] = (t == 1 and L("1 tanque") or (L("%d tanques")):format(t)) end
	if h > 0 then need[#need + 1] = (h == 1 and L("1 sanador") or (L("%d sanadores")):format(h)) end
	if d > 0 then need[#need + 1] = (d == 1 and L("1 DPS") or (L("%d DPS")):format(d)) end
	local classes, seen = {}, {}
	for _, b in ipairs(D.BUFFS) do
		if b.class then
			local yes, unk = SpecCount(entries, b.class, b.specs)
			if yes == 0 and unk == 0 then
				local txt = D.CLASS_NAME[b.class] .. (b.specs and (" " .. SpecNames(b.class, b.specs)) or "")
				if not seen[txt] then seen[txt] = true; classes[#classes + 1] = txt end
			end
		end
	end
	return need, classes
end

local function GuildName() return H.Plain(GetGuildInfo("player")) or L("El gremio") end

local function CoreMessage(r, entries)
	local need, classes = CoreNeeds(r, entries)
	local c = r.card or {}
	local parts = { ("<%s> %s"):format(GuildName(), (L("recluta para %s"):format(r.name or "?"))) }
	if #need > 0 then parts[#parts + 1] = L("buscamos ") .. table.concat(need, ", ") end
	if #classes > 0 then parts[#parts + 1] = L("clases: ") .. table.concat(classes, ", ") end
	local days = H.Trim(c.days):gsub("\n", " ")
	if days ~= "" then parts[#parts + 1] = days end
	parts[#parts + 1] = L("¡susurrame!")
	return table.concat(parts, " · "), need, classes
end

local function GeneralMessage()
	local cores = {}
	for _, r in ipairs(H.Live("rosters")) do
		local days = H.Trim((r.card or {}).days):gsub("\n", " ")
		cores[#cores + 1] = (r.name or "?") .. (days ~= "" and (" (" .. days .. ")") or "")
	end
	return ("<%s> %s%s · %s"):format(GuildName(), L("recluta jugadores para sus bandas"),
		#cores > 0 and (": " .. table.concat(cores, ", ")) or "", L("¡susurrame para más información!"))
end

-- Canales públicos a los que estás unido: lista para el desplegable.
local function ChannelItems()
	local items = { { value = "GUILD", text = L("Gremio") } }
	for i = 1, 10 do
		local id, name = GetChannelName(i)
		name = H.Plain(name)
		if id and id > 0 and name then items[#items + 1] = { value = id, text = ("%d. %s"):format(id, name) } end
	end
	return items
end

function Recruit.Send(text, channel)
	text = H.Trim((text or ""):gsub("\n", " "))
	if text == "" then return end
	if #text > 255 then
		text = text:sub(1, 255)
		H.Print(L("El mensaje se cortó en 255 caracteres (el máximo del chat)."))
	end
	if channel == "GUILD" or not channel then H.SendChat(text, "GUILD")
	else H.SendChat(text, "CHANNEL", nil, channel) end
end

function Recruit.Show()
	sel.tab = "recruit"
	UI.ShowPage("rosters")
end

local function CompositionText(entries, size)
	local roles = { TANK = 0, HEALER = 0, MELEE = 0, RANGED = 0 }
	local classes = {}
	local total, unknownSpec = 0, 0
	for _, e in ipairs(entries) do
		total = total + 1
		roles[e.role] = (roles[e.role] or 0) + 1
		if e.class then classes[e.class] = (classes[e.class] or 0) + 1 end
		if not e.spec then unknownSpec = unknownSpec + 1 end
	end
	local lines = {}
	lines[#lines + 1] = size and (L("|cffffd100Total: %d/%d|r")):format(total, size) or (L("|cffffd100Total: %d|r")):format(total)
	lines[#lines + 1] = ("|T%s:14|t %d  |T%s:14|t %d  |T%s:14|t %d  |T%s:14|t %d"):format(
		D.ROLE_ICON.TANK, roles.TANK, D.ROLE_ICON.HEALER, roles.HEALER, D.ROLE_ICON.MELEE, roles.MELEE, D.ROLE_ICON.RANGED, roles.RANGED)
	local cl = {}
	for _, c in ipairs(D.CLASSES) do
		if classes[c] then cl[#cl + 1] = ("|c%s%s %d|r"):format(H.ClassHex(c), D.CLASS_NAME[c]:sub(1, 4), classes[c]) end
	end
	lines[#lines + 1] = table.concat(cl, "  ")
	if unknownSpec > 0 then
		lines[#lines + 1] = (L("|cffff9933%d sin spec declarada|r |cff888888(%s = puede que sí)|r")):format(unknownSpec, MAYBE)
	end
	lines[#lines + 1] = " "
	lines[#lines + 1] = L("|cffffd100Beneficios disponibles|r")
	for _, b in ipairs(D.BUFFS) do
		if b.class then
			local yes, unk = SpecCount(entries, b.class, b.specs)
			local who = D.CLASS_NAME[b.class] .. (b.specs and (" " .. SpecNames(b.class, b.specs)) or "")
			if yes > 0 then
				lines[#lines + 1] = OK .. b.label
			elseif unk > 0 then
				lines[#lines + 1] = MAYBE .. b.label .. (L(" |cff888888(si hay %s)|r")):format(who)
			else
				lines[#lines + 1] = NO .. b.label .. L(" |cff888888(falta ") .. who .. ")|r"
			end
		end
	end
	local extra = {}
	for c in pairs(classes) do
		for _, p in ipairs(D.CLASS_PROVIDES[c] or {}) do
			if type(p) == "table" then
				local yes, unk = SpecCount(entries, c, p.specs)
				if yes > 0 then extra[#extra + 1] = p.text elseif unk > 0 then extra[#extra + 1] = p.text .. " (?)" end
			else
				extra[#extra + 1] = p
			end
		end
	end
	table.sort(extra)
	if #extra > 0 then lines[#lines + 1] = "|cff888888" .. table.concat(extra, ", ") .. "|r" end
	lines[#lines + 1] = " "
	lines[#lines + 1] = L("|cffffd100Cooldowns de banda|r")
	local cds = {}
	for _, cd in ipairs(D.COOLDOWNS) do
		if not cd.selfOnly and classes[cd.class] then
			local yes, unk = SpecCount(entries, cd.class, cd.specs)
			local name = cd.name or cd.en
			if yes > 0 then
				cds[#cds + 1] = ("|T%s:14|t %s x%d%s"):format(cd.icon or "", name, yes, unk > 0 and (" |cff888888(+%d ?)|r"):format(unk) or "")
			elseif unk > 0 then
				cds[#cds + 1] = ("|T%s:14|t |cff888888%s x? (%s)|r"):format(cd.icon or "", name, SpecNames(cd.class, cd.specs))
			end
		end
	end
	lines[#lines + 1] = #cds > 0 and table.concat(cds, "\n") or "|cff888888—|r"
	return table.concat(lines, "\n")
end

-------------------------------------------------------------------------------
-- Desplegables de rol y grupo
-------------------------------------------------------------------------------
local function RoleItems(it)
	local auto = it and H.RoleOf(it.name, it.class) or "MELEE"
	local out = { { value = false, text = ("|T%s:14|t %s"):format(D.ROLE_ICON[auto], L("Automático")) } }
	for _, r in ipairs(ROLE_ORDER) do
		out[#out + 1] = { value = r, text = ("|T%s:14|t %s"):format(D.ROLE_ICON[r], D.ROLE_NAME[r]) }
	end
	return out
end

local GROUP_ITEMS
local function GroupItems()
	if not GROUP_ITEMS then
		GROUP_ITEMS = { { value = false, text = "—" } }
		for g = 1, 8 do GROUP_ITEMS[#GROUP_ITEMS + 1] = { value = g, text = (L("Grupo %d")):format(g) } end
	end
	return GROUP_ITEMS
end

local function SetMemberField(row, field, value)
	local it, r = row.item, Current()
	if not it or not r or not H.CanEdit() then return end
	local m = r.members[it.name] or {}
	m[field] = value or nil
	r.members[it.name] = m
	SaveRoster(r)
end

-------------------------------------------------------------------------------
-- Importación masiva por CSV: una fila por jugador, "Jugador[,Rol][,Grupo]".
-- Las columnas después del nombre se reconocen por su valor (rol o número de
-- grupo), así que el orden y las columnas extra (clase, notas...) no importan.
-------------------------------------------------------------------------------
local HEADER_WORDS = { nombre = true, name = true, jugador = true, player = true, personaje = true, character = true, pj = true }
local ROLE_WORDS = {
	tank = "TANK", tanque = "TANK", tanks = "TANK", tanques = "TANK", mt = "TANK", ot = "TANK", prot = "TANK",
	healer = "HEALER", heal = "HEALER", heals = "HEALER", healers = "HEALER", sanador = "HEALER", sanadora = "HEALER",
	sanadores = "HEALER", curador = "HEALER", curadora = "HEALER", hps = "HEALER",
	melee = "MELEE", mdps = "MELEE", cac = "MELEE", ["cuerpo a cuerpo"] = "MELEE",
	ranged = "RANGED", range = "RANGED", rdps = "RANGED", caster = "RANGED", distancia = "RANGED", ["a distancia"] = "RANGED",
}

local function SplitFields(line)
	local out = {}
	line = line:gsub("[;\t]", ",")
	for field in (line .. ","):gmatch("([^,]*),") do
		field = H.Trim(field):gsub('^"(.*)"$', "%1")
		out[#out + 1] = H.Trim(field)
	end
	return out
end

-- Nombre tal como lo conoce el gremio: exacto, sin distinguir mayúsculas, o
-- sólo el nombre de pila si hay un único miembro que empiece así.
local function ResolveName(raw)
	local name = H.FullName(raw)
	if not name then return nil end
	if H.roster[name] then return name, true end
	local low = name:lower()
	local prefix, hit, hits = low .. " ", nil, 0
	for n in pairs(H.roster) do
		local nl = n:lower()
		if nl == low then return n, true end
		if nl:sub(1, #prefix) == prefix then hit, hits = n, hits + 1 end
	end
	if hits == 1 then return hit, true end
	return name:sub(1, 1):upper() .. name:sub(2), false
end

local function ParseCSV(text)
	local rows, seen, outside = {}, {}, 0
	for line in ((text or "") .. "\n"):gmatch("([^\r\n]*)[\r\n]") do
		local fields = SplitFields(line)
		local raw = fields[1]
		if raw and raw ~= "" and not HEADER_WORDS[raw:lower()] and raw:find("%a") then
			local name, known = ResolveName(raw)
			if name and not seen[name] then
				seen[name] = true
				local row = { name = name, known = known }
				for i = 2, #fields do
					local v = fields[i]:lower()
					local g = tonumber(v:match("^%a*%s*(%d+)$") or "")
					if g and g >= 1 and g <= 8 and not row.g then row.g = g
					elseif ROLE_WORDS[v] and not row.role then row.role = ROLE_WORDS[v] end
				end
				if not known then outside = outside + 1 end
				rows[#rows + 1] = row
			end
		end
	end
	return rows, outside
end

local importWin
local function OpenImport()
	local r = Current()
	if not r or not H.CanEdit() then return end
	local w = importWin
	if not w then
		w = UI.Window("GuildHubCoreImport", "", 520, 440)
		w:SetFrameStrata("DIALOG")
		w.icon:SetTexture("Interface\\Icons\\INV_Misc_Note_01")
		local help = UI.Text(w, "GameFontDisableSmall",
			L("Un jugador por línea: |cffffffffJugador, Rol, Grupo|r. Rol y grupo son opcionales (rol: tank, healer, melee, ranged; grupo: 1 a 8). Sirve pegar columnas de una planilla separadas por coma, punto y coma o tabulación; la fila de títulos se ignora."))
		help:SetPoint("TOPLEFT", 12, -36); help:SetWidth(496)
		w.text = UI.Edit(w, 496, 250, { multi = true, max = 8000, onChange = function() w:Preview() end })
		w.text:SetPoint("TOPLEFT", 12, -90)
		w.replace = UI.Check(w, L("Reemplazar los integrantes actuales"), function() return w.rep end, function(v) w.rep = v; w:Preview() end,
			L("Si está marcado, quien no esté en la lista sale del core. Si no, sólo se agregan jugadores y se actualizan rol y grupo."))
		w.replace:SetPoint("TOPLEFT", 14, -350)
		w.parsed = UI.Text(w, "GameFontHighlightSmall")
		w.parsed:SetPoint("TOPLEFT", 14, -374); w.parsed:SetWidth(492)
		function w:Preview()
			local rows, outside = ParseCSV(self.text:GetText())
			local s = (L("%d jugadores reconocidos")):format(#rows)
			if outside > 0 then s = s .. (L(" · |cffff9933%d no están en el gremio|r")):format(outside) end
			self.parsed:SetText(s)
			self.go:SetEnabled(#rows > 0)
		end
		w.go = UI.Button(w, L("Importar"), 110, 24, function()
			local cur = Current()
			if not cur or cur.id ~= w.roster or not H.CanEdit() then w:Hide() return end
			local rows = ParseCSV(w.text:GetText())
			if #rows == 0 then return end
			local function Apply()
				local added, updated, removed = 0, 0, 0
				if w.rep then
					local keep = {}
					for _, row in ipairs(rows) do keep[row.name] = true end
					for name in pairs(cur.members) do
						if not keep[name] then cur.members[name] = nil; removed = removed + 1 end
					end
				end
				for _, row in ipairs(rows) do
					local m = cur.members[row.name]
					if m then updated = updated + 1 else m = {}; added = added + 1 end
					if row.role then m.role = row.role end
					if row.g then m.g = row.g end
					cur.members[row.name] = m
				end
				SaveRoster(cur)
				H.Print(L("Core '%s': %d agregados, %d actualizados, %d quitados."), cur.name or "?", added, updated, removed)
				w:Hide()
				UI.RefreshCurrent()
			end
			if w.rep then
				UI.Confirm((L("¿Reemplazar los integrantes del core '%s' por los %d de la lista?")):format(cur.name or "?", #rows), Apply)
			else
				Apply()
			end
		end)
		w.go:SetPoint("BOTTOMRIGHT", -12, 10)
		local cancel = UI.Button(w, L("Cancelar"), 100, 24, function() w:Hide() end)
		cancel:SetPoint("RIGHT", w.go, "LEFT", -6, 0)
		importWin = w
	end
	w.roster = r.id
	w.rep = false
	w.title:SetText((L("Importar integrantes: %s")):format(r.name or "?"))
	w.text:SetText("")
	w.replace:Refresh()
	w:Preview()
	w:Show()
	w:Raise()
	w.text.edit:SetFocus()
end

-------------------------------------------------------------------------------
-- Página
-------------------------------------------------------------------------------
local function OpenDetail(id)
	sel.roster, sel.view = id, "detail"
	UI.RefreshCurrent()
end

local function BuildList(f)
	local lv = CreateFrame("Frame", nil, f)
	lv:SetPoint("TOPLEFT", 0, -30); lv:SetPoint("BOTTOMRIGHT")
	f.listView = lv

	f.createBtn = UI.Button(f, L("+ Crear core"), 130, 22, function() OpenCoreEditor(nil) end,
		L("Nombre, cantidad de jugadores, horarios, sistema de botín y reglas."))
	f.createBtn:SetPoint("TOPRIGHT", 0, -2)

	local panel = UI.Panel(lv)
	panel:SetAllPoints()
	f.coreList = UI.List(panel, 66, function(row)
		row.bar = row:CreateTexture(nil, "ARTWORK")
		row.bar:SetSize(3, 54); row.bar:SetPoint("LEFT", 4, 0)
		row.bar:SetColorTexture(UI.ACCENT[1], UI.ACCENT[2], UI.ACCENT[3], 1)
		row.name = UI.Text(row, "GameFontNormalLarge")
		row.name:SetPoint("TOPLEFT", 16, -8); row.name:SetWidth(420); row.name:SetWordWrap(false)
		row.info = UI.Text(row, "GameFontHighlightSmall")
		row.info:SetPoint("TOPLEFT", row.name, "BOTTOMLEFT", 0, -4); row.info:SetPoint("RIGHT", -230, 0); row.info:SetWordWrap(false)
		row.next = UI.Text(row, "GameFontDisableSmall")
		row.next:SetPoint("TOPLEFT", row.info, "BOTTOMLEFT", 0, -3); row.next:SetPoint("RIGHT", -230, 0); row.next:SetWordWrap(false)
		row.count = UI.Text(row, "GameFontNormalLarge", nil, "RIGHT")
		row.count:SetPoint("TOPRIGHT", -16, -8)
		row.roles = UI.Text(row, "GameFontHighlightSmall", nil, "RIGHT")
		row.roles:SetPoint("TOPRIGHT", row.count, "BOTTOMRIGHT", 0, -6)
		local sep = row:CreateTexture(nil, "BORDER")
		sep:SetPoint("BOTTOMLEFT", 8, 0); sep:SetPoint("BOTTOMRIGHT", -8, 0); sep:SetHeight(1)
		sep:SetColorTexture(1, 1, 1, 0.06)
		row:SetScript("OnClick", function(self) if self.item then OpenDetail(self.item.id) end end)
	end, function(row, r)
		local n = CountMembers(r)
		local active = H.activeCore == r.id and L("  |TInterface\\FriendsFrame\\StatusIcon-Online:12|t |cff40ff40registro activo|r") or ""
		row.name:SetText((r.name or "?") .. active)
		local c = r.card or {}
		local bits = {}
		local loot = LootName(c.loot)
		if loot then bits[#bits + 1] = (L("Botín: %s")):format(loot) end
		if c.days and c.days ~= "" then bits[#bits + 1] = c.days end
		row.info:SetText(#bits > 0 and table.concat(bits, "  ·  ") or L("|cff888888Sin ficha cargada|r"))
		local ev = NextEvent(r)
		row.next:SetText(ev and (L("Próximo: %s %s · %s")):format(H.DayName(ev.when), date("%d/%m %H:%M", ev.when), ev.title or "?") or "")
		row.count:SetText(r.size and ("%d/%d"):format(n, r.size) or tostring(n))
		local roles = { TANK = 0, HEALER = 0, MELEE = 0, RANGED = 0 }
		for name, m in pairs(r.members or {}) do
			local ro = H.roster[name]
			local role = MemberRole(name, m, ro and ro.class)
			roles[role] = (roles[role] or 0) + 1
		end
		row.roles:SetText(("|T%s:14|t %d  |T%s:14|t %d  |T%s:14|t %d  |T%s:14|t %d"):format(
			D.ROLE_ICON.TANK, roles.TANK, D.ROLE_ICON.HEALER, roles.HEALER, D.ROLE_ICON.MELEE, roles.MELEE, D.ROLE_ICON.RANGED, roles.RANGED))
	end)
	f.coreList:SetPoint("TOPLEFT", 4, -4); f.coreList:SetPoint("BOTTOMRIGHT", -4, 4)
	f.noCores = UI.Text(panel, "GameFontDisable", "", "CENTER")
	f.noCores:SetPoint("CENTER")
end

local function BuildDetail(f)
	local dv = CreateFrame("Frame", nil, f)
	dv:SetPoint("TOPLEFT", 0, -30); dv:SetPoint("BOTTOMRIGHT")
	f.detailView = dv

	-- barra superior: volver, título y acciones
	f.backBtn = UI.Button(dv, L("‹ Cores"), 80, 22, function() sel.view = "list"; UI.RefreshCurrent() end)
	f.backBtn:SetPoint("TOPLEFT", 0, 0)
	f.coreTitle = UI.Text(dv, "GameFontNormalLarge")
	f.coreTitle:SetPoint("LEFT", f.backBtn, "RIGHT", 12, 0)
	f.delBtn = UI.Button(dv, L("Borrar core"), 100, 22, function()
		local r = Current(); if not r then return end
		UI.Confirm((L("¿Borrar el core '%s'?")):format(r.name or "?"), function()
			H.Sync:Delete("rosters", r.id); sel.roster, sel.view = nil, "list"
		end)
	end)
	f.delBtn:SetPoint("TOPRIGHT", 0, 0)
	f.activeBtn = UI.Button(dv, L("Usar en registro"), 130, 22, function()
		local r = Current(); if not r then return end
		H.activeCore = (H.activeCore ~= r.id) and r.id or nil
		H.Print(H.activeCore and (L("Los encuentros se registrarán para el core '%s'.")):format(r.name) or L("Detección automática del core."))
		UI.RefreshCurrent()
	end, L("Los encuentros que se registren desde ahora quedan asociados a este core (si no, se detecta solo por coincidencia de jugadores)."))
	f.activeBtn:SetPoint("RIGHT", f.delBtn, "LEFT", -6, 0)
	f.editBtn = UI.Button(dv, L("Editar core"), 110, 22, function() OpenCoreEditor(Current()) end,
		L("Nombre, cantidad de jugadores, horarios, sistema de botín y reglas."))
	f.editBtn:SetPoint("RIGHT", f.activeBtn, "LEFT", -6, 0)

	-- panel central
	local mid = UI.Panel(dv)
	mid:SetPoint("TOPLEFT", 0, -30); mid:SetPoint("BOTTOMLEFT", 0, 0); mid:SetWidth(620)

	local function Tab(key, text, x)
		local b = UI.Button(mid, text, 110, 22, function() sel.tab = key; UI.RefreshCurrent() end)
		b:SetPoint("TOPLEFT", x, -8)
		b.key = key
		return b
	end
	f.tabs = { Tab("card", L("Ficha"), 8), Tab("members", L("Integrantes"), 122), Tab("assign", L("Asignaciones"), 236), Tab("recruit", L("Reclutar"), 350) }
	f.sizeText = UI.Text(mid, "GameFontHighlight", nil, "RIGHT")
	f.sizeText:SetPoint("TOPRIGHT", -12, -12)

	-- pestaña ficha
	local cp = CreateFrame("Frame", nil, mid)
	cp:SetPoint("TOPLEFT", 0, -36); cp:SetPoint("BOTTOMRIGHT", 0, 0)
	f.cardPane = cp
	f.nextEv = UI.Button(cp, "", 360, 22, function(self) if self.ev and H.OpenEvent then H.OpenEvent(self.ev) end end,
		L("Abre el evento en el calendario (inscripción, raid planner y soft reserve)."))
	f.nextEv:SetPoint("TOPLEFT", 8, -4)
	local line = cp:CreateTexture(nil, "BORDER")
	line:SetPoint("TOPLEFT", 8, -32); line:SetPoint("TOPRIGHT", -8, -32); line:SetHeight(1)
	line:SetColorTexture(1, 1, 1, 0.08)
	f.cardText = UI.ScrollText(cp, "GameFontHighlight")
	f.cardText:SetPoint("TOPLEFT", 12, -42); f.cardText:SetPoint("BOTTOMRIGHT", -12, 28)
	f.cardMeta = UI.Text(cp, "GameFontDisableSmall")
	f.cardMeta:SetPoint("BOTTOMLEFT", 12, 10); f.cardMeta:SetPoint("RIGHT", -12, 0)

	-- pestaña reclutar (general del gremio o del core elegido)
	local rp = CreateFrame("Frame", nil, mid)
	rp:SetPoint("TOPLEFT", 0, -36); rp:SetPoint("BOTTOMRIGHT", 0, 0)
	f.recruitPane = rp
	f.rWhich = UI.Dropdown(rp, 200, function()
		return { { value = "core", text = L("Mensaje de este core") }, { value = "general", text = L("Mensaje general del gremio") } }
	end, function() return sel.rWhich or "core" end, function(v) sel.rWhich = v; sel.rSig = nil; UI.RefreshCurrent() end)
	f.rWhich:SetPoint("TOPLEFT", 8, -4)
	f.rNeeds = UI.Text(rp, "GameFontHighlightSmall"); f.rNeeds:SetPoint("TOPLEFT", 12, -34); f.rNeeds:SetPoint("RIGHT", -12, 0); f.rNeeds:SetJustifyH("LEFT")
	f.rText = UI.Edit(rp, 596, 120, { multi = true, max = 255, onChange = function(t)
		local db = RecruitDB()
		if (sel.rWhich or "core") == "general" then db.general = t else db.cores[sel.roster or "?"] = t end
		if f.rLen then f.rLen:SetText(("%d/255"):format(#t)) end
	end })
	f.rText:SetPoint("TOPLEFT", 10, -86)
	f.rLen = UI.Text(rp, "GameFontDisableSmall", nil, "RIGHT"); f.rLen:SetPoint("TOPRIGHT", f.rText, "BOTTOMRIGHT", 0, -2)
	f.rRegen = UI.Button(rp, L("Volver a generar"), 130, 22, function()
		local db = RecruitDB()
		if (sel.rWhich or "core") == "general" then db.general = nil else db.cores[sel.roster or "?"] = nil end
		sel.rSig = nil
		UI.RefreshCurrent()
	end, L("Reemplaza el texto por el armado automático con lo que le falta al core."))
	f.rRegen:SetPoint("TOPLEFT", f.rText, "BOTTOMLEFT", 0, -18)
	local cl = UI.Text(rp, "GameFontNormalSmall", L("Enviar a:")); cl:SetPoint("LEFT", f.rRegen, "RIGHT", 16, 0)
	f.rChan = UI.Dropdown(rp, 170, ChannelItems, function() return sel.rChan or "GUILD" end, function(v) sel.rChan = v; UI.RefreshCurrent() end)
	f.rChan:SetPoint("LEFT", cl, "RIGHT", 6, 0)
	f.rSend = UI.Button(rp, L("Enviar"), 90, 22, function() Recruit.Send(f.rText:GetText(), sel.rChan or "GUILD") end,
		L("Envía el mensaje una vez al canal elegido. El juego pide un clic por cada mensaje a un canal público: no se repite solo."))
	f.rSend:SetPoint("LEFT", f.rChan, "RIGHT", 6, 0)
	f.rHelp = UI.Text(rp, "GameFontDisableSmall",
		L("El texto se arma con la composición planificada del core (roles que faltan según su tamaño y clases que dan beneficios que nadie aporta) y los días de la ficha. Podés editarlo: queda guardado en esta PC."))
	f.rHelp:SetPoint("TOPLEFT", f.rRegen, "BOTTOMLEFT", 2, -14); f.rHelp:SetPoint("RIGHT", -12, 0); f.rHelp:SetJustifyH("LEFT")

	-- pestaña asignaciones (plan por jefe: tareas, cooldowns por tiempo e interrupciones)
	local ap = CreateFrame("Frame", nil, mid)
	ap:SetPoint("TOPLEFT", 0, -36); ap:SetPoint("BOTTOMRIGHT", 0, 0)
	f.assignPane = ap
	local function BossItems()
		local items, seen = {}, {}
		local r = Current()
		local plans = r and r.plans or {}
		-- 1) lista fija de jefes de cada banda, en orden y con sus nombres (estén o no registrados)
		local BM = H.BossMap
		local known = {}   -- bandas de la lista fija (en los dos idiomas)
		-- planes viejos guardados con la clave del encuentro: se siguen usando para ese jefe
		local legacy = {}
		for key, p in pairs(plans) do
			local mk = BM and BM.MapFor(p.name or "")
			if mk and key:sub(1, 2) ~= "b:" and not plans["b:" .. mk] then legacy[mk] = key end
		end
		for _, z in ipairs(BM and BM.BOSSES or {}) do
			known[z.raid] = true; known[L(z.raid)] = true
			items[#items + 1] = { header = true, text = L(z.raid), value = "#" .. z.raid }
			for _, b in ipairs(z.list) do
				local key = legacy[b[1]] or ("b:" .. b[1])
				seen[key] = true
				local name = L(b[2])
				local has = plans[key]
				items[#items + 1] = { value = key, indent = true, text = (has and "|cff40ff40" or "") .. name .. (has and "|r" or ""), boss = name }
			end
		end
		known["Hyjal Summit"], known["Onyxia's Lair"] = true, true
		-- 2) otros jefes registrados en bandas que no están en la lista fija
		for _, z in ipairs(H.RaidTree and H.RaidTree() or {}) do
			-- en las bandas de la lista fija, lo registrado que no es un jefe de la lista
			-- (p. ej. eventos de la banda) no se ofrece; si ya tenía un plan, queda en «Otros»
			if not known[z.name] then
				items[#items + 1] = { header = true, text = z.name, value = "#" .. z.name }
				for _, b in ipairs(z.list) do
					local key = H.Assign.PlanKey(b.enc, b.name)
					seen[key] = true
					local has = plans[key]
					items[#items + 1] = { value = key, indent = true, text = (has and "|cff40ff40" or "") .. b.name .. (has and "|r" or ""), boss = b.name }
				end
			end
		end
		local extra = {}
		for key, p in pairs(r and r.plans or {}) do
			if not seen[key] then extra[#extra + 1] = { value = key, indent = true, text = "|cff40ff40" .. (p.name or key) .. "|r", boss = p.name } end
		end
		if #extra > 0 then
			items[#items + 1] = { header = true, text = L("Otros"), value = "#otros" }
			for _, it in ipairs(extra) do items[#items + 1] = it end
		end
		if #items == 0 then items[1] = { value = false, text = L("Sin jefes registrados: agregá uno con su nombre") } end
		return items
	end
	f.aBoss = UI.Dropdown(ap, 240, BossItems, function() return sel.plan or false end, function(v)
		sel.plan = v
		for _, it in ipairs(BossItems()) do if it.value == v then sel.planName = it.boss end end
		f.aLoaded = nil
		UI.RefreshCurrent()
	end)
	f.aBoss:SetPoint("TOPLEFT", 8, -4)
	f.aNew = UI.Edit(ap, 150, 22, { max = 60, onEnter = function(t)
		t = H.Trim(t)
		if t == "" then return end
		sel.plan, sel.planName = H.Assign.PlanKey(nil, t), t
		f.aLoaded = nil; f.aNew:SetText("")
		UI.RefreshCurrent()
	end })
	f.aNew:SetPoint("LEFT", f.aBoss, "RIGHT", 8, 0)
	UI.Tooltip(f.aNew, L("Otro jefe"), L("Escribí el nombre exacto del jefe (como aparece en el juego) y Enter, para planear uno que todavía no se registró."))
	local y = -34
	local l1 = UI.Text(ap, "GameFontNormalSmall", L("Tareas — una por línea:  |cffffffffTanque principal: Juan|r  ·  |cffffffffSanar G1 y G2: Ana|r  ·  |cffffffffDespelar: todos|r"))
	l1:SetPoint("TOPLEFT", 10, y)
	f.aRows = UI.Edit(ap, 600, 120, { multi = true, max = 2000 })
	f.aRows:SetPoint("TOPLEFT", 8, y - 16)
	y = y - 144
	local l2 = UI.Text(ap, "GameFontNormalSmall", L("Cooldowns por tiempo desde el pull:  |cffffffff0:45 Inervar: Druida > Sacerdote|r  ·  |cffffffff1:30 Muro de escudo: Tanque|r"))
	l2:SetPoint("TOPLEFT", 10, y)
	f.aCds = UI.Edit(ap, 600, 110, { multi = true, max = 2000 })
	f.aCds:SetPoint("TOPLEFT", 8, y - 16)
	y = y - 134
	local l3 = UI.Text(ap, "GameFontNormalSmall", L("Orden de interrupciones (separados por coma) y a qué:"))
	l3:SetPoint("TOPLEFT", 10, y)
	f.aKicks = UI.Edit(ap, 380, 22, { max = 300 })
	f.aKicks:SetPoint("TOPLEFT", 8, y - 16)
	f.aKt = UI.Edit(ap, 210, 22, { max = 60 })
	f.aKt:SetPoint("LEFT", f.aKicks, "RIGHT", 10, 0)
	y = y - 48
	f.aSave = UI.Button(ap, L("Guardar plan"), 110, 24, function()
		local r = Current()
		if not r or not sel.plan or not H.CanEdit() then return end
		local cds, bad = H.Assign.TextToCds(f.aCds:GetText())
		local plan = { name = sel.planName or sel.plan, rows = H.Assign.TextToRows(f.aRows:GetText()), cds = cds,
			kicks = H.Assign.TextToKicks(f.aKicks:GetText()), kt = H.Trim(f.aKt:GetText()) }
		r.plans = r.plans or {}
		local old = r.plans[sel.plan]
		plan.map = old and old.map
		if #plan.rows == 0 and #plan.cds == 0 and #plan.kicks == 0 and not plan.map then r.plans[sel.plan] = nil else r.plans[sel.plan] = plan end
		SaveRoster(r)
		f.aLoaded = nil
		H.Print(L("Plan guardado y compartido con el core."))
		if bad > 0 then H.Print(L("%d líneas de cooldowns no se entendieron: usá «m:ss Hechizo: Jugador»."), bad) end
	end)
	f.aSave:SetPoint("TOPLEFT", 8, y)
	f.aTest = UI.Button(ap, L("Probar"), 80, 24, function()
		local r = Current()
		local p = r and r.plans and sel.plan and r.plans[sel.plan]
		if not p then H.Print(L("Guardá el plan primero.")) return end
		H.Assign.StartFight(p, p.name, true)
		C_Timer.After(math.max(20, ((p.cds and p.cds[#p.cds] and p.cds[#p.cds].at) or 0) + 5), function() H.Assign.StopFight() end)
	end, L("Muestra la ventana de la pelea como si empezara el jefe ahora (cuenta los cooldowns desde ya)."))
	f.aTest:SetPoint("LEFT", f.aSave, "RIGHT", 6, 0)
	f.aSay = UI.Button(ap, L("Anunciar en banda"), 140, 24, function()
		local r = Current()
		local p = r and r.plans and sel.plan and r.plans[sel.plan]
		if p then H.Assign.Announce(p, p.name) end
	end)
	f.aSay:SetPoint("LEFT", f.aTest, "RIGHT", 6, 0)
	f.aMap = UI.Button(ap, L("Mapa"), 70, 24, function()
		local r = Current()
		if not r or not sel.plan then return end
		local key = sel.plan
		local p = r.plans and r.plans[key]
		H.BossMap.Show(p, (p and p.name) or sel.planName or key, H.CanEdit(), function(map)
			local cur = Current()
			if not cur then return end
			cur.plans = cur.plans or {}
			local pl = cur.plans[key] or { name = sel.planName or key, rows = {}, cds = {}, kicks = {} }
			pl.map = (#map.m > 0 or map.id or map.img) and map or nil
			cur.plans[key] = pl
			SaveRoster(cur)
			H.Print(L("Mapa guardado y compartido con el core."))
		end)
	end, L("Dibujo de posiciones para este jefe: marcas, grupos, tanques y sanadores sobre el mapa de la zona."))
	f.aMap:SetPoint("LEFT", f.aSay, "RIGHT", 6, 0)
	f.aShow = UI.Check(ap, L("Mostrarme mis tareas en la pelea"), function() return H.db.fightPlan ~= false end, function(v) H.db.fightPlan = v and true or false end)
	f.aShow:SetPoint("TOPLEFT", f.aSave, "BOTTOMLEFT", 0, -6)
	f.aHelp = UI.Text(ap, "GameFontDisableSmall",
		L("En la pelea, cada integrante ve sólo lo suyo (por su nombre, «G2» para su grupo o «todos») y recibe un aviso grande con sonido cuando le toca un cooldown. El turno de interrupciones avanza solo si el juego deja ver quién interrumpió; si no, queda como orden fijo."))
	f.aHelp:SetPoint("TOPLEFT", 10, y - 58); f.aHelp:SetWidth(600); f.aHelp:SetJustifyH("LEFT")

	-- pestaña integrantes
	local mp = CreateFrame("Frame", nil, mid)
	mp:SetPoint("TOPLEFT", 0, -36); mp:SetPoint("BOTTOMRIGHT", 0, 0)
	f.membersPane = mp

	local hdrs = { { L("Jugador"), 10 }, { L("Rol"), 166 }, { L("Grupo"), 302 }, { L("Spec principal"), 400 }, { L("Estado"), 512 } }
	for _, h in ipairs(hdrs) do local t = UI.Text(mp, "GameFontNormalSmall", h[1]); t:SetPoint("TOPLEFT", h[2], -4) end

	f.mlist = UI.List(mp, 26, function(row)
		row.name = UI.Text(row, "GameFontHighlightSmall"); row.name:SetPoint("LEFT", 6, 0); row.name:SetWidth(150); row.name:SetWordWrap(false)
		row.roleD = UI.Dropdown(row, 128, function() return RoleItems(row.item) end,
			function() return row.item and row.item.m and row.item.m.role or false end,
			function(v) SetMemberField(row, "role", v) end)
		row.roleD:SetPoint("LEFT", 160, 0)
		row.groupD = UI.Dropdown(row, 88, GroupItems,
			function() return row.item and row.item.m and row.item.m.g or false end,
			function(v) SetMemberField(row, "g", v) end)
		row.groupD:SetPoint("LEFT", 296, 0)
		row.spec = UI.Text(row, "GameFontHighlightSmall"); row.spec:SetPoint("LEFT", 396, 0); row.spec:SetWidth(112); row.spec:SetWordWrap(false)
		row.status = UI.Text(row, "GameFontHighlightSmall"); row.status:SetPoint("LEFT", 508, 0); row.status:SetPoint("RIGHT", -24, 0); row.status:SetWordWrap(false)
		row.del = UI.IconButton(row, "Interface\\Buttons\\UI-StopButton", 14, function(self)
			local it = self:GetParent().item; local r = Current()
			if not it or not r or not H.CanEdit() then return end
			r.members[it.name] = nil
			SaveRoster(r)
		end, L("Quitar del core"))
		row.del:SetPoint("RIGHT", -4, 0)
		row:SetScript("OnEnter", function(self)
			local it = self.item
			if not it then return end
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetText(H.ColorName(it.name, it.class))
			local aw = H.Away.At(it.name, H.Now())
			if aw then GameTooltip:AddLine((L("Ausente hasta el %s%s")):format(date("%d/%m", aw.to), aw.why and (": " .. aw.why) or ""), 1, 0.5, 0.5, true) end
			if #H.Locks.Of(it.name) == 0 then GameTooltip:AddLine(L("Sin bloqueos de banda esta semana (o no usa la versión nueva del addon)."), 0.6, 0.6, 0.6, true) end
			H.Locks.AddToTooltip(GameTooltip, it.name)
			GameTooltip:Show()
		end)
		row:SetScript("OnLeave", function() GameTooltip:Hide() end)
	end, function(row, it)
		local editor = H.CanEdit()
		row.name:SetText(H.ColorName(it.name, it.class))
		row.roleD:Refresh(); row.groupD:Refresh()
		row.roleD:SetEnabled(editor); row.groupD:SetEnabled(editor)
		local s = it.spec and D.Spec(it.class, it.spec)
		row.spec:SetText(s and ("|T%s:12|t %s"):format(s.icon, s.name) or L("|cffff9933sin declarar|r"))
		row.status:SetText(it.statusText)
		row.del:SetShown(editor)
	end)
	f.mlist:SetPoint("TOPLEFT", 4, -20); f.mlist:SetPoint("BOTTOMRIGHT", -4, 66)

	local function AddByName(t)
		local r = Current(); if not r then return end
		local name = H.FullName(H.Trim(t))
		if name then r.members[name] = r.members[name] or {}; SaveRoster(r); f.addName:SetText("") end
	end
	f.addName = UI.Edit(mp, 170, 22, { max = 48, onEnter = AddByName })
	f.addName:SetPoint("BOTTOMLEFT", 8, 36)
	f.addBtn = UI.Button(mp, L("Agregar"), 70, 22, function() AddByName(f.addName:GetText()) end)
	f.addBtn:SetPoint("LEFT", f.addName, "RIGHT", 6, 0)
	f.addGroup = UI.Button(mp, L("Agregar grupo actual"), 150, 22, function()
		local r = Current(); if not r then return end
		local n = 0
		for name, info in pairs(GroupNow()) do
			if not r.members[name] then r.members[name] = { g = info.group }; n = n + 1 end
		end
		SaveRoster(r)
		H.Print(L("%d jugadores agregados al core."), n)
	end)
	f.addGroup:SetPoint("LEFT", f.addBtn, "RIGHT", 6, 0)
	f.importBtn = UI.Button(mp, L("Importar CSV"), 110, 22, OpenImport,
		L("Agrega muchos jugadores de una vez pegando una lista o columnas de una planilla (jugador, rol, grupo)."))
	f.importBtn:SetPoint("LEFT", f.addGroup, "RIGHT", 6, 0)

	f.invBtn = UI.Button(mp, L("Invitar faltantes conectados"), 190, 24, function()
		local r = Current(); if not r then return end
		local present = GroupNow()
		local names = {}
		for name in pairs(r.members) do
			if not present[name] and H.roster[name] and H.roster[name].online and name ~= H.Me() then names[#names + 1] = name end
		end
		if #names == 0 then H.Print(L("No hay faltantes conectados.")) return end
		H.InviteList(names)
	end)
	f.invBtn:SetPoint("BOTTOMLEFT", 8, 6)
	f.groupsBtn = UI.Button(mp, L("Aplicar grupos"), 120, 24, function()
		local r = Current(); if not r then return end
		if not IsInRaid() then H.Print(L("Necesitás estar en banda.")) return end
		if InCombatLockdown() then H.Print(L("No se puede en combate.")) return end
		if not (UnitIsGroupLeader("player") or UnitIsGroupAssistant("player")) then H.Print(L("Necesitás ser líder o asistente.")) return end
		if not SetRaidSubgroup then H.Print(L("El cliente no permite mover jugadores de grupo.")) return end
		local moved = 0
		for i = 1, GetNumGroupMembers() do
			local name, _, sub = GetRaidRosterInfo(i)
			name = H.FullName(H.Plain(name))
			local m = name and r.members[name]
			if m and m.g and m.g ~= H.Plain(sub) then
				local ok = pcall(SetRaidSubgroup, i, m.g)
				if ok then moved = moved + 1 end
			end
		end
		H.Print(L("Movimientos enviados: %d (si el grupo destino está lleno, el servidor lo rechaza)."), moved)
	end, L("Mueve a cada jugador al grupo asignado en el core."))
	f.groupsBtn:SetPoint("LEFT", f.invBtn, "RIGHT", 6, 0)
	f.whisperBtn = UI.Button(mp, L("Avisar por susurro"), 130, 24, function()
		local r = Current(); if not r then return end
		local present = GroupNow()
		local n = 0
		for name in pairs(r.members) do
			if not present[name] and H.roster[name] and H.roster[name].online and name ~= H.Me() then
				n = n + 1
				local target = name
				C_Timer.After(n * 0.4, function()
					H.SendChat((L("[GuildHub] La banda del core '%s' está armándose. ¡Te esperamos!")):format(r.name or ""), "WHISPER", nil, target)
				end)
			end
		end
		H.Print(L("Avisando a %d jugadores."), n)
	end, L("Envía un susurro a cada faltante conectado (sólo cuando hacés clic)."))
	f.whisperBtn:SetPoint("LEFT", f.groupsBtn, "RIGHT", 6, 0)

	-- composición
	local right = UI.Panel(dv)
	right:SetPoint("TOPLEFT", mid, "TOPRIGHT", 8, 0); right:SetPoint("BOTTOMRIGHT", 0, 0)
	local modeD = UI.Dropdown(right, 210, function()
		return { { value = "plan", text = L("Composición planificada") }, { value = "now", text = L("Composición actual (banda)") } }
	end, function() return sel.mode end, function(v) sel.mode = v; UI.RefreshCurrent() end)
	modeD:SetPoint("TOPLEFT", 8, -8)
	f.compText = UI.ScrollText(right, "GameFontHighlightSmall")
	f.compText:SetPoint("TOPLEFT", 10, -40); f.compText:SetPoint("BOTTOMRIGHT", -10, 70)
	f.missing = UI.Text(right, "GameFontHighlightSmall")
	f.missing:SetPoint("BOTTOMLEFT", 10, 10); f.missing:SetPoint("RIGHT", -10, 0)
	f.items = {}
end

local function Build(f)
	local hdr = UI.Header(f, L("Cores y organizador de banda"))
	hdr:SetPoint("TOPLEFT", 4, -4)
	BuildList(f)
	BuildDetail(f)
end

local function RefreshList(f, editor)
	local list = Rosters()
	f.coreList:SetItems(list)
	f.noCores:SetShown(#list == 0)
	f.noCores:SetText(editor and L("Todavía no hay cores. Creá uno con «+ Crear core».") or L("Todavía no hay cores."))
end

local function RefreshDetail(f, r, editor)
	f.coreTitle:SetText((r.name or "?") .. (H.activeCore == r.id and L("  |TInterface\\FriendsFrame\\StatusIcon-Online:12|t |cff40ff40registro activo|r") or ""))
	f.editBtn:SetShown(editor); f.delBtn:SetShown(editor)
	f.activeBtn:SetText(H.activeCore == r.id and L("Registro: activo") or L("Usar en registro"))
	for _, w in ipairs({ f.addName, f.addBtn, f.addGroup, f.importBtn }) do w:SetShown(editor) end

	for _, b in ipairs(f.tabs) do
		local on = sel.tab == b.key
		b.text:SetTextColor(on and 1 or 0.7, on and 0.82 or 0.7, on and 0.3 or 0.7)
	end
	f.cardPane:SetShown(sel.tab == "card")
	f.membersPane:SetShown(sel.tab == "members")
	f.assignPane:SetShown(sel.tab == "assign")
	if sel.tab == "assign" then
		f.aBoss:Refresh()
		local p = sel.plan and r.plans and r.plans[sel.plan]
		-- cargar el texto sólo al cambiar de jefe o después de guardar (no pisar lo que se está escribiendo)
		local sig = (sel.plan or "") .. ":" .. (r.ts or 0)
		if f.aLoaded ~= sig then
			f.aLoaded = sig
			f.aRows:SetText(p and H.Assign.RowsToText(p.rows) or "")
			f.aCds:SetText(p and H.Assign.CdsToText(p.cds) or "")
			f.aKicks:SetText(p and H.Assign.KicksToText(p.kicks) or "")
			f.aKt:SetText(p and p.kt or "")
		end
		for _, w in ipairs({ f.aRows, f.aCds, f.aKicks, f.aKt }) do w.edit:EnableMouse(editor); if not editor then w.edit:ClearFocus() end end
		f.aSave:SetShown(editor); f.aNew:SetShown(editor)
		f.aTest:SetEnabled(p ~= nil); f.aSay:SetEnabled(p ~= nil)
	end

	local present = GroupNow()
	local items = f.items
	wipe(items)
	local inRaid, total = 0, 0
	for name, m in pairs(r.members or {}) do
		total = total + 1
		local ro = H.roster[name]
		local class = (ro and ro.class) or (present[name] and present[name].class) or (H.G().profiles[name] and H.G().profiles[name].class)
		local status
		if present[name] then status = L("|cff40ff40En la banda|r"); inRaid = inRaid + 1
		elseif ro and ro.online then status = L("|cffffd100Conectado|r")
		elseif ro then status = L("|cff888888Desconectado|r")
		else status = L("|cffff6060No está en el gremio|r") end
		local aw = H.Away.At(name, H.Now())
		if aw then status = status .. L("  |cffff8080ausente|r") end
		local locks = H.Locks.Of(name)
		if #locks > 0 then
			local short = {}
			for _, l in ipairs(locks) do short[#short + 1] = l.n end
			status = status .. "  |TInterface\\Buttons\\LockButton-Locked-Up:14|t|cffaaaaaa" .. table.concat(short, ", ") .. "|r"
		end
		items[#items + 1] = { name = name, m = m, class = class, spec = MainSpec(name), role = MemberRole(name, m, class), statusText = status }
	end
	local ri = { TANK = 1, HEALER = 2, MELEE = 3, RANGED = 4 }
	table.sort(items, function(a, b)
		if a.role ~= b.role then return (ri[a.role] or 9) < (ri[b.role] or 9) end
		return a.name < b.name
	end)
	f.mlist:SetItems(items)
	f.sizeText:SetText(r.size and (L("%d/%d jugadores")):format(total, r.size) or (L("%d integrantes")):format(total))

	-- ficha
	local card = r.card or {}
	local nx = NextEvent(r)
	f.nextEv.ev = nx
	f.nextEv:SetShown(nx ~= nil)
	if nx then f.nextEv:SetText((L("Próximo: %s %s · %s")):format(H.DayName(nx.when), date("%d/%m %H:%M", nx.when), nx.title or "?")) end
	f.cardText:SetText(CardText(r) or (L("|cff888888Este core todavía no tiene ficha.|r") ..
		(editor and L("\n\n|cff888888Usá «Editar core» para cargar descripción, días y horario, sistema de botín, requisitos y reglas.|r") or "")))
	local meta = (L("%d integrantes")):format(total)
	if card.by then meta = meta .. "  ·  " .. (L("Editado por %s, %s")):format(H.Short(card.by), H.Date(card.at or 0)) end
	f.cardMeta:SetText(meta)

	-- composición: planificada (core) o actual (banda)
	local entries = {}
	if sel.mode == "now" then
		for name, info in pairs(present) do
			local m = r.members[name]
			entries[#entries + 1] = { class = info.class, spec = MainSpec(name), role = MemberRole(name, m, info.class) }
		end
	else
		for _, it in ipairs(items) do entries[#entries + 1] = { class = it.class, spec = it.spec, role = it.role } end
	end
	f.compText:SetText(CompositionText(entries, sel.mode ~= "now" and r.size or nil))
	-- reclutar
	f.recruitPane:SetShown(sel.tab == "recruit")
	if sel.tab == "recruit" then
		local planned = {}
		for _, it in ipairs(items) do planned[#planned + 1] = { class = it.class, spec = it.spec, role = it.role } end
		local which = sel.rWhich or "core"
		local db = RecruitDB()
		local auto, need, classes
		if which == "general" then
			auto = GeneralMessage()
			f.rNeeds:SetText(L("|cffffd100Mensaje general|r: presenta al gremio y sus cores con sus días."))
		else
			auto, need, classes = CoreMessage(r, planned)
			f.rNeeds:SetText((L("|cffffd100Le falta|r: %s\n|cffffd100Clases buscadas|r: %s")):format(
				#need > 0 and table.concat(need, ", ") or L("nada (completo)"), #classes > 0 and table.concat(classes, ", ") or "—"))
		end
		local sig = which .. ":" .. (sel.roster or "?")
		if sel.rSig ~= sig and not f.rText.edit:HasFocus() then
			sel.rSig = sig
			local saved = which == "general" and db.general or db.cores[sel.roster or "?"]
			f.rText:SetText(saved or auto)
			f.rLen:SetText(("%d/255"):format(#(saved or auto)))
		end
		f.rWhich:Refresh(); f.rChan:Refresh()
	end

	local names = {}
	for _, it in ipairs(items) do names[#names + 1] = it.name end
	local lockSum = H.Locks.Summary(names)
	local lockLine = lockSum ~= "" and (L("|TInterface\\Buttons\\LockButton-Locked-Up:14|t Bloqueados esta semana: ") .. lockSum .. "\n") or ""
	if IsInGroup() then
		local extra = {}
		for name, info in pairs(present) do
			if not r.members[name] then extra[#extra + 1] = H.ColorName(name, info.class) end
		end
		f.missing:SetText(lockLine .. (L("|cffffd100En banda: %d/%d del core|r\nFuera del core: %s")):format(inRaid, total, #extra > 0 and table.concat(extra, ", ") or "—"))
	else
		f.missing:SetText(lockLine .. (L("|cff888888%d jugadores en el core. Formá grupo para ver faltantes.|r")):format(total))
	end
end

local function Refresh(f)
	local editor = H.CanEdit()
	if H.selectCore then sel.roster, sel.view, sel.tab, H.selectCore = H.selectCore, "detail", "card", nil end
	local r = Current()
	if not r then sel.view = "list" end
	local detail = sel.view == "detail"
	f.listView:SetShown(not detail)
	f.detailView:SetShown(detail)
	f.createBtn:SetShown(editor and not detail)
	if detail then RefreshDetail(f, r, editor) else RefreshList(f, editor) end
end

UI.RegisterPage("rosters", "Cores / Raid", "Interface\\Icons\\INV_Misc_Head_Dragon_01", Build, Refresh, 40)
