-- GuildHub :: datos estáticos (clases, especializaciones, beneficios, cooldowns)
local _, H = ...
local D = {}
H.Data = D

D.CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }
D.CLASS_NAME = {
	WARRIOR = "Guerrero", PALADIN = "Paladín", HUNTER = "Cazador", ROGUE = "Pícaro", PRIEST = "Sacerdote",
	SHAMAN = "Chamán", MAGE = "Mago", WARLOCK = "Brujo", DRUID = "Druida",
}

D.ROLES = { "TANK", "HEALER", "MELEE", "RANGED" }
D.ROLE_NAME = { TANK = "Tanque", HEALER = "Sanador", MELEE = "Cuerpo a cuerpo", RANGED = "A distancia" }
D.ROLE_ICON = {
	TANK = "Interface\\Icons\\INV_Shield_06",
	HEALER = "Interface\\Icons\\Spell_Holy_FlashHeal",
	MELEE = "Interface\\Icons\\INV_Sword_04",
	RANGED = "Interface\\Icons\\Spell_Fire_FireBolt02",
}

local I = "Interface\\Icons\\"
D.SPECS = {
	WARRIOR = {
		{ key = "arms", name = "Armas", role = "MELEE", icon = I .. "Ability_Rogue_Eviscerate" },
		{ key = "fury", name = "Furia", role = "MELEE", icon = I .. "Ability_Warrior_InnerRage" },
		{ key = "prot", name = "Protección", role = "TANK", icon = I .. "INV_Shield_06" },
	},
	PALADIN = {
		{ key = "holy", name = "Sagrado", role = "HEALER", icon = I .. "Spell_Holy_HolyBolt" },
		{ key = "prot", name = "Protección", role = "TANK", icon = I .. "Spell_Holy_DevotionAura" },
		{ key = "ret", name = "Reprensión", role = "MELEE", icon = I .. "Spell_Holy_AuraOfLight" },
	},
	HUNTER = {
		{ key = "bm", name = "Bestias", role = "RANGED", icon = I .. "Ability_Hunter_BeastTaming" },
		{ key = "mm", name = "Puntería", role = "RANGED", icon = I .. "Ability_Marksmanship" },
		{ key = "sv", name = "Supervivencia", role = "RANGED", icon = I .. "Ability_Hunter_SwiftStrike" },
	},
	ROGUE = {
		{ key = "assa", name = "Asesinato", role = "MELEE", icon = I .. "Ability_Rogue_Eviscerate" },
		{ key = "combat", name = "Combate", role = "MELEE", icon = I .. "Ability_BackStab" },
		{ key = "sub", name = "Sutileza", role = "MELEE", icon = I .. "Ability_Stealth" },
	},
	PRIEST = {
		{ key = "disc", name = "Disciplina", role = "HEALER", icon = I .. "Spell_Holy_WordFortitude" },
		{ key = "holy", name = "Sagrado", role = "HEALER", icon = I .. "Spell_Holy_GuardianSpirit" },
		{ key = "shadow", name = "Sombra", role = "RANGED", icon = I .. "Spell_Shadow_ShadowWordPain" },
	},
	SHAMAN = {
		{ key = "ele", name = "Elemental", role = "RANGED", icon = I .. "Spell_Nature_Lightning" },
		{ key = "enh", name = "Mejora", role = "MELEE", icon = I .. "Spell_Nature_LightningShield" },
		{ key = "resto", name = "Restauración", role = "HEALER", icon = I .. "Spell_Nature_MagicImmunity" },
	},
	MAGE = {
		{ key = "arcane", name = "Arcano", role = "RANGED", icon = I .. "Spell_Holy_MagicalSentry" },
		{ key = "fire", name = "Fuego", role = "RANGED", icon = I .. "Spell_Fire_FireBolt02" },
		{ key = "frost", name = "Escarcha", role = "RANGED", icon = I .. "Spell_Frost_FrostBolt02" },
	},
	WARLOCK = {
		{ key = "affli", name = "Aflicción", role = "RANGED", icon = I .. "Spell_Shadow_DeathCoil" },
		{ key = "demo", name = "Demonología", role = "RANGED", icon = I .. "Spell_Shadow_Metamorphosis" },
		{ key = "destro", name = "Destrucción", role = "RANGED", icon = I .. "Spell_Shadow_RainOfFire" },
	},
	DRUID = {
		{ key = "balance", name = "Equilibrio", role = "RANGED", icon = I .. "Spell_Nature_StarFall" },
		{ key = "bear", name = "Feral (tanque)", role = "TANK", icon = I .. "Ability_Racial_BearForm" },
		{ key = "cat", name = "Feral (daño)", role = "MELEE", icon = I .. "Ability_Druid_CatForm" },
		{ key = "resto", name = "Restauración", role = "HEALER", icon = I .. "Spell_Nature_HealingTouch" },
	},
}

