# GuildHub — Changelog

## 1.3.9

### Español

- **Listas BiS** (Botín → Listas BiS): cada uno arma su lista de objetos BiS o de mejora con un buscador por nombre. Se comparte con el gremio, en el cartel de cada objeto se ve quién lo busca y se marca a quien ya lo recibió. La lista del gremio se filtra por objeto, jugador, especialización o rol, y por los de tu banda.
- **Buscador de objetos** (listas BiS y reserva manual): busca en unos 6.600 objetos de mazmorras, bandas, conjuntos, JcJ y reputaciones aunque nunca los hayas visto, con las palabras en cualquier orden y sin importar tildes; muestra la ranura y se maneja con flechas y Enter. En la reserva manual el jugador se elige de la banda con un clic.
- **Exportar a WowSims** (Mi perfil): tu equipo, encantamientos, talentos y profesiones listos para pegar en el simulador.
- **Importar lista BiS desde WowSims**: pegás el equipo exportado del simulador (JSON) y la lista se arma sola.
- **Tiradas**: al lado de cada jugador se ve lo que tiene puesto en esa ranura (pasá el mouse para ver el objeto) y si el objeto es su BiS o una mejora. El consejo de botín y el anuncio de botín también muestran quién lo tiene como BiS.
- **Ventana de abalorios** (Herramientas → Abalorios, o `/gh abalorios` / `/gh trinkets`): tus dos abalorios con su enfriamiento, se mueve y se agranda o achica; clic para usarlos, clic derecho para cambiarlos por otro de las bolsas (en combate se cambia al salir).
- **Comandos en inglés**: todos los comandos de /gh también funcionan en inglés (/gh rolls, /gh trinkets, /gh guides, /gh council, /gh members…), y con el juego en inglés la ayuda los muestra así.
- **Cooldowns de banda con más datos**: fuera de combate se detectan los cooldowns que dejan un aura con su lanzador (piedra de alma, Estimular, Infusión de poder, Custodia contra el miedo…), también de quienes no tienen GuildHub. Los cooldowns de talento (Último recurso, Tótem Marea de Maná, Infusión de poder, Bloque de hielo) aparecen según la especialización del jugador, sin esperar a verlo usarlos.
- **Especializaciones al instante**: GuildHub lee la especialización que comparten otros addons de uso común, así sabe la de la mayoría de la banda y del gremio aunque no tengan GuildHub ni se los haya inspeccionado.
- **Cooldowns con la duración real**: la duración se toma del juego (Forever acorta varios), se reconocen todos los rangos, la piedra de alma se lee del objeto y se corrigió Custodia contra el miedo. Además se lee el estado que mandan otros addons de cooldowns de uso común, así se sabe de quienes no tienen GuildHub. Se sumaron defensivos, de daño e interrupciones (Muro de escudo, Deseo de muerte, Poder Arcano, Subidón de adrenalina, Patada, Contrahechizo…), apagados de entrada: se prenden en «Elegir cooldowns».
- **Maná de sanadores** (Herramientas → Cooldowns, o `/gh mana`): una barra por cada uno que eligió sanador en el chequeo de rol, que se sigue viendo en combate.
- **Rastreador de auras** (Herramientas → Auras, o `/gh auras`): elegís qué beneficios o perjuicios vigilar en vos, tu objetivo, tu foco o todo el grupo (cuántos la tienen y a quién le falta), con su tiempo y acumulaciones.
- **Auras de paladín** (Herramientas → Auras, o `/gh paladin`): qué aura tiene puesta cada paladín, en rojo si dos tienen la misma, con un botón para anunciarlo. Se prende y apaga desde la pestaña y se abre sola en banda con dos paladines o más.
- **Herramientas en 5 pestañas**: Cooldowns (con las piedras de alma), Banda (beneficios, equipo, maná de sanadores e invocaciones), Auras (auras de paladín, rastreador de auras y abalorios), Antes del pull (consumibles y marcas) y Auto-invitar. Cada pestaña tiene secciones que se recorren con la rueda del mouse.
- **Ocultar la barra lateral de banda del juego** (Ajustes → Banda y botín): en grupo y en banda, dentro y fuera de combate.
- **Ocultar el seguimiento de misiones** (Ajustes → Banda y botín): dentro de bandas y mazmorras; vuelve solo al salir.
- **Menos tirones en banda**: la lista del gremio ya no se rehace en combate ni más de una vez por minuto en una banda; el control de muertes, los lanzamientos y la lectura de auras de la banda trabajan mucho menos y en tandas chicas.
- **Tamaño de íconos y letra** en las ventanas de cooldowns, maná de sanadores, rastreador de auras y auras de paladín: dos deslizadores en la configuración de cada una (en «Auto» se acomodan solos a la ventana, como antes).
- En la ventana de tiradas, las marcas (BiS, mejora, reservó, ya ganó…) ahora son etiquetas de color.
- **Detalles de diseño**: pestañas con marca de color, buscadores con lupa y texto guía, borde de color al escribir, avisos flotantes que se desvanecen solos, y bordes de los cuadros de texto que ya no se cortan con cualquier escala.
- Las auras ya no se ven oscuras al recién ponerse, y los abalorios sólo se ven en gris mientras están en enfriamiento.
- La ventana de cooldowns de banda muestra a quién tiene la piedra de alma de cada brujo.
- **Invocaciones** (Herramientas → Beneficios, o `/gh invocar`): quién está en otra zona o desconectado y si su invocación está en camino, aceptada o rechazada, con un botón para anunciar quiénes faltan. Al entrar a la banda se abre sola si falta gente (se apaga ahí mismo).
- **Piedras de alma** (Herramientas → Cooldowns, o `/gh piedras`): qué brujo le pone piedra a quién, con reparto automático entre los sanadores y anuncio en la banda (a los brujos con GuildHub les llega su asignación). La ventana muestra si el elegido la tiene y cuánto le falta a la piedra del brujo; en el chequeo de listos avisa a quién le falta.
- **Dónde se fue el tiempo** (Resumen de la noche): una franja con cada intento y las esperas entre ellos, el tiempo de pelea, entre intentos, traslados y descansos, los intentos por hora, la comparación con tus últimas noches y las cinco esperas más largas.
- **Modo de prueba** (Herramientas, o `/gh prueba`): llena las ventanas de cooldowns, maná y auras con jugadores inventados para ubicarlas sin estar en banda. Se apaga al entrar en combate.
- **Temas** (Ajustes → General): Clásico, Moderno, Escarlata y Grafito, algunos con esquinas redondeadas. Además, sombras más suaves, fundido al abrir ventanas y páginas (se apaga en Ajustes) y resaltado del color del tema.
- **Qué hay de nuevo**: al actualizar, una ventana cuenta lo más importante de la versión. Se vuelve a abrir desde Ajustes → General o con `/gh novedades`.
- **Revisión de equipo** (en la ventana del control de beneficios, botón «Equipo», o `/gh equipo`): una fila por jugador con su nivel de objeto y las piezas que se encantan, en verde si están encantadas, en rojo si no y con «?» si no hay datos. Con la vista abierta y fuera de combate se inspecciona de a uno a los que faltan. El líder o un asistente puede anunciar los faltantes.
- **Cartel de la derrota en vivo**: después de un wipe, la ventana del jefe muestra cuánto pasó desde la derrota, quién sigue muerto, desconectado o fuera de la instancia, los últimos 8 intentos en barras, la primera muerte y, para el líder y los asistentes, «Pull en 10» y «Descanso 5 min». Las victorias quedan como antes.
- **Progreso como cuaderno**: la vista de cada jefe muestra intentos, tiempo en el jefe, noches, el mejor intento y cuántos van desde él; una barra por intento agrupada por noche (cuánto se le bajó al jefe, con la línea del mejor hasta ese momento; clic para abrir el registro); la tendencia de los últimos 5; qué habilidad termina los intentos; quién cae primero; cada noche, y un botón para copiar el resumen para Discord.
- Las secciones con texto largo ya no vuelven arriba solas cuando llegan datos del gremio.
- **Ajustes renovados**: ordenados por tema (General, Avisos y anuncios, Carteles de objetos, Banda y botín, Gremio, Datos), cada opción con su explicación, y opciones nuevas para elegir qué se muestra en los carteles y apagar la inspección automática.

