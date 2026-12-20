-- GuildHub :: tutorial de cada sección
-- Botón «Tutorial» abajo a la derecha de la ventana: explica la sección abierta paso a paso
-- y resalta la parte de la que habla cada paso. La primera vez que se entra a cada sección
-- se ofrece solo; se puede saltar y desactivar.
local _, H = ...
local L = H.L
local UI = H.UI

local T = {}
H.Tutorial = T

-- [página] = { { título, texto, function(f) return desde, hasta end }, ... }
local STEPS = {
	home = {
		{ "Inicio", "El tablón del gremio: anuncios, próximos eventos, tu perfil, quién está conectado por rol, el mensaje del día, cumpleaños y ausencias." },
		{ "Anuncios", "Los anuncios del gremio, el más nuevo arriba. Los oficiales los crean con «+ Nuevo anuncio».", function(f) return f.posts end },
		{ "Encuestas", "Votá en las encuestas del gremio y mirá el resultado en vivo. El número indica cuántas te faltan votar.", function(f) return f.pollBtn end },
		{ "Panel derecho", "Próximos eventos (clic para inscribirte), tu perfil, conectados por rol, mensaje del día, cumpleaños y ausencias.", function(f) return f.meText, f.social end },
	},
	members = {
		{ "Miembros", "Todo el gremio con clase, especialización, profesiones y estado. Clic derecho en un nombre: susurrar, invitar, ver su ficha o expulsar (si tu rango puede)." },
		{ "Lista", "Pasá el mouse por un miembro para ver su nota de oficial, cumpleaños, ausencias y bloqueos de banda.", function(f) return f.list end },
		{ "Composición", "Cuántos hay de cada clase y rol en el gremio.", function(f) return f.chart end },
	},
	profile = {
		{ "Mi perfil", "Lo que el gremio ve de vos: especializaciones, personaje principal, nota, cumpleaños y profesiones." },
		{ "Especializaciones", "Tu especialización principal y la secundaria: se usan para la composición de los cores y las inscripciones.", function(f) return f.main, f.off end },
		{ "Alters", "Si es un alter, escribí el principal o tocá «Mis personajes» para elegirlo entre los de tu cuenta.", function(f) return f.alt end },
		{ "Nota y cumpleaños", "Una nota pública (horarios, disponibilidad) y tu cumpleaños, que el gremio ve en Inicio.", function(f) return f.note, f.bMonth end },
	},
	registry = {
		{ "Registro", "Historial del gremio: ingresos, bajas, ascensos y cambios de rango." },
		{ "Historial", "Buscá por nombre o filtrá por tipo de cambio.", function(f) return f.search, f.log end },
		{ "Inactividad", "Última conexión de cada persona. Clic derecho para susurrar o expulsar.", function(f) return f.ina end },
		{ "Lista negra", "Personas que el gremio no quiere invitar, con motivo. GuildHub te avisa si te cruzás con alguien de la lista.", function(f) return f.banName, f.bans end },
	},
	crafters = {
		{ "Artesanos", "Quién del gremio fabrica cada cosa. Las recetas se comparten solas al abrir la ventana de cada profesión." },
		{ "Profesiones", "Cuántos miembros tienen cada profesión. Clic en una barra para filtrar la lista.", function(f) return f.cover end },
		{ "Buscar", "Buscá un objeto o un fabricante, filtrá por profesión o por conectados y elegí el orden (por ejemplo, por ganancia).", function(f) return f.search, f.sortD end },
		{ "Recetas", "Clic: susurrar al primer fabricante conectado. Clic derecho: materiales a la lista de compras, hacer un pedido o ver el historial de precio. A la derecha, la ganancia estimada.", function(f) return f.list end },
		{ "Lista de compras y pedidos", "La lista de compras junta los materiales con lo que te falta. En «Pedidos» pedís algo a los artesanos o tomás un pedido que puedas fabricar.", function(f) return f.shopBtn, f.ordBtn end },
	},
	calendar = {
		{ "Calendario", "Los eventos del gremio. Clic en un día para ver sus eventos e inscribirte (asisto, tarde, tentativo, no voy)." },
		{ "Crear y avisar", "Los oficiales crean eventos con «+ Nuevo evento». Con «Avisar ausencia» cargás los días que no vas a estar: lo ve todo el gremio.", function(f) return f.newEv, f.awayBtn end },
		{ "Evento", "El detalle del evento elegido: horario, descripción, cuenta regresiva e inscriptos.", function(f) return f.evTitle, f.signList end },
	},
	rosters = {
		{ "Cores", "Los equipos de banda del gremio. Elegí un core de la lista para ver su ficha, integrantes, asignaciones y reclutamiento." },
		{ "Pestañas del core", "Ficha: descripción, días y reglas. Integrantes: quién está y con qué rol. Asignaciones: tareas, cooldowns, interrupciones y mapa por jefe. Reclutar: mensajes con lo que le falta al core.", function(f) return f.tabs and f.tabs[1], f.tabs and f.tabs[#f.tabs] end },
		{ "Composición", "Roles, clases, beneficios y cooldowns del core (planificado o el de la banda actual), y quién está bloqueado esta semana.", function(f) return f.compText end },
		{ "Armar la banda", "Invitar a todo el core, ordenar los grupos y avisar por susurro a los que faltan.", function(f) return f.invBtn, f.whisperBtn end },
	},
	raidtools = {
		{ "Herramientas", "Herramientas para la banda, en pestañas." },
		{ "Pestañas", "Cinco pestañas: Cooldowns (y piedras de alma), Banda (beneficios, equipo, maná de sanadores e invocaciones), Auras (de paladín, el rastreador de auras y abalorios), Antes del pull (consumibles y marcas) y Auto-invitar. Cada pestaña tiene varias secciones: se recorren con la rueda del mouse.", function(f) return f.tabs and f.tabs[1], f.tabs and f.tabs[#f.tabs] end },
		{ "Atajos", "/gh cd (cooldowns), /gh buffs (beneficios), /gh pre (consumibles antes del pull) y /gh dados (tiradas)." },
	},
	progress = {
		{ "Progreso", "El cuaderno de cada jefe: intentos, noches, el mejor intento, la tendencia, qué termina los intentos y quién cae primero." },
		{ "Filtros", "Elegí el core y el alcance.", function(f) return f.core, f.scope end },
		{ "Jefes", "Clic en un jefe para ver su cuaderno.", function(f) return f.list end },
		{ "Intentos", "Una barra por intento, agrupadas por noche: cuánto se le bajó al jefe (o cuánto duró, hasta la primera victoria). La línea dorada es el mejor hasta ese momento. Pasá el mouse para ver el detalle y hacé clic para abrir su registro.", function(f) return f.chart end },
		{ "Discord", "Copia un resumen de 6 a 8 líneas listo para pegar.", function(f) return f.copy end },
	},
	loot = {
		{ "Botín", "Todo lo que se repartió en las bandas, con filtros por core, calidad, días y alcance." },
		{ "Filtros", "Buscá un objeto o un jugador y acotá la lista.", function(f) return f.search, f.dScope end },
		{ "Pestañas", "Reservas: las listas de reservas de botín. Listas BiS: lo que busca cada uno, compartido con el gremio. Historial: cada objeto entregado. Arriba a la derecha se abre la ventana de tiradas para el que reparte. Las opciones de tiradas y del consejo de botín están en Ajustes.", function(f) return f.tabs and f.tabs[1], f.tabs and f.tabs[#f.tabs] end },
		{ "Consejo de botín", "El que reparte arma una sesión con los objetos (al abrir el cadáver o desde sus bolsas). Cada uno elige qué quiere de cada objeto; lo reservado se responde solo con «Reservado». El consejo vota y el que reparte entrega. Se abre con /gh consejo o con una tecla (Opciones > Atajos > GuildHub)." },
	},
	bank = {
		{ "Banco", "Movimientos, contenido y oro del banco del gremio. Se actualiza cuando alguien con GuildHub abre el banco." },
		{ "Vistas", "Cambiá entre movimientos y contenido, y filtrá por tipo, pestaña o nombre.", function(f) return f.bLedger, f.search end },
		{ "Oro y miembros", "El oro del banco en el tiempo y quién depositó o retiró más.", function(f) return f.gold, f.members end },
	},
	guides = {
		{ "Guías de jefes", "Cada jefe de las bandas del servidor: qué hacer por rol, sus habilidades, su botín y el mapa de la sala." },
		{ "Jefes", "Elegí un jefe de la lista. Los que están en gris todavía no tienen guía.", function(f) return f.list end },
		{ "Pestañas", "Guía: modelo del jefe y qué hacer (pasá el mouse por una habilidad para ver su descripción). Botín: probabilidad conocida y lo que sacó la guild. Mapa: la sala del jefe.", function(f) return f.tabs and f.tabs[#f.tabs], f.tabs and f.tabs[1] end },
		{ "Avisos", "Al entrar a una banda o al marcar a un jefe aparece un aviso para abrir su guía. Se apaga desde acá. También se abre con /gh guia.", function(f) return f.auto end },
	},
	auction = {
		{ "Subasta del gremio", "Precios de la casa de subastas que ve cualquiera del gremio con GuildHub al buscar o escanear." },
		{ "Escanear", "Con la casa de subastas abierta, «Escanear subasta» lee todos los precios publicados y los comparte con el gremio. El mismo botón aparece abajo a la derecha en la ventana de la subasta.", function(f) return f.scanBtn end },
		{ "Filtros", "Nombre, nivel, rareza, antigüedad del precio y categorías con sus subcategorías (por ejemplo Armadura > Malla > Cabeza), como en la subasta del juego.", function(f) return f.search, f.age end },
		{ "Precios", "Clic: buscar en la subasta abierta. Clic derecho: lista de compras, historial de precio, alerta de precio o pedirlo a un artesano.", function(f) return f.list end },
		{ "Alertas y compras", "Tus alertas de precio te avisan cuando alguien ve un objeto por debajo de tu límite. La lista de compras junta lo que querés comprar.", function(f) return f.alertBtn, f.shopBtn end },
	},
	fame = {
		{ "Fama", "Rankings del gremio: nivel de objeto, botín, asistencia, DPS y más." },
		{ "Qué comparar", "Elegí la estadística, cómo se calcula, el período y qué intentos cuentan.", function(f) return f.stat, f.period end },
		{ "Logros y medallas", "Medallas de bronce, plata y oro por jefe según la velocidad, logros de cada jugador con niveles, estadísticas, logros que crean los oficiales y el historial de todo lo conseguido.", function(f) return f.achBtn end },
	},
	settings = {
		{ "Ajustes", "Todo lo que se puede configurar, ordenado por tema. Cada opción tiene su explicación debajo." },
		{ "Categorías", "General (idioma, escala, minimapa), Avisos y anuncios, Carteles de objetos, Banda y botín, Consejo de botín, Gremio (permisos y Discord) y Datos.", function(f) return f.catBtns and f.catBtns[1], f.catBtns and f.catBtns[#f.catBtns] end },
	},
}
for _, list in pairs(STEPS) do H.LT(list) end

local win, mark
local function DB()
	H.db.tutorial = H.db.tutorial or { seen = {} }
	H.db.tutorial.seen = H.db.tutorial.seen or {}
	return H.db.tutorial
end

local function Visible(x) return x and type(x) == "table" and x.IsVisible and x:IsVisible() end

local function ShowStep(i)
	local w = win
	local steps = STEPS[w.key]
	w.i = i
	local s = steps[i]
	w.stepTitle:SetText(s[1])
	w.body:SetText(s[2])
	w.count:SetText(("%d / %d"):format(i, #steps))
	w.prev:SetEnabled(i > 1)
	w.next:SetText(i == #steps and L("¡Listo!") or L("Siguiente"))
	mark:ClearAllPoints()
	local a, b
	if s[3] then
		local ok, x, y = pcall(s[3], w.page)
		if ok then a, b = x, y end
	end
	if Visible(a) then
		b = Visible(b) and b or a
		mark:SetPoint("TOPLEFT", a, "TOPLEFT", -4, 4)
		mark:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 4, -4)
		mark:Show()
	else
		mark:Hide()
	end
end

local function Build()
	local w = UI.Window("GuildHubTutorial", L("Tutorial"), 420, 290)
	w:SetFrameStrata("DIALOG")
	w.icon:SetTexture("Interface\\Icons\\INV_Misc_Book_09")
	w.stepTitle = UI.Text(w, "GameFontNormalLarge"); w.stepTitle:SetPoint("TOPLEFT", 14, -42)
	w.body = UI.Text(w, "GameFontHighlight"); w.body:SetPoint("TOPLEFT", 14, -68); w.body:SetPoint("RIGHT", -14, 0)
	w.body:SetJustifyH("LEFT"); w.body:SetJustifyV("TOP"); w.body:SetSpacing(2)
	w.count = UI.Text(w, "GameFontDisableSmall"); w.count:SetPoint("BOTTOMLEFT", 14, 18)
	w.next = UI.Button(w, L("Siguiente"), 90, 22, function()
		if w.i < #STEPS[w.key] then ShowStep(w.i + 1) else w:Hide() end
	end)
	w.next:SetPoint("BOTTOMRIGHT", -12, 12)
	w.prev = UI.Button(w, L("Anterior"), 90, 22, function() if w.i > 1 then ShowStep(w.i - 1) end end)
	w.prev:SetPoint("RIGHT", w.next, "LEFT", -6, 0)
	w.skip = UI.Button(w, L("Saltar"), 80, 22, function() w:Hide() end, L("Cierra el tutorial. Lo volvés a abrir con el botón «Tutorial»."))
	w.skip:SetPoint("RIGHT", w.prev, "LEFT", -6, 0)

	mark = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
	mark:SetFrameStrata("DIALOG")
	mark:SetBackdrop({ edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 2 })
	mark:SetBackdropBorderColor(UI.ACCENT[1], UI.ACCENT[2], UI.ACCENT[3], 1)
	mark:EnableMouse(false)
	local acc = 0
	mark:SetScript("OnUpdate", function(self, e) acc = acc + e; self:SetAlpha(0.55 + 0.45 * math.abs(math.sin(acc * 3))) end)
	mark:Hide()
	w:HookScript("OnHide", function() mark:Hide() end)
	local main = _G.GuildHubMainFrame
	if main then main:HookScript("OnHide", function() w:Hide() end) end
	return w
end

function T.Has(key) return STEPS[key] ~= nil or (key == "analysis" and H.AnalysisGuide ~= nil) end

-- Abre el tutorial de una sección (la abierta si no se indica).
function T.Open(key)
	key = key or (H.db.ui and H.db.ui.page)
	DB().seen[key or "?"] = true
	if key == "analysis" and H.AnalysisGuide then H.AnalysisGuide() return end
	if not STEPS[key] then H.Print(L("Esta sección no tiene tutorial.")) return end
	win = win or Build()
	win.key = key
	win.page = UI.PageFrame and UI.PageFrame(key)
	win:ClearAllPoints()
	local main = _G.GuildHubMainFrame
	if main and main:IsShown() then win:SetPoint("TOPLEFT", main, "TOPRIGHT", 10, 0) else win:SetPoint("CENTER") end
	win:Show()
	win:Raise()
	ShowStep(1)
end

-- Sólo se abre con el botón «Tutorial»; al cambiar de sección se cierra.
hooksecurefunc(UI, "ShowPage", function()
	local key = H.db.ui and H.db.ui.page
	if win and win:IsShown() and win.key ~= key then win:Hide() end
end)
