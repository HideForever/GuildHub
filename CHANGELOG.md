# GuildHub — Changelog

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