### English

- **BiS lists** (Loot → BiS lists): everyone builds their list of BiS or upgrade items with a search by name. It is shared with the guild, each item tooltip shows who wants it, and those who already got it are marked. The guild list can be filtered by item, player, spec or role, and by your raid.
- **Item search** (BiS lists and manual reserves): searches about 6,600 dungeon, raid, set, PvP and reputation items even if you never saw them, words in any order; shows the slot and works with arrow keys and Enter. In manual reserves the player can be picked from the raid with one click.
- **Export to WowSims** (My profile): your gear, enchants, talents and professions ready to paste into the simulator.
- **Import BiS list from WowSims**: paste the gear exported from the simulator (JSON) and the list builds itself.
- **Rolls**: next to each player you see what they have equipped in that slot (hover to see the item) and whether the item is their BiS or an upgrade. The loot council and the loot announcement also show who has it as BiS.
- **Trinket window** (Tools → Trinkets, or `/gh trinkets`): your two trinkets with their cooldowns, movable and resizable; click to use, right-click to swap for another from your bags (in combat it swaps when combat ends).
- **English commands**: every /gh command also works in English (/gh rolls, /gh trinkets, /gh guides, /gh council, /gh members…), and with an English client the help shows them that way.
- **Raid cooldowns with more data**: out of combat, cooldowns that leave an aura with their caster (Soulstone, Innervate, Power Infusion, Fear Ward…) are detected, also for players without GuildHub. Talent cooldowns (Last Stand, Mana Tide Totem, Power Infusion, Ice Block) show up based on the player's spec, without waiting to see them used.
- **Specs right away**: GuildHub reads the spec that other common addons share, so it knows most of the raid's and guild's specs even without GuildHub or an inspection.
- **Cooldowns with their real duration**: the duration comes from the game (Forever shortens several), every rank is recognised, Soulstone is read from the item and Fear Ward was fixed. It also reads the state that other common cooldown addons send, so it knows about players without GuildHub. Defensive, damage and interrupt cooldowns were added (Shield Wall, Death Wish, Arcane Power, Adrenaline Rush, Kick, Counterspell…), off by default: turn them on in "Choose cooldowns".
- **Healer mana** (Tools → Cooldowns, or `/gh mana`): one bar for everyone who picked healer in the role check, still visible in combat.
- **Aura tracker** (Tools → Auras, or `/gh auras`): choose which buffs or debuffs to watch on you, your target, your focus or the whole group (how many have it and who is missing it), with timer and stacks.
- **Paladin auras** (Tools → Auras, or `/gh paladin`): which aura each paladin has on, in red when two have the same one, with an announce button. Toggle it from the tab; it opens by itself in raids with two or more paladins.
- **Tools in 5 tabs**: Cooldowns (with soulstones), Raid (buffs, gear, healer mana and summons), Auras (paladin auras, aura tracker and trinkets), Before the pull (consumables and marks) and Auto-invite. Each tab has sections you scroll through with the mouse wheel.
- **Hide the game's raid side bar** (Settings → Raid & loot): in groups and raids, in and out of combat.
- **Hide the quest tracker** (Settings → Raid & loot): inside raids and dungeons; it comes back by itself when you leave.
- **Less stutter in raids**: the guild list is no longer rebuilt in combat or more than once a minute in a raid; death checks, cast detection and the raid aura scan do much less work and in small batches.
- **Icon and font size** in the cooldown, healer mana, aura tracker and paladin aura windows: two sliders in each one's settings (on "Auto" they size themselves to the window, as before).
- In the roll window, the marks (BiS, upgrade, reserved, already won…) are now coloured badges.
- **Design touches**: tabs with a colour marker, search boxes with a magnifier and hint text, a coloured border while typing, floating notices that fade by themselves, and text box borders that no longer get cut at any UI scale.
- Auras no longer look dark right after being placed, and trinkets are only greyed out while on cooldown.
- The raid cooldown window shows who holds each warlock's soulstone.
- **Summons** (Tools → Buffs, or `/gh summon`): who is in another zone or offline and whether their summon is pending, accepted or declined, with a button to announce who is missing. It opens by itself on entering the raid if people are missing (turn it off right there).
- **Soulstones** (Tools → Cooldowns, or `/gh soulstones`): which warlock soulstones whom, with auto-assignment among the healers and a raid announcement (warlocks with GuildHub receive their assignment). The window shows whether the chosen player has it and how long until the warlock's stone is ready; on ready check it warns who is missing it.
- **Where the time went** (Night summary): a strip with every attempt and the waits between them, the time spent fighting, between attempts, travelling and on breaks, attempts per hour, a comparison with your last nights and the five longest waits.
- **Test mode** (Tools, or `/gh test`): fills the cooldown, mana and aura windows with made-up players so you can place them without a raid. Turns off when you enter combat.
- **Themes** (Settings → General): Classic, Modern, Scarlet and Graphite, some with rounded corners. Also softer shadows, a fade when windows and pages open (can be turned off in Settings) and highlights in the theme color.
- **What's new**: after an update, a window tells you the highlights of the version. Open it again from Settings → General or with `/gh whatsnew`.
- **Gear check** (in the buff check window, "Gear" button, or `/gh gear`): one row per player with their item level and the pieces that can be enchanted, green when enchanted, red when not and "?" without data. With the view open and out of combat, missing players are inspected one at a time. The leader or an assistant can announce what is missing.
- **Live wipe card**: after a wipe, the boss window shows how long since the wipe, who is still dead, offline or outside the instance, the last 8 attempts as bars, the first death and, for the leader and assistants, "Pull in 10" and "Break 5 min". Kills stay as before.
- **Progress as a notebook**: each boss's view shows attempts, time on the boss, nights, the best attempt and how many since; one bar per attempt grouped by night (how much of the boss was taken down, with a line for the best so far; click to open the log); the trend of the last 5; which ability ends the attempts; who falls first; each night, and a button to copy the summary for Discord.
- Sections with long text no longer jump back to the top when guild data arrives.
- **New settings**: sorted by topic (General, Alerts and announcements, Item tooltips, Raid and loot, Guild, Data), every option with its explanation, plus new options to choose what tooltips show and to turn off automatic inspection.