function D.Spec(class, key)
	local list = class and D.SPECS[class]
	if not list or not key then return nil end
	for _, s in ipairs(list) do if s.key == key then return s end end
end

-- Rol por defecto si el jugador no declaró especialización.
D.DEFAULT_ROLE = {
	WARRIOR = "MELEE", PALADIN = "HEALER", HUNTER = "RANGED", ROGUE = "MELEE", PRIEST = "HEALER",
	SHAMAN = "HEALER", MAGE = "RANGED", WARLOCK = "RANGED", DRUID = "HEALER",
}

-------------------------------------------------------------------------------
-- Profesiones (skillLineID clásicos)
-------------------------------------------------------------------------------
D.PROFESSIONS = {
	{ id = 171, name = "Alquimia", icon = I .. "Trade_Alchemy" },
	{ id = 164, name = "Herrería", icon = I .. "Trade_BlackSmithing" },
	{ id = 333, name = "Encantamiento", icon = I .. "Trade_Engraving" },
	{ id = 202, name = "Ingeniería", icon = I .. "Trade_Engineering" },
	{ id = 182, name = "Herboristería", icon = I .. "Trade_Herbalism" },
	{ id = 165, name = "Peletería", icon = I .. "Trade_LeatherWorking" },
	{ id = 186, name = "Minería", icon = I .. "Trade_Mining" },
	{ id = 393, name = "Desuello", icon = I .. "INV_Misc_Pelt_Wolf_01" },
	{ id = 197, name = "Sastrería", icon = I .. "Trade_Tailoring" },
	{ id = 185, name = "Cocina", icon = I .. "INV_Misc_Food_15", secondary = true },
	{ id = 129, name = "Primeros auxilios", icon = I .. "Spell_Holy_SealOfSacrifice", secondary = true },
	{ id = 356, name = "Pesca", icon = I .. "Trade_Fishing", secondary = true },
}
D.PROF_BY_ID = {}
for _, p in ipairs(D.PROFESSIONS) do D.PROF_BY_ID[p.id] = p end

