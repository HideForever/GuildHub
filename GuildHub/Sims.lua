-- GuildHub :: exportar el personaje al simulador WowSims (versión Forever)
-- Arma el texto que se pega en «Import» del simulador: equipo con encantamientos y sufijos,
-- talentos en el orden del simulador, especialización, raza y profesiones.
local _, H = ...
local L = H.L
local Plain = H.Plain

local Sims = {}
H.Sims = Sims

-- Orden de los talentos de cada árbol en el simulador (por número de definición del juego).
local talentDefinitionIds = {
    DRUID = {
        { 134384, 134385, 134386, 134392, 134388, 134390, 134387, 134389, 134391, 134393, 134394, 142590, 134395, 134396, 134397, 134398 }, -- Balance
        { 134399, 134400, 134404, 134401, 134402, 134403, 134406, 134409, 134405, 134407, 134413, 134410, 134412, 134408, 134416, 134411, 134414, 134415, 134417, 145859 }, -- Feral Combat
        { 134418, 134419, 134383, 134381, 134380, 134378, 134377, 134379, 134376, 134375, 134373, 134382, 134372, 134370, 134374, 134371 }, -- Restoration
    },
    HUNTER = {
        { 134422, 134438, 134437, 134436, 134434, 134435, 134432, 134431, 134430, 134429, 134428, 134427, 134426, 134425, 134424, 134423 }, -- Beast Mastery
        { 134478, 134477, 134476, 142622, 134474, 134473, 134470, 134471, 134472, 134469, 134467, 134464, 134466, 134465, 134463, 134462 }, -- Marksmanship
        { 134461, 134460, 134459, 134458, 134457, 134455, 134456, 134452, 134451, 134453, 142607, 134454, 134448, 134450, 142606, 134446, 142605, 134449 }, -- Survival
    },
    MAGE = {
        { 135345, 135343, 135332, 135342, 135341, 135340, 135339, 135338, 135337, 135336, 135335, 135334, 135333, 145958, 135331, 135330, 135329, 135328 }, -- Arcane
        { 135326, 135325, 135324, 135323, 135322, 135319, 135321, 135320, 135327, 135318, 135317, 135316, 135315, 135314, 135313, 135312, 135311 }, -- Fire
        { 135310, 135309, 135308, 135307, 135304, 135305, 135306, 135302, 135301, 135297, 135300, 135299, 135298, 135295, 135296, 135294, 135293, 135292 }, -- Frost
    },
    PALADIN = {
        { 134830, 145961, 134828, 142623, 134829, 134822, 134820, 134824, 135234, 134819, 142625, 134825, 142624, 134818, 145962, 134816, 134815 }, -- Holy
        { 134827, 135151, 135163, 135162, 135157, 135150, 135158, 142626, 135155, 142630, 135159, 135161, 135164, 135153, 135152, 142631, 142627 }, -- Protection
        { 135237, 135236, 135235, 135233, 135231, 135232, 134826, 135226, 135229, 135228, 135230, 135227, 145960, 135224, 135223, 142634, 135222 }, -- Retribution
    },
    PRIEST = {
        { 142599, 135380, 135379, 135378, 142598, 135367, 135375, 135372, 135374, 135376, 135373, 135371, 135368, 135369, 135364, 135365, 135370, 135366 }, -- Discipline
        { 135397, 135396, 142601, 135394, 135393, 135392, 135391, 135390, 135389, 135388, 135387, 135386, 135385, 135384, 135383, 135382, 135381 }, -- Holy
        { 142597, 135362, 135363, 135361, 135360, 135359, 135358, 135356, 135355, 135353, 135350, 135351, 135354, 135349, 142600, 135348, 135347 }, -- Shadow
    },
    ROGUE = {
        { 135272, 135253, 135252, 135251, 135247, 135269, 135250, 135248, 135246, 135244, 135245, 135243, 145964, 135242, 135241, 135240, 135239 }, -- Assassination
        { 135238, 135271, 145370, 135249, 135268, 135267, 135262, 135266, 135265, 135289, 135263, 138268, 135256, 135260, 145965, 135258, 135257, 135270, 135254 }, -- Combat
        { 135281, 135291, 135290, 135275, 135286, 135279, 135287, 135285, 135273, 135282, 135283, 135284, 142619, 135277, 135276, 135278, 135280, 142618 }, -- Subtlety
    },
    SHAMAN = {
        { 134234, 134233, 134230, 134228, 134232, 134231, 134229, 134226, 134225, 134224, 134223, 134222, 134221, 134220, 134227, 134219 }, -- Elemental
        { 134218, 134214, 134217, 134215, 134216, 134212, 134211, 134210, 134209, 134207, 134208, 134204, 134213, 134206, 134205, 134203, 134202, 134201 }, -- Enhancement
        { 134200, 134190, 134195, 134197, 134196, 134198, 134192, 134194, 134193, 134199, 134191, 134189, 134188, 134187, 134186, 134185 }, -- Restoration
    },
    WARLOCK = {
        { 135452, 135456, 135455, 135454, 135453, 135451, 135450, 135449, 135447, 135448, 142628, 135445, 135444, 135443, 135442, 135441, 135440 }, -- Affliction
        { 135436, 135439, 135438, 135437, 135433, 135435, 135434, 135430, 135432, 135431, 135429, 135428, 135426, 135427, 135425, 135423, 135424, 135422, 135421 }, -- Demonology
        { 135412, 135420, 135419, 135416, 135418, 135417, 135414, 135415, 135413, 135410, 135411, 135409, 135407, 135408, 135406, 135405 }, -- Destruction
    },
    WARRIOR = {
        { 135489, 135488, 135487, 135486, 135485, 135483, 135482, 135481, 135480, 135479, 135478, 141974, 135476, 135475, 142604, 135473, 135472 }, -- Arms
        { 135469, 135470, 142603, 135468, 135484, 135466, 135465, 135462, 135464, 145966, 135463, 135509, 135458, 145863, 135457, 135508, 135459, 135461 }, -- Fury
        { 135505, 135507, 145864, 135506, 135500, 135503, 135501, 135502, 135498, 142602, 135499, 135497, 135494, 135495, 135496, 135492, 135493, 135490 }, -- Protection
    },
}