## 1.3.8

### Español

- **Guías de jefes** (sección nueva, `/gh guia`): cada jefe de Hyjal, Barrow Deeps y Onyxia con su modelo 3D, qué hacer por rol, sus habilidades con ícono y descripción del juego, el mapa de la sala y su botín. Al entrar a la banda o al marcar a un jefe aparece un aviso para abrir su guía (se apaga desde la sección).
- **Botín de cada jefe**: la lista de épicos que puede soltar, con la probabilidad conocida y lo que ya sacó la guild.
- **Entregar desde las tiradas**: el maestro despojador tiene un botón «Entregar» en cada jugador. Siempre pide confirmación y entrega una copia por clic.
- **Especialización de la gente sin addon**: se calcula la principal y la secundaria con sus talentos, y se ve en Miembros, en la ficha y en los cores.
- **Inspección suave**: fuera de combate, GuildHub inspecciona de a uno a los miembros del gremio de tu banda o grupo que no comparten sus datos, y los comparte con el gremio.
- **Reservas más claras**: el cartel de cada objeto muestra quién lo reservó con el color de su clase, su especialización, cuántas veces y su nota.
- **Reservas para asistentes**: el líder y los asistentes de la banda pueden gestionar las reservas aunque no sean oficiales del gremio. La lista activa se manda a toda la banda. Al salir del grupo la lista ya no se borra sola.
- **Tiradas solo con /rw**: la ventana de tiradas se abre sola únicamente cuando el líder, un asistente o el maestro despojador anuncia el objeto con aviso de banda (/rw).
- **Buscador de la subasta**: buscar por nombre funciona sin tener que filtrar antes.
- **Aviso de muertes**: cada vez que muere alguien en la banda, todos los que tienen GuildHub lo ven en pantalla, y uno solo lo anuncia en el chat de banda. Las muertes seguidas van en un mismo mensaje y nunca se repite (se apaga en Ajustes).
- **Anuncio del botín**: al abrir el cadáver, el maestro despojador anuncia en la banda qué soltó y quién reservó cada objeto, una sola vez por cadáver.
- El historial de precios de la subasta borra lo de más de 60 días también de objetos que ya no aparecen.