-------------------------------------------------------------------------------
-- Cooldowns de banda. cd = segundos de respaldo: la duración real se toma del juego
-- (enfriamiento base del hechizo, o el que se ve en el propio personaje), porque
-- Forever acorta varios cooldowns clásicos.
-- ids = todos los rangos (para saber si se conoce y reconocer el lanzamiento).
-- learn = hechizos que dicen que se tiene (si no son los mismos que se lanzan).
-- items = cooldown que vive en un objeto (piedra de alma).
-- talent = sólo se muestra si se lo vio usar, el jugador lo sincronizó o su
--          especialización lo tiene (specs).
-- optin = apagado de entrada en la ventana (se prende al elegir cooldowns).
-------------------------------------------------------------------------------
D.COOLDOWNS = {
	{ key = "rebirth",   id = 20484, ids = { 20484, 20739, 20742, 20747, 20748 }, en = "Rebirth", cd = 1800, class = "DRUID", cat = "rez" },
	{ key = "innervate", id = 29166, en = "Innervate",             cd = 360,  class = "DRUID",   cat = "mana" },
	{ key = "tranq",     id = 740,   ids = { 740, 8918, 9862, 9863 }, en = "Tranquility", cd = 300, class = "DRUID", cat = "heal" },
	{ key = "croar",     id = 5209,  en = "Challenging Roar",      cd = 600,  class = "DRUID",   cat = "tank" },
	{ key = "frenzy",    id = 22842, ids = { 22842, 22895, 22896 }, en = "Frenzied Regeneration", cd = 180, class = "DRUID", cat = "tank", optin = true },
	{ key = "fcharge",   id = 16979, en = "Feral Charge",          cd = 15,   class = "DRUID",   cat = "kick", optin = true, talent = true, specs = { "bear", "cat" } },
	{ key = "soulstone", id = 20707, ids = { 20707, 20762, 20763, 20764, 20765 }, learn = { 693, 20752, 20755, 20756, 20757 },
		items = { 5232, 16892, 16893, 16895, 16896 }, en = "Soulstone Resurrection", cd = 1800, class = "WARLOCK", cat = "rez" },
	{ key = "divint",    id = 19752, en = "Divine Intervention",   cd = 3600, class = "PALADIN", cat = "rez" },
	{ key = "loh",       id = 633,   ids = { 633, 2800, 10310 },   en = "Lay on Hands", cd = 3600, class = "PALADIN", cat = "heal" },
	{ key = "bop",       id = 1022,  ids = { 1022, 5599, 10278 },  en = "Blessing of Protection", cd = 300, class = "PALADIN", cat = "def" },
	{ key = "bos",       id = 6940,  ids = { 6940, 20729 },        en = "Blessing of Sacrifice", cd = 30, class = "PALADIN", cat = "def", optin = true },
	{ key = "dshield",   id = 642,   ids = { 642, 1020 },          en = "Divine Shield", cd = 300, class = "PALADIN", cat = "def" },
	{ key = "hoj",       id = 853,   ids = { 853, 5588, 5589, 10308 }, en = "Hammer of Justice", cd = 60, class = "PALADIN", cat = "kick", optin = true },
	{ key = "shieldwall", id = 871,  en = "Shield Wall",           cd = 1800, class = "WARRIOR", cat = "tank" },
	{ key = "laststand", id = 12975, en = "Last Stand",            cd = 600,  class = "WARRIOR", cat = "tank", talent = true, specs = { "prot" } },
	{ key = "cshout",    id = 1161,  en = "Challenging Shout",     cd = 600,  class = "WARRIOR", cat = "tank" },
	{ key = "reck",      id = 1719,  en = "Recklessness",          cd = 1800, class = "WARRIOR", cat = "dps" },
	{ key = "dwish",     id = 12328, en = "Death Wish",            cd = 180,  class = "WARRIOR", cat = "dps", optin = true, talent = true, specs = { "fury" } },
	{ key = "pummel",    id = 6552,  ids = { 6552, 6554 },         en = "Pummel", cd = 10, class = "WARRIOR", cat = "kick", optin = true },
	{ key = "sbash",     id = 72,    ids = { 72, 1671, 1672 },     en = "Shield Bash", cd = 12, class = "WARRIOR", cat = "kick", optin = true },
	{ key = "manatide",  id = 16190, ids = { 16190, 17354, 17359 }, en = "Mana Tide Totem", cd = 300, class = "SHAMAN", cat = "mana", talent = true, specs = { "resto" } },
	{ key = "emastery",  id = 16166, en = "Elemental Mastery",     cd = 180,  class = "SHAMAN",  cat = "dps", optin = true, talent = true, specs = { "ele" } },
	{ key = "eshock",    id = 8042,  ids = { 8042, 8044, 8045, 8046, 10412, 10413, 10414 }, en = "Earth Shock", cd = 6, class = "SHAMAN", cat = "kick", optin = true },
	{ key = "reinc",     id = 20608, en = "Reincarnation",         cd = 3600, class = "SHAMAN",  cat = "rez", selfOnly = true },
	{ key = "pi",        id = 10060, en = "Power Infusion",        cd = 180,  class = "PRIEST",  cat = "dps", talent = true, specs = { "disc" } },
	{ key = "fearward",  id = 6346,  en = "Fear Ward",             cd = 180,  class = "PRIEST",  cat = "def" },
	{ key = "ifocus",    id = 14751, en = "Inner Focus",           cd = 180,  class = "PRIEST",  cat = "mana", optin = true, talent = true, specs = { "disc" } },
	{ key = "silence",   id = 15487, en = "Silence",               cd = 45,   class = "PRIEST",  cat = "kick", optin = true, talent = true, specs = { "shadow" } },
	{ key = "evocation", id = 12051, en = "Evocation",             cd = 480,  class = "MAGE",    cat = "mana" },
	{ key = "iceblock",  id = 11958, en = "Ice Block",             cd = 300,  class = "MAGE",    cat = "def", talent = true, specs = { "frost" } },
	{ key = "apower",    id = 12042, en = "Arcane Power",          cd = 180,  class = "MAGE",    cat = "dps", optin = true, talent = true, specs = { "arcane" } },
	{ key = "pom",       id = 12043, en = "Presence of Mind",      cd = 180,  class = "MAGE",    cat = "dps", optin = true, talent = true, specs = { "arcane" } },
	{ key = "combust",   id = 11129, en = "Combustion",            cd = 180,  class = "MAGE",    cat = "dps", optin = true, talent = true, specs = { "fire" } },
	{ key = "cspell",    id = 2139,  en = "Counterspell",          cd = 30,   class = "MAGE",    cat = "kick", optin = true },
	{ key = "evasion",   id = 5277,  en = "Evasion",               cd = 300,  class = "ROGUE",   cat = "def", optin = true },
	{ key = "arush",     id = 13750, en = "Adrenaline Rush",       cd = 300,  class = "ROGUE",   cat = "dps", optin = true, talent = true, specs = { "combat" } },
	{ key = "bflurry",   id = 13877, en = "Blade Flurry",          cd = 120,  class = "ROGUE",   cat = "dps", optin = true, talent = true, specs = { "combat" } },
	{ key = "kick",      id = 1766,  ids = { 1766, 1767, 1768, 1769 }, en = "Kick", cd = 10, class = "ROGUE", cat = "kick", optin = true },
	{ key = "rfire",     id = 3045,  en = "Rapid Fire",            cd = 300,  class = "HUNTER",  cat = "dps", optin = true },
	{ key = "bwrath",    id = 19574, en = "Bestial Wrath",         cd = 120,  class = "HUNTER",  cat = "dps", optin = true, talent = true, specs = { "bm" } },
	{ key = "tranqshot", id = 19801, en = "Tranquilizing Shot",    cd = 20,   class = "HUNTER",  cat = "util" },
}
D.CD_CAT_NAME = { rez = "Resurrección", mana = "Maná", heal = "Sanación", tank = "Tanque", def = "Defensivo", dps = "Daño", util = "Utilidad", kick = "Interrupción" }

