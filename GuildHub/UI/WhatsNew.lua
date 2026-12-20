-- GuildHub :: ventana "Qué hay de nuevo": se abre una vez después de actualizar, con lo
-- principal de la versión. Después se vuelve a ver con /gh novedades.
local _, H = ...
local L = H.L
local UI = H.UI

local WN = {}
H.WhatsNew = WN

-- Lo más importante de cada versión (lo completo está en el CHANGELOG). Una línea por
-- novedad: "Título|Texto". La más nueva primero.
local NOTES = {
	{
		version = "1.3.9",
		es = {
			"Listas BiS|Botín → Listas BiS: armá tu lista con un buscador de unos 6.600 objetos, o importala desde WowSims. El gremio ve quién busca cada objeto.",
			"Tiradas más claras|Al lado de cada jugador se ve lo que tiene puesto en esa ranura y si el objeto es su BiS o una mejora.",
			"Herramientas de banda|Ordenadas en cinco pestañas, con auras de paladín (en rojo si dos repiten), tu propio rastreador de auras y abalorios. En Banda, el maná de los sanadores.",
			"Cooldowns con más datos|La duración real sale del juego, se suman defensivos, de daño e interrupciones, y se sabe de quienes no tienen GuildHub por sus auras y otros addons de uso común.",
			"Invocaciones y piedras de alma|Quién está lejos de la banda y si su invocación está en camino; y qué brujo le pone piedra a quién.",
			"Cartel de la derrota|Después de un wipe: quién sigue muerto o afuera, los últimos intentos en barras y botones de pull y descanso para el líder.",
			"Progreso como cuaderno|Cada jefe muestra una barra por intento agrupada por noche, la tendencia, qué termina los intentos y quién cae primero.",
			"Revisión de equipo|En el control de beneficios, la vista «Equipo» muestra quién tiene piezas sin encantar. /gh equipo",
			"Dónde se fue el tiempo|El resumen de la noche muestra cada intento en una franja, cuánto fue pelea, esperas, traslados y descansos, y las esperas más largas.",
			"Especializaciones al instante|GuildHub sabe la especialización de casi toda la banda y el gremio, aunque no tengan el addon.",
			"Temas|Ajustes → General: elegí el estilo de las ventanas. También hay modo de prueba para ubicar las ventanas sin estar en banda.",
			"Comandos en inglés|Todos los /gh también funcionan en inglés: /gh rolls, /gh trinkets, /gh guides…",
		},
		en = {
			"BiS lists|Loot → BiS lists: build your list with a search over about 6,600 items, or import it from WowSims. The guild sees who wants each item.",
			"Clearer rolls|Next to each player you see what they wear in that slot and whether the item is their BiS or an upgrade.",
			"Raid tools|Sorted into five tabs, with paladin auras (red when two repeat), your own aura tracker and trinkets. Under Raid, healer mana.",
			"Cooldowns with more data|The real duration comes from the game, defensive, damage and interrupt cooldowns were added, and players without GuildHub are known through their auras and other common addons.",
			"Summons and soulstones|Who is away from the raid and whether their summon is on its way; and which warlock soulstones whom.",
			"Wipe card|After a wipe: who is still dead or outside, the last attempts as bars and pull and break buttons for the leader.",
			"Progress as a notebook|Each boss shows one bar per attempt grouped by night, the trend, what ends the attempts and who falls first.",
			"Gear check|In the buff check, the \"Gear\" view shows who has unenchanted pieces. /gh gear",
			"Where the time went|The night summary shows every attempt on a strip, how much was fighting, waiting, travel and breaks, and the longest waits.",
			"Specs right away|GuildHub knows the spec of almost the whole raid and guild, even without the addon.",
			"Themes|Settings → General: pick the window style. There is also a test mode to place the windows without a raid.",
			"English commands|Every /gh command also works in English: /gh rolls, /gh trinkets, /gh guides…",
		},
	},
}

local win

local function Build()
	local w = UI.Window("GuildHubWhatsNew", L("Qué hay de nuevo"), 560, 470)
	w:SetFrameStrata("DIALOG")
	w.icon:SetTexture("Interface\\Icons\\INV_Misc_Note_06")
	w.head = UI.Text(w, "GameFontNormalLarge", "")
	w.head:SetPoint("TOPLEFT", 16, -42)
	w.scroll = UI.ScrollText(w, "GameFontHighlight")
	w.scroll:SetPoint("TOPLEFT", 16, -70); w.scroll:SetPoint("BOTTOMRIGHT", -16, 48)
	local ok = UI.Button(w, L("Entendido"), 140, 26, function() w:Hide() end)
	ok:SetPoint("BOTTOMRIGHT", -14, 12)
	local log = UI.Text(w, "GameFontDisableSmall", L("La lista completa de cambios está en la página del addon."))
	log:SetPoint("BOTTOMLEFT", 16, 18)
	w:HookScript("OnHide", function() if H.db then H.db.seenVersion = H.version end end)
	return w
end

local function Text(n)
	local list = (H.lang == "en" and n.en) or n.es
	local out = {}
	for _, line in ipairs(list) do
		local title, body = line:match("^(.-)|(.*)$")
		out[#out + 1] = ("|cffffd100%s|r\n%s"):format(title or line, body or "")
	end
	return table.concat(out, "\n\n")
end

function WN.Show()
	local n = NOTES[1]
	if not n then return end
	win = win or Build()
	win.head:SetText((L("GuildHub %s")):format(n.version))
	win.scroll:SetText(Text(n))
	win:Show()
end

-- Una vez por versión. Quien recién instala ve la bienvenida, no esto.
H:On("GH_READY", function()
	C_Timer.After(6, function()
		if not H.db or H.db.seenVersion == H.version then return end
		local fresh = H.db.seenVersion == nil and not (H.db.guilds and next(H.db.guilds))
		if fresh or not NOTES[1] or NOTES[1].version ~= H.version then
			H.db.seenVersion = H.version
			return
		end
		if InCombatLockdown() then
			H:On("PLAYER_REGEN_ENABLED", function() if H.db.seenVersion ~= H.version then WN.Show() end end)
		else
			WN.Show()
		end
	end)
end)