### English

- **Boss guides** (new section, `/gh guide`): every boss of Hyjal, Barrow Deeps and Onyxia with its 3D model, what to do by role, its abilities with icon and in-game description, the room map and its loot. When you enter the raid or target a boss, an alert offers to open its guide (turn it off from the section).
- **Loot of each boss**: the epics it can drop, with the known chance and what the guild already got.
- **Award from the roll window**: the master looter has an "Award" button on each player. It always asks for confirmation and gives one copy per click.
- **Spec of players without the addon**: main and off spec are worked out from their talents and shown in Members, on the member card and in the cores.
- **Gentle inspection**: out of combat, GuildHub inspects one at a time the guild members in your raid or group who don't share their data, and shares it with the guild.
- **Clearer reserves**: each item's tooltip shows who reserved it in class color, their spec, how many times and their note.
- **Reserves for assistants**: the raid leader and assistants can manage reserves even if they are not guild officers. The active list is sent to the whole raid. Leaving the group no longer deletes the list.
- **Rolls only with /rw**: the roll window only opens by itself when the leader, an assistant or the master looter announces the item with a raid warning (/rw).
- **Auction search**: searching by name works without filtering first.
- **Death alerts**: whenever someone in the raid dies, everyone with GuildHub sees it on screen, and only one of them announces it in raid chat. Deaths close together go in one message and it is never repeated (turn it off in Settings).
- **Loot announcement**: when the corpse is opened, the master looter announces in raid chat what dropped and who reserved each item, once per corpse.
- Auction price history now drops entries older than 60 days, also for items that no longer show up.