local SLOTS = { 1, 2, 3, 15, 5, 9, 10, 6, 7, 8, 11, 12, 13, 14, 16, 17, 18 }
local PROF_BY_LINE = { [164] = "Blacksmithing", [165] = "Leatherworking", [171] = "Alchemy", [182] = "Herbalism", [186] = "Mining",
	[197] = "Tailoring", [202] = "Engineering", [333] = "Enchanting", [393] = "Skinning", [755] = "Jewelcrafting", [773] = "Inscription" }
-- página del simulador para cada especialización
local PAGE = {
	druid = { balance = "balance", feral_bear = "feralbear", feral = "feralcat", restoration = "restoration" },
	priest = { shadow = "dps", holy_disc = "healer" },
	warrior = { arms = "dps", fury = "dps", protection = "protection" },
	paladin = { holy = "holy", protection = "protection", retribution = "retribution" },
	shaman = { elemental = "elemental", enhancement = "enhancement", restoration = "restoration" },
}
local SPEC_BY_TREE = {
	SHAMAN = { "elemental", "enhancement", "restoration" }, HUNTER = { "beast_mastery", "marksman", "survival" },
	DRUID = { "balance", "feral", "restoration" }, WARLOCK = { "affliction", "demonology", "destruction" },
	ROGUE = { "assassination", "combat", "subtlety" }, MAGE = { "arcane", "fire", "frost" },
	WARRIOR = { "arms", "fury", "protection" }, PALADIN = { "holy", "protection", "retribution" },
	PRIEST = { "holy_disc", "holy_disc", "shadow" },
}
local THICK_HIDE, SHREDDING_ATTACKS = 134403, 134406