-------------------------------------------------------------------------------
-- Beneficios de banda para el control pre-pull. ids = rangos 1 (para obtener
-- el nombre en el idioma del cliente); en = nombres en inglés de respaldo.
-------------------------------------------------------------------------------
D.BUFFS = {
	{ key = "fort",   label = "Entereza",      class = "PRIEST",  ids = { 1243, 21562 },  en = { "Power Word: Fortitude", "Prayer of Fortitude" }, icon = "Spell_Holy_WordFortitude" },
	{ key = "spirit", label = "Espíritu",      class = "PRIEST",  ids = { 14752, 27681 }, en = { "Divine Spirit", "Prayer of Spirit" }, optional = true, specs = { "disc" }, icon = "Spell_Holy_DivineSpirit" },
	{ key = "sprot",  label = "Prot. Sombras", class = "PRIEST",  ids = { 976, 27683 },   en = { "Shadow Protection", "Prayer of Shadow Protection" }, optional = true, icon = "Spell_Shadow_AntiShadow" },
	{ key = "int",    label = "Intelecto",     class = "MAGE",    ids = { 1459, 23028 },  en = { "Arcane Intellect", "Arcane Brilliance" }, icon = "Spell_Holy_MagicalSentry" },
	{ key = "motw",   label = "Marca",         class = "DRUID",   ids = { 1126, 21849 },  en = { "Mark of the Wild", "Gift of the Wild" }, icon = "Spell_Nature_Regeneration" },
	{ key = "kings",  label = "Reyes",         class = "PALADIN", ids = { 20217, 25898 }, en = { "Blessing of Kings", "Greater Blessing of Kings" }, specs = { "prot", "holy" }, icon = "Spell_Magic_MageArmor" },
	{ key = "might",  label = "Poderío",       class = "PALADIN", ids = { 19740, 25782 }, en = { "Blessing of Might", "Greater Blessing of Might" }, optional = true, icon = "Spell_Holy_FistOfJustice" },
	{ key = "wisdom", label = "Sabiduría",     class = "PALADIN", ids = { 19742, 25894 }, en = { "Blessing of Wisdom", "Greater Blessing of Wisdom" }, optional = true, icon = "Spell_Holy_SealOfWisdom" },
	{ key = "flask",  label = "Frasco",        ids = { 17626, 17627, 17628, 17629 }, en = { "Flask of the Titans", "Distilled Wisdom", "Supreme Power", "Chromatic Resistance" }, consumable = true, cons = "flask", icon = "INV_Potion_62" },
	{ key = "food",   label = "Comida",        ids = {}, en = { "Well Fed" }, consumable = true, cons = "food", icon = "Spell_Misc_Food" },
}