## 1.3.7

### Español

- **Consumibles antes del pull**: los íconos vuelven a aparecer (el juego no dejaba ubicar los botones y la ventana quedaba sólo con el +). La ventana es más compacta: menos texto, el + va al lado del último consumible y, al cambiar el ancho, los íconos se reacomodan en vivo.
- **Subasta sin trabarse al abrir**: ya no pide al servidor los datos de todos los objetos, sólo los de las filas que se ven.
- **Artesanos sin trabarse al abrir**: la lista de recetas aparece al buscar o elegir una profesión, y los nombres se piden sólo para las filas que se ven.

### English

- **Pre-pull consumables**: the icons show up again (the game refused to place the buttons and the window only had the +). The window is more compact: less text, the + sits next to the last consumable and, when you change the width, the icons rearrange live.
- **Auction no longer freezes on open**: it no longer asks the server for every item, only for the rows on screen.
- **Crafters no longer freezes on open**: the recipe list appears once you search or pick a profession, and names are requested only for the rows on screen.

## 1.3.6

### Español

**Banda**
- **Consumibles antes del pull** (`/gh pre`): un clic por ícono para tomar cada frasco, elixir, comida, juju o aceite de arma. Si ya lo tenés activo, pide confirmación y muestra cuánto le queda.
- **Tiradas** (`/gh dados`, botón en Botín): cuenta sólo la primera tirada de cada uno, marca las tardías y muestra las reservas y quién ya ganó algo esa noche. Arranca sola cuando el líder, un asistente o el maestro despojador enlaza un objeto en la banda.
- **Asignaciones por jefe** (Cores → Asignaciones): tareas por jugador o grupo, cooldowns por tiempo desde el pull y orden de interrupciones. En la pelea cada uno ve sólo lo suyo, con aviso grande y sonido cuando le toca. Se puede anunciar en la banda y probar antes de la raid.
- **Mapa del jefe** (Cores → Asignaciones → Mapa): marcas, grupos, tanques, sanadores y textos sobre el mapa de la zona, compartido con el core y a mano durante la pelea.
- **Marcas automáticas** (Herramientas → Marcas): marca los bichos de tu lista al pasarles el mouse (requiere líder o asistente).
- **Aviso después de cada jefe**: resultado, intento, muertes, los mejores, cómo te fue contra tu promedio y quién empezó sin frasco o comida.
- **Resumen de la noche** (`/gh noche`): jefes, tiempos, muertes, los mejores, botín y consumibles de cada jugador. Se puede copiar para Discord.
- **Muertes evitables y fuego amigo**: en el aviso de cada jefe, en el resumen de la noche y en una tabla por jugador.
- **Mi progreso** (`/gh progreso`): tu DPS/HPS en cada jefe a lo largo del tiempo, contra tu promedio y tu mejor marca.
- **Logros y medallas** (Fama → Logros y medallas, `/gh logros`): medallas de bronce, plata y oro por jefe según la velocidad, banda limpia, sin bajas, a la primera, y logros de cada jugador con ranking.
- **Bloqueos de banda**: se ve quién está bloqueado esta semana en su ficha, en Miembros y en cada core.

**Gremio**
- **Encuestas** (Inicio → Encuestas, `/gh encuestas`): votación con resultado en vivo y aviso si tenés encuestas sin votar.
- **Reclutamiento** (Cores → Reclutar, `/gh reclutar`): mensaje general del gremio y uno por core armado con los roles y las clases que le faltan. Un clic por mensaje.
- **Cumpleaños y aniversarios**: cargás tu cumpleaños en Mi perfil y el gremio lo ve en Inicio y en las fichas.
- **Ausencias** (Calendario → Avisar ausencia): aparecen en el calendario, en las inscripciones y en los cores.
- **Alters automáticos** (Mi perfil → Mis personajes): elegís tu principal y los demás personajes de la cuenta quedan como sus alters solos.
- **Expulsar** con clic derecho en Miembros y en la lista de inactividad (si tu rango puede).
- **Notas de oficial** en el cuadro de información de cada miembro.
- **Aviso de versión nueva** cuando alguien del gremio tiene una más reciente.
- **Secciones a elección** (Ajustes → Secciones): ocultá las que no uses.