-- JSON como lo lee el simulador: tablas con claves 1..n son listas (huecos = null), el resto objetos.
local function Enc(v, out)
	local t = type(v)
	if v == nil then out[#out + 1] = "null"
	elseif t == "boolean" then out[#out + 1] = tostring(v)
	elseif t == "number" then out[#out + 1] = ("%.14g"):format(v)
	elseif t == "string" then
		out[#out + 1] = '"' .. v:gsub('[%c\\"/]', function(c)
			local e = { ["\n"] = "\\n", ["\t"] = "\\t", ["\r"] = "\\r", ['"'] = '\\"', ["\\"] = "\\\\", ["/"] = "\\/" }
			return e[c] or ("\\u%04X"):format(c:byte())
		end) .. '"'
	else
		local keys, arr, n = {}, true, 0
		for k in pairs(v) do
			if type(k) == "number" and k > 0 and k % 1 == 0 then n = math.max(n, k) else arr = false end
			keys[#keys + 1] = k
		end
		if arr then
			out[#out + 1] = "["
			for i = 1, n do if i > 1 then out[#out + 1] = "," end Enc(v[i], out) end
			out[#out + 1] = "]"
			return
		end
		table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
		out[#out + 1] = "{"
		for i, k in ipairs(keys) do
			if i > 1 then out[#out + 1] = "," end
			Enc(tostring(k), out); out[#out + 1] = ":"; Enc(v[k], out)
		end
		out[#out + 1] = "}"
	end
end
local function JSON(v) local out = {} Enc(v, out) return table.concat(out) end

-- Rangos de los talentos propios (definición → rango).
local function TalentRanks()
	if not (C_Traits and C_Traits.GetConfigInfo) then return nil end
	local configID = C_ClassTalents and C_ClassTalents.GetActiveConfigID and Plain(C_ClassTalents.GetActiveConfigID())
	if not configID then return nil end
	local ok, cfg = pcall(C_Traits.GetConfigInfo, configID)
	if not ok or type(cfg) ~= "table" or type(cfg.treeIDs) ~= "table" then return nil end
	local ranks = {}
	for _, treeID in ipairs(cfg.treeIDs) do
		local okN, nodes = pcall(C_Traits.GetTreeNodes, treeID)
		for _, nodeID in ipairs(okN and nodes or {}) do
			local okI, node = pcall(C_Traits.GetNodeInfo, configID, nodeID)
			local rank = okI and type(node) == "table" and (Plain(node.currentRank) or Plain(node.ranksPurchased)) or 0
			if type(rank) == "number" and rank > 0 and node.activeEntry then
				local okE, entry = pcall(C_Traits.GetEntryInfo, configID, node.activeEntry.entryID)
				local def = okE and type(entry) == "table" and Plain(entry.definitionID)
				if def then ranks[def] = rank end
			end
		end
	end
	return ranks
end

local function Talents(class, ranks)
	local trees = talentDefinitionIds[class]
	if not trees or not ranks then return "", { 0, 0, 0 } end
	local parts, counts = {}, { 0, 0, 0 }
	for t, ids in ipairs(trees) do
		local digits = {}
		for i, def in ipairs(ids) do
			local r = ranks[def] or 0
			digits[i] = tostring(r)
			counts[t] = counts[t] + r
		end
		parts[t] = (table.concat(digits):gsub("0+$", ""))
	end
	return (table.concat(parts, "-"):gsub("%-+$", "")), counts
end

local function Race()
	local localized, file = UnitRace("player")
	local faction = UnitFactionGroup("player")
	local names = ((file or "") .. " " .. (localized or "")):lower()
	if names:find("skyborne") then
		local c = names:gsub("[%s_%-]", "")
		if c:find("highorder") then return "HighOrderSkyborne" end
		if c:find("windshaper") then return "WindshaperSkyborne" end
		return faction == "Horde" and "WindshaperSkyborne" or "HighOrderSkyborne"
	end
	return ((file or ""):gsub("Scourge", "Undead"))
end

local function Professions()
	local out = {}
	if not GetProfessions then return out end
	for _, idx in pairs({ GetProfessions() }) do
		local ok, _, _, level, _, _, _, line = pcall(GetProfessionInfo, idx)
		local name = ok and PROF_BY_LINE[Plain(line)]
		if name then out[#out + 1] = { name = name, level = Plain(level) or 0 } end
	end
	return out
end

local function Gear()
	local items = {}
	for i, slot in ipairs(SLOTS) do
		local link = Plain(GetInventoryItemLink("player", slot))
		local s = link and link:match("item:[%-%d:]*")
		if s then
			local _, id, ench, _, _, _, _, suffix = strsplit(":", s)
			local it = { id = tonumber(id), enchant = tonumber(ench) }
			local sfx = tonumber(suffix)
			if sfx and sfx ~= 0 then it.random_suffix = sfx end
			items[i] = it
		end
	end
	return { items = items }
end

-- Devuelve el texto para pegar en el simulador y el enlace de su página.
function Sims.Export()
	local class = select(2, UnitClass("player"))
	local ranks = TalentRanks()
	local talents, counts = Talents(class, ranks)
	local best = 1
	for i = 2, 3 do if (counts[i] or 0) > (counts[best] or 0) then best = i end end
	local spec = SPEC_BY_TREE[class] and SPEC_BY_TREE[class][best] or ""
	if class == "DRUID" and best == 2 and ranks and (ranks[THICK_HIDE] or 0) > 0 and (ranks[SHREDDING_ATTACKS] or 0) == 0 then spec = "feral_bear" end
	local name, sur = UnitFullName("player")
	name = Plain(name) or ""
	sur = Plain(sur)
	if sur and sur ~= "" then name = name .. " " .. sur end
	local realm = (GetNormalizedRealmName and Plain(GetNormalizedRealmName())) or Plain(GetRealmName()) or ""
	local char = {
		version = H.version, flavor = "forever", unit = "player", id = Plain(UnitGUID("player")) or "",
		name = name, realm = realm, race = Race(), class = class:lower(), level = Plain(UnitLevel("player")) or 60,
		talents = talents, professions = Professions(), spec = spec, gear = Gear(), glyphs = {},
	}
	local lc = class:lower()
	local page = PAGE[lc] and PAGE[lc][spec] or "dps"
	return JSON(char), "https://www.wowsims.com/forever/" .. lc .. "/" .. page
end

local win
function Sims.Show()
	local UI = H.UI
	local ok, text, url = pcall(Sims.Export)
	if not ok then H.Print(L("No se pudo armar el export: %s"), tostring(text)) return end
	if not win then
		win = UI.Window("GuildHubSimsFrame", L("Exportar a WowSims"), 620, 440)
		win:SetFrameStrata("DIALOG")
		local steps = UI.Text(win, "GameFontHighlightSmall",
			L("1. Copiá el enlace y abrilo en el navegador.   2. En el simulador: Import → Addon.   3. Pegá el texto de abajo."))
		steps:SetPoint("TOPLEFT", 12, -36); steps:SetPoint("RIGHT", -12, 0); steps:SetJustifyH("LEFT")
		win.url = UI.Edit(win, 470, 24)
		win.url:SetPoint("TOPLEFT", 12, -58)
		local cu = UI.Button(win, L("Seleccionar"), 110, 24, function() win.url.edit:SetFocus(); win.url.edit:HighlightText() end)
		cu:SetPoint("LEFT", win.url, "RIGHT", 6, 0)
		win.edit = UI.Edit(win, 596, 300, { multi = true })
		win.edit:SetPoint("TOPLEFT", 12, -92)
		local hint = UI.Text(win, "GameFontDisableSmall", L("Ctrl+A para seleccionar todo, Ctrl+C para copiar."))
		hint:SetPoint("BOTTOMLEFT", 12, 10)
		local again = UI.Button(win, L("Actualizar"), 110, 22, function() Sims.Show() end, L("Vuelve a leer tu equipo y talentos."))
		again:SetPoint("BOTTOMRIGHT", -12, 8)
	end
	win.url:SetText(url)
	win.edit:SetText(text)
	win:Show()
	win.edit.edit:SetFocus()
	win.edit.edit:HighlightText()
end