-- Qué aporta cada clase a la composición (para el organizador).
-- Texto suelto = toda la clase; { text, specs } = sólo esas especializaciones.
D.CLASS_PROVIDES = {
	WARRIOR = { "Grito de batalla", "Armadura rota (Sunder)" },
	PALADIN = { "Bendiciones", "Auras", "Limpiar (veneno/enf./magia)" },
	HUNTER = { { text = "Aura de Tiro Certero", specs = { "mm" } }, "Disparo tranquilizante" },
	ROGUE = { "Patada (interrupción)" },
	PRIEST = { "Entereza", "Prot. Sombras", "Disipar magia", "Rezo de Temor (enanos)", { text = "Espíritu divino", specs = { "disc" } }, { text = "Abrazo vampírico", specs = { "shadow" } } },
	SHAMAN = { "Tótems (Furia del Viento, Fuerza de la Tierra...)", "Purgar", { text = "Marea de Maná", specs = { "resto" } } },
	MAGE = { "Intelecto Arcano", "Quitar maldición", "Agua y comida" },
	WARLOCK = { "Piedra de alma", "Piedras de salud", "Invocación", "Maldiciones" },
	DRUID = { "Don de lo Salvaje", "Renacer (rez en combate)", "Estimular", "Quitar maldición", { text = "Aura de lechúcico lunar", specs = { "balance" } }, { text = "Líder de la manada", specs = { "bear", "cat" } } },
}