**Artesanos y subasta**
- **Subasta del gremio**: precios que ve cualquiera del gremio al buscar en la casa de subastas, con filtros y categorías como los del juego (por ejemplo Armadura > Malla > Cabeza).
- **Escanear subasta**: botón en la ventana de la casa de subastas (y en la sección Subasta) que lee todos los precios publicados y los comparte con el gremio.
- **Lista de compras**: materiales de recetas con lo que te falta y el costo estimado.
- **Pedidos de fabricación** (Artesanos → Pedidos, `/gh pedidos`): pedís algo y un artesano lo toma. Estados abierto, tomado y hecho, con avisos.
- **Ganancia por receta**: precio de venta menos materiales y la comisión de la subasta, con orden por ganancia.
- **Historial de precios**: gráfico por objeto de los últimos 60 días.
- **Alertas de precio**: te avisa cuando alguien del gremio ve un objeto por debajo de tu límite.

**Herramientas de banda y botín**
- **Una pestaña por herramienta**: Cooldowns, Beneficios, Consumibles, Auto-invitar y Marcas, cada una con su explicación, sus botones y sus opciones por separado.
- **Botín en pestañas**: Historial, Por jugador, Tiradas y reparto, y Reservas (las listas de reservas ahora se editan ahí mismo).
- **Consejo de botín** (Botín → Consejo de botín, `/gh consejo` o una tecla): el que reparte arma una sesión con los objetos y cada miembro elige qué quiere. Lo reservado se responde solo con «Reservado» o «Reservado (2)», con un botón «Reservado» por si no se detectó. El consejo ve respuestas, equipo, tiradas y notas, y vota; el objeto se entrega como maestro despojador o se pone solo al comerciar, y queda en el historial. Modos: sólo consejo, sólo reservas, o reservas + consejo para los tipos de objeto que elijas. Botones de respuesta, consejo, votación y anuncios configurables.
- **Logros y medallas** renovados, en pestañas: Jefes y bandas, Jugadores (10 logros nuevos con bronce, plata y oro: noches, racha, jefes, superviviente, interrupciones, primero en daño o sanación, objetos recibidos y más), Estadísticas (tabla por jugador, ordenable), Del gremio (los oficiales crean logros propios y los otorgan) e Historial (cuándo se consiguió cada cosa).
- **Reservas**: se importa la planilla CSV de softres.it, se ve el listado con ícono, nombre y descripción de cada objeto, y se pueden agregar o quitar reservas a mano.
- **Encuestas en el tablón**: las encuestas abiertas aparecen arriba de los anuncios del Inicio.
- **Cooldowns de banda**: se eligen en una ventana con casillas, separados por clase.
- **Consumibles antes del pull**: texto que ya no se sale de la ventana y tamaño de íconos a elección.
- **Subasta**: las subcategorías muestran su nombre (antes salían números).
- **Resumen de la noche**: se separa por fecha y core (dos grupos del mismo día ya no se mezclan) y los consumibles muestran cuántos tomó cada uno, no en cuántos jefes los tenía activos.
- **Menos tirones**: los resúmenes del registro de combate ya no se comparten por sincronización (cada uno usa lo que ve en el juego); guardarlos ya no traba cada 8 segundos; las páginas sólo se redibujan con los datos que muestran; el historial de equipo y de precios sólo repasa lo que cambió; la ventana de cooldowns ya no rehace su diseño cada medio segundo.
- **Consejo de botín**: «Tirar de nuevo» ahora lo ve todo el consejo, y volver a abrir el cadáver ya no agrega otra vez los objetos de la sesión.
- **Consejo de botín**: la sesión sobrevive a una recarga (el que reparte la retoma y cada uno conserva sus respuestas) y al lotear avisa en la banda quién reservó cada objeto. GuildHub nunca entrega un objeto solo: se quitó la opción «Entregar reservas solas» y toda entrega es con tu clic.
- **Reservas de softres.it**: al importar la planilla se guardan la clase, la especialización y la nota de cada reserva. El listado colorea por clase y marca las reservas con nota, el cartel del objeto las muestra, y en el consejo se ven al pasar el mouse sobre el candidato.
- **Arranque más liviano**: GuildHub ya no lee el registro de combate al entrar (sólo al abrir Análisis) ni lo empaqueta cada 8 segundos; los saludos de sincronización de cada miembro ya no recorren todos los datos (se guarda el resumen); la lista del gremio ya no se rehace entera en cada cambio. Menos uso de CPU y de memoria, sobre todo al entrar.
- **Registro de combate externo desactivado (por ahora)**: GuildHub ya no carga los datos de la página de logs, así que entrar al juego es mucho más liviano. Análisis, el resumen de la noche, los consumibles, los logros y la fama siguen funcionando con el medidor de daño del juego. Se ocultan «Registro detallado», «Recargar registro» y la opción de encender el registro de combate en bandas.
- **Inicio y pestañas sin tirones**: la lista de cumpleaños recorría el gremio entero por cada miembro (cientos de miles de vueltas) cada vez que se actualizaba el Inicio; ahora usa un índice. El principal de cada personaje se calcula una vez por cambio del gremio. La subasta y Artesanos ya no redibujan la pestaña abierta cada vez que el juego carga datos de objetos.
- **Mapas de los jefes en el planificador**: los 13 jefes de La Cima Hyjal, los 9 de Barrow Deeps y Onyxia traen su mapa visto desde arriba. Aparece solo según el jefe del plan, y se puede elegir otro en «Fondo».
- **Planificador con todos los jefes**: el desplegable de Asignaciones muestra los 13 jefes de La Cima Hyjal, los de Barrow Deeps y Onyxia con sus nombres, aunque todavía no se hayan registrado. Los eventos de la banda que no son jefes ya no aparecen. Los planes que ya tenían siguen igual.
- **Flechas y zonas en el mapa del jefe**: flecha que se gira con la rueda del ratón, y zonas roja, verde y azul que se agrandan o achican con la rueda.
- **Consumibles antes del pull**: los íconos y el botón + aparecen siempre.
- **Sin pestaña de Discord**: el juego no deja que los addons consulten Discord y mostraba el cartel de acción bloqueada. El enlace del Discord del gremio sigue en Inicio y en Ajustes.
- **Subasta y Artesanos más livianos**: la lista de precios, los materiales y las ganancias de cada receta quedan guardados y se recalculan sólo cuando cambian; cada objeto se le pide al juego una sola vez.

**Ayuda**
- **Tutorial en cada sección**: botón «Tutorial» abajo a la derecha que explica la sección abierta paso a paso. Aparece sólo si lo tocás y se puede saltar.

### English

**Raid**
- **Pre-pull consumables** (`/gh pre`): one click per icon for each flask, elixir, food, juju or weapon oil. If it is already active, it asks first and shows the time left.
- **Rolls** (`/gh dados`, button in Loot): only each player's first roll counts, late rolls are marked, and reserves and tonight's winners are shown. Starts by itself when the leader, an assistant or the master looter links an item in raid.
- **Boss assignments** (Cores → Assignments): tasks per player or group, cooldowns timed from the pull and interrupt order. During the fight each member sees only their own tasks, with a big alert and sound when it is their turn. Can be announced to the raid and tested before the raid.
- **Boss map** (Cores → Assignments → Map): marks, groups, tanks, healers and texts on the zone map, shared with the core and available during the fight.
- **Automatic marks** (Tools → Marks): marks the mobs on your list on mouseover (leader or assistant required).
- **After each boss**: result, attempt, deaths, top players, how you did against your average and who started without flask or food.
- **Night summary** (`/gh noche`): bosses, times, deaths, top players, loot and each player's consumables. Can be copied for Discord.
- **Avoidable deaths and friendly fire**: in the boss popup, the night summary and a per-player table.
- **My progress** (`/gh progreso`): your DPS/HPS on each boss over time, against your average and your best.
- **Achievements and medals** (Fame → Achievements and medals, `/gh logros`): bronze, silver and gold boss medals by kill speed, full clears, deathless and one-shot kills, and per-player achievements with a ranking.
- **Raid lockouts**: see who is saved this week on their card, in Members and in each core.

**Guild**
- **Polls** (Home → Polls, `/gh encuestas`): live results and a reminder when you have polls without your vote.
- **Recruiting** (Cores → Recruit, `/gh reclutar`): a general guild message and one per core built from the roles and classes it is missing. One click per message.
- **Birthdays and anniversaries**: set your birthday in My profile and the guild sees it on Home and on member cards.
- **Absences** (Calendar → Report absence): shown in the calendar, signups and cores.
- **Automatic alts** (My profile → My characters): choose your main and the other characters on the account become its alts automatically.
- **Kick** with right-click in Members and in the inactivity list (if your rank allows it).
- **Officer notes** in each member's tooltip.
- **New version notice** when someone in the guild has a newer one.
- **Choose your sections** (Settings → Sections): hide the ones you don't use.

**Crafters and auction**
- **Guild auction prices**: prices seen by anyone in the guild while searching the auction house, with filters and categories like the game's (for example Armor > Mail > Head).
- **Scan the auction house**: button in the auction house window (and in the Auction section) that reads every posted price and shares them with the guild.
- **Shopping list**: recipe materials with what you are missing and the estimated cost.
- **Crafting orders** (Crafters → Orders, `/gh pedidos`): request something and a crafter takes it. Open, taken and done states, with notifications.
- **Recipe profit**: sell price minus materials and the auction cut, with a sort by profit.
- **Price history**: per-item chart of the last 60 days.
- **Price alerts**: get a message when someone in the guild sees an item below your limit.