-- Resuelve nombres localizados una sola vez.
function D.ResolveNames()
	local get = C_Spell and C_Spell.GetSpellName
	for _, b in ipairs(D.BUFFS) do
		b.names = {}
		for _, n in ipairs(b.en) do b.names[n] = true end
		if get then
			for _, id in ipairs(b.ids) do
				local n = H.Plain(get(id))
				if type(n) == "string" then b.names[n] = true end
			end
		end
		-- ícono: el del hechizo de grupo (el último de la lista) o el de respaldo
		local tex = C_Spell and C_Spell.GetSpellTexture and b.ids[#b.ids] and H.Plain(C_Spell.GetSpellTexture(b.ids[#b.ids]))
		b.tex = tex or ("Interface\\Icons\\" .. (b.icon or "INV_Misc_QuestionMark"))
	end
	D.CD_BY_NAME, D.CD_BY_KEY = {}, {}
	for _, c in ipairs(D.COOLDOWNS) do
		D.CD_BY_KEY[c.key] = c
		D.CD_BY_NAME[c.en] = c
		local n = get and H.Plain(get(c.id))
		if type(n) == "string" then
			c.name = n
			D.CD_BY_NAME[n] = c
		else
			c.name = c.en
		end
		for _, id in ipairs(c.ids or {}) do
			local rn = get and H.Plain(get(id))
			if type(rn) == "string" and not D.CD_BY_NAME[rn] then D.CD_BY_NAME[rn] = c end
		end
		c.icon = C_Spell and C_Spell.GetSpellTexture and H.Plain(C_Spell.GetSpellTexture(c.id)) or I .. "INV_Misc_QuestionMark"
		-- duración: la que vio este cliente en el propio personaje, o el enfriamiento base del juego
		c.base = c.base or c.cd
		local learned = H.db and H.db.cdDur and H.db.cdDur[c.key]
		if type(learned) == "number" and learned > 1 then
			c.cd = learned
		elseif GetSpellBaseCooldown then
			local ok, ms = pcall(GetSpellBaseCooldown, c.id)
			ms = ok and H.Plain(ms)
			if type(ms) == "number" and ms > 1500 then c.cd = math.floor(ms / 1000 + 0.5) end
		end
	end
end

-- Duración real vista en el propio personaje (fuera de combate); se recuerda.
function D.LearnCooldown(key, dur)
	local c = D.CD_BY_KEY and D.CD_BY_KEY[key]
	dur = tonumber(dur)
	if not c or not dur or dur <= 1.5 or not H.db then return end
	dur = math.floor(dur + 0.5)
	if c.cd == dur then return end
	H.db.cdDur = H.db.cdDur or {}
	H.db.cdDur[key] = dur
	c.cd = dur
end

-- Busca un cooldown a partir del spellID lanzado (cualquier rango).
function D.CooldownFromSpell(spellID)
	spellID = H.Plain(spellID)
	if not spellID or not D.CD_BY_NAME then return nil end
	local n = C_Spell and C_Spell.GetSpellName and H.Plain(C_Spell.GetSpellName(spellID))
	return n and D.CD_BY_NAME[n] or nil
end

-------------------------------------------------------------------------------
-- Consumibles. La misma lista (ids y nombres) está en GuildHub-Logs.html: si se cambia
-- una, cambiar la otra. Categoría por hechizo (el uso o el efecto que deja); lo que no
-- está en la lista se reconoce por el nombre, en inglés o en español.
-------------------------------------------------------------------------------
D.CONS_CATS = {
	{ key = "flask",     label = "Frasco" },
	{ key = "elixir",    label = "Elixires" },
	{ key = "food",      label = "Comida" },
	{ key = "weapon",    label = "Arma" },
	{ key = "hp",        label = "Vida" },
	{ key = "mana",      label = "Maná" },
	{ key = "prot",      label = "Protección" },
	{ key = "offense",   label = "Ofensivas" },
	{ key = "other",     label = "Otras pociones" },
	{ key = "explosive", label = "Explosivos" },
}
local CONS_IDS = {
	flask = { 17624, 17626, 17627, 17628, 17629 },
	elixir = { 2367, 2374, 3160, 3164, 3166, 3220, 3593, 7844, 8212, 11328, 11334, 11348, 11349, 11371, 11390, 11396, 11405, 11474,
		17535, 17537, 17538, 17539, 21920, 24361, 24363, 26276, 17038, 10667, 10668, 10669, 10692, 10693, 24382, 24383, 24417,
		16321, 16322, 16323, 16325, 16326, 16327, 16329, 25804, 16591, 16593, 16595 },
	food = { 18125, 18141, 18192, 18194, 18222, 19705, 19706, 19708, 19709, 19710, 19711, 22730, 24799, 24870, 25661, 25694, 25941 },
	weapon = { 25118, 25119, 25120, 25121, 25122, 25123, 28898, 16138, 16622, 22756, 28891 },
	hp = { 441, 2024, 4042, 17534, 22729, 23468, 23469, 23470, 23471, 23472, 23473, 23474, 23475, 23476, 23477 },
	mana = { 17530, 17531, 16666, 27869 },
	prot = { 3169, 4941, 6615, 7233, 7239, 7242, 7245, 7254, 11359, 11364, 17540, 17543, 17544, 17545, 17546, 17548, 17549, 17550, 24364 },
	offense = { 6612, 6613, 17528 },
	explosive = { 4068, 12543, 13241, 19769, 19821, 23063 },
	other = { 2379 },
}
D.CONS = {}
for cat, ids in pairs(CONS_IDS) do for _, id in ipairs(ids) do D.CONS[id] = cat end end
-- por nombre (en minúsculas; el orden importa: lo más específico primero)
local CONS_NAMES = {
	{ "flask", "flask" }, { "frasco", "flask" }, { "well fed", "food" }, { "bien alimentado", "food" },
	-- comidas cuyo beneficio no se llama "Bien alimentado" (en este servidor los números de
	-- hechizo de los consumibles cambiaron, así que hay que reconocerlas por el nombre)
	{ "increased agility", "food" }, { "increased intellect", "food" }, { "increased stamina", "food" },
	{ "mana regeneration", "food" }, { "blessed sunfruit", "food" },
	{ "agilidad aumentada", "food" }, { "intelecto aumentado", "food" }, { "aguante aumentado", "food" },
	{ "regeneración de maná", "food" }, { "fruta del sol bendita", "food" }, { "fruto del sol bendito", "food" },
	{ "elixir", "elixir" }, { "elíxir", "elixir" }, { "juju", "elixir" }, { "zanza", "elixir" },
	{ "wizard oil", "weapon" }, { "mana oil", "weapon" }, { "sharpening stone", "weapon" }, { "weightstone", "weapon" },
	{ "aceite de zahorí", "weapon" }, { "aceite de maná", "weapon" }, { "piedra de afilar", "weapon" }, { "piedra de peso", "weapon" },
	{ "healing potion", "hp" }, { "healthstone", "hp" }, { "rejuvenation potion", "hp" }, { "poción de sanación", "hp" }, { "piedra de salud", "hp" },
	{ "mana potion", "mana" }, { "restore mana", "mana" }, { "demonic rune", "mana" }, { "dark rune", "mana" },
	{ "poción de maná", "mana" }, { "runa demoníaca", "mana" }, { "runa oscura", "mana" },
	{ "protection potion", "prot" }, { "free action", "prot" }, { "stoneshield", "prot" }, { "poción de protección", "prot" }, { "acción libre", "prot" },
	{ "rage potion", "offense" }, { "poción de ira", "offense" },
	{ "sapper", "explosive" }, { "grenade", "explosive" }, { "dynamite", "explosive" },
	{ "zapador", "explosive" }, { "granada", "explosive" }, { "dinamita", "explosive" },
	{ "potion", "other" }, { "poción", "other" },
}
function D.ConsCat(id, name)
	local c = id and D.CONS[id]
	if c then return c end
	if type(name) ~= "string" or name == "" then return nil end
	local n = name:lower()
	for _, p in ipairs(CONS_NAMES) do
		if n:find(p[1], 1, true) then return p[2] end
	end
	return nil
end

H:On("GH_READY", function() D.ResolveNames() end)
H:On("GH_DB_READY", function() D.ResolveNames() end)
H.LT(D.CLASS_NAME); H.LT(D.ROLE_NAME); H.LT(D.SPECS); H.LT(D.PROFESSIONS); H.LT(D.CD_CAT_NAME); H.LT(D.BUFFS); H.LT(D.CLASS_PROVIDES); H.LT(D.CONS_CATS)