**Raid tools and loot**
- **One tab per tool**: Cooldowns, Buffs, Consumables, Auto-invite and Marks, each with its own explanation, buttons and options.
- **Loot in tabs**: History, Per player, Rolls and distribution, and Reserves (reserve lists are now edited right there).
- **Loot council** (Loot → Loot council, `/gh consejo` or a key): the loot master builds a session with the items and every member picks what they want. Reserved items are answered «Reserved» or «Reserved (2)» automatically, with a «Reserved» button in case it was not detected. The council sees responses, gear, rolls and notes, and votes; the item is given as master looter or placed automatically when trading, and it is recorded in the loot history. Modes: council only, reserves only, or reserves + council for the item types you choose. Response buttons, council, voting and announcements are configurable.
- **Achievements and medals** reworked into tabs: Bosses and raids, Players (10 new bronze/silver/gold achievements: nights, streak, bosses, survivor, interrupts, top damage or healing, items received and more), Statistics (sortable per-player table), Guild-made (officers create their own achievements and grant them) and History (when everything was earned).
- **Reserves**: import the softres.it CSV sheet, see the list with each item's icon, name and tooltip, and add or remove reserves by hand.
- **Polls on the board**: open polls appear on top of the Home announcements.
- **Raid cooldowns**: chosen in a window with checkboxes, grouped by class.
- **Pre-pull consumables**: text no longer overflows the window, and icon size is selectable.
- **Auction**: subcategories show their name (they used to show numbers).
- **Night summary**: split by date and core (two groups on the same day no longer mix) and consumables show how many each one used, not on how many bosses they were active.
- **Fewer stutters**: combat log summaries are no longer shared through sync (everyone uses what they see in game); storing them no longer stalls every 8 seconds; pages only redraw for the data they show; gear and price history only go over what changed; the cooldown window no longer redoes its layout every half second.
- **Loot council**: «Reroll» is now seen by the whole council, and reopening the corpse no longer adds the session items again.
- **Loot council**: the session survives a reload (the looter picks it up again and everyone keeps their answers), and when looting it announces in the raid who reserved each item. GuildHub never gives an item on its own: the «give reserves automatically» option was removed and every award takes your click.
- **softres.it reserves**: importing the sheet now keeps each reserve's class, spec and note. The list colors by class and marks reserves with a note, the item tooltip shows them, and the council shows them when hovering a candidate.
- **Lighter startup**: GuildHub no longer reads the combat log on login (only when you open Analysis) nor packs it every 8 seconds; each member's sync greeting no longer goes over all the data (the summary is kept); the guild list is no longer rebuilt from scratch on every change. Less CPU and memory use, especially at login.
- **External combat log turned off (for now)**: GuildHub no longer loads the log page's data, so logging in is much lighter. Analysis, the night summary, consumables, achievements and fame keep working with the game's damage meter. «Detailed log», «Reload log» and the option to turn on the combat log in raids are hidden.
- **Home and tabs without stutters**: the birthday list went over the whole guild for every member (hundreds of thousands of loops) each time Home refreshed; it now uses an index. Each character's main is worked out once per guild change. Auction and Crafters no longer redraw the open tab every time the game loads item data.
- **Boss maps in the planner**: the 13 Hyjal Summit bosses, the 9 Barrow Deeps bosses and Onyxia come with a top-down map. It shows up on its own for the plan's boss, and another one can be picked under "Background".
- **Planner with every boss**: the Assignments dropdown lists the 13 Hyjal Summit bosses, the Barrow Deeps bosses and Onyxia by name, even before they are recorded. Raid events that are not bosses no longer show up. Existing plans stay as they were.
- **Arrows and zones on the boss map**: an arrow you rotate with the mouse wheel, and red, green and blue zones you resize with the wheel.
- **Pre-pull consumables**: the icons and the + button always show up.
- **No Discord tab**: the game does not let addons query Discord, and it showed the blocked-action popup. The guild Discord link is still on Home and in Settings.
- **Lighter Auction and Crafters**: the price list, materials and each recipe's profit are kept and only recalculated when they change; each item is requested from the game only once.

**Help**
- **Tutorial in every section**: «Tutorial» button at the bottom right that walks you through the open section step by step. It only appears when you click it, and it can be skipped.
