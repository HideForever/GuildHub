-- GuildHub :: guías de jefes
-- Resumen de cada pelea (por rol y habilidades), con modelo 3D, retrato e íconos de habilidades,
-- en la ventana del mapa del jefe (pestañas Guía y
-- Botín). El botín sale del historial de la guild: lo que fue soltando cada jefe.
-- También avisa al entrar a una banda o al marcar a un jefe, y ofrece abrir su guía.
local _, H = ...
local L = H.L
local UI = H.UI
local Plain = H.Plain

local G = {}
H.BossGuide = G

-------------------------------------------------------------------------------
-- Datos: es / en = { s = resumen, t = tanques, h = sanadores, d = daño, p = posiciones }
-- ab = { { "Habilidad (nombre del juego)", "castellano", "English" } }
-------------------------------------------------------------------------------
local DATA = {
["hyjal_01"] = {
	es = { s = "Invoca Treants, enraíza y marca a tres jugadores que explotan. Se pelea de cara al este con el tanque en el borde y los Treants llevados al cuerpo a cuerpo.", t = "Tanque principal lo agarra antes de que pegue y lo gira al este, lejos del raid. Off tank arrastra los Treants al cuerpo a cuerpo, del más lejano al más cercano, a partir de los 20 s.", h = "Curá en grupo al cuerpo a cuerpo durante toda la pelea, porque Thorns Aura pega a quien lo golpea. Heaven's Wrath no se puede quitar: sacá primero Entangling Roots de los marcados.", d = "Cuerpo a cuerpo detrás de él, junto al off tank, haciendo cleave a los Treants. Rango a 15-35 yardas detrás, separados 10 yardas; si un Treant te persigue, llevalo al cuerpo a cuerpo.", p = "Tanque en el borde este mirando al este; nadie frente a él, porque Wild Slash es un cono de 15 yardas. Al marcado: corré 10 yardas de todos sin pasar su frente y volvé." },
	en = { s = "Summons Treants, roots the raid and marks three players to explode. Face him east with the tank on the rim, and cleave the Treants that get dragged onto melee.", t = "Main tank picks him up before he hits anyone and turns him east, away from the raid. Off tank drags each Treant onto melee, farthest first, starting around 20 seconds.", h = "Group-heal melee through the whole fight, since Thorns Aura hits whoever swings. Heaven's Wrath can't be removed, so dispel Entangling Roots off marked players first.", d = "Melee stand at his back next to the off tank and cleave the Treant pack. Ranged sit 15-35 yards behind him, 10 yards apart; a chasing Treant gets led to melee.", p = "Tank on the east rim facing east, nobody in front because Wild Slash is a 15 yard cone. When marked, run 10 yards from everyone, never past his front, then come straight back." },
	ab = {
		{ "Heaven's Wrath", "Tres jugadores se marcan y explotan unos 5 s después con unos 2980 de Naturaleza a todo a 10 yardas. Al marcarte, corré al borde sin pasar su frente y alejate de los otros dos.", "Three players are marked and explode about 5 seconds later for about 2980 Nature to everyone within 10 yards. When marked, run to the edge away from the others, never past his front." },
		{ "Thorns Aura", "Quien le pega cuerpo a cuerpo recibe unos 145 de Naturaleza por golpe, casi la mitad del daño del raid. Curá en grupo a los melee y que el que esté bajo pare de pegar un momento.", "Anyone meleeing him takes about 145 Nature per swing, close to half of all raid damage. Group-heal melee, and a low melee player should stop attacking briefly." },
		{ "Wild Slash", "Cast de 1 s cada 20 s desde los 13 s, con un cono de 15 yardas delante de él que pega unos 5310 de Naturaleza. El tanque lo gira al este así nadie queda delante.", "A 1 second cast every 20 seconds from about 13 seconds, hitting a 15 yard cone in front of him for about 5310 Nature. The tank turns him east so no one stands in front." },
		{ "Force of Nature", "Cada 61 s canaliza 10 s y saca unos 7 Treants en el raid, uno por segundo. Se despiertan a los 5 s; el off tank los trae al cuerpo a cuerpo y están todos muertos hacia los 48 s.", "Every 61 seconds it channels for 10 seconds and sprouts about 7 Treants around the raid, one per second. They wake about 5 seconds later; the off tank pulls them to melee and they die by about 48 seconds." },
		{ "Entangling Roots", "Hacia los 49 s de cada vuelta, enraíza hasta 5 jugadores por 9 s. Es mágico: quitalo de quien también tenga la marca de Heaven's Wrath, que no se puede quitar.", "About 49 seconds into each loop, up to 5 players are rooted for 9 seconds. It is Magic, so dispel it from anyone who also has Heaven's Wrath." },
	},
},
["hyjal_02"] = {
	es = { s = "Niebla que invoca Horrores que drenan a todo el raid. Un tanque lo mantiene contra la pared y todos se apilan detrás; cada Horror tiene que morir en 20 s.", t = "Tanque entra primero al lago y lo lleva contra una pared o un barranco, de espaldas al raid. Otro tanque o un druida feral agarra el Foglurker. Nadie sale del agua después del pull.", h = "Curá pegado al grupo, porque la niebla oculta lo que está a más de 30 yardas. Tras cada Gruesome Wail, subí a todos. Mientras hay un Horror vivo, Writhing Agony es el mayor daño.", d = "Melee apilados detrás. Al aparecer un Horror, va todo el mundo menos el tanque y dos sanadores; lo matan en 20 s y vuelven. Rango: uno o dos marcan la posición del Horror.", p = "Raid pegado detrás del jefe, dentro de 30 yardas, porque la niebla oculta lo que está más lejos. Dejá 6 a 8 marcadores en círculo alrededor del lago antes del pull." },
	en = { s = "A fog creature that calls Horrors which drain the whole raid. One tank holds him against a wall, everyone stacks behind, and each Horror has to die within 20 seconds.", t = "Main tank wades into the lake first and backs him onto a wall or cliff, facing away from the raid. Another tank or a feral druid picks up the Foglurker. No one leaves the water after the pull.", h = "Heal close to the group, since fog hides anyone past about 30 yards. Top everyone up after each Gruesome Wail. While a Horror lives, Writhing Agony is the biggest damage.", d = "Melee stack behind him. When a Horror appears, everyone except the tank and two healers runs to it, kills it within 20 seconds and returns. Ranged spot and call the Horror's marker.", p = "Raid stacked behind him within 30 yards, since the fog hides anyone farther out. Place 6 to 8 markers in a ring around the lake before the pull." },
	ab = {
		{ "Writhing Agony", "Cada Horror canaliza unos 328 de Naturaleza sobre el raid cada 2 s mientras viva, esté donde esté cada uno. Es más de la mitad de las muertes en wipes: matá al Horror en 20 s.", "Each Mist-Forgotten Horror channels about 328 Nature on the raid every 2 seconds while alive, wherever you stand. It causes over half of wipe deaths; kill the Horror within 20 seconds." },
		{ "Gruesome Wail", "Cada 16 a 20 s, unos 1300 de daño físico a todo a menos de 30 yardas. Más lejos no te pega, pero la niebla te oculta: quedate cerca y curá después de cada uno.", "Every 16 to 20 seconds, about 1300 Physical to everyone within 30 yards. Standing farther out avoids it, but the fog hides you there, so stay close and heal after each one." },
		{ "Beseech the Mists", "Cada 44 s, un cast de 3 s llama un Horror de unos 56000 de vida a menos de 50 yardas, oculto en la niebla. Un spotter lo marca y avisa con el marcador más cercano.", "Every 44 seconds, a 3 second cast summons a Horror with about 56000 health within 50 yards, hidden by fog. A spotter pings it and calls the nearest marker." },
		{ "Renewing Fog", "El Horror se cura 10 % de su vida por segundo mientras Gloomlurker esté a menos de 30 yardas. Llevá al jefe lejos de él y matalo donde está.", "The Horror heals 10% of its health each second while Gloomlurker is within 30 yards. Walk him away from it, then kill the Horror where it stands." },
		{ "Mournful Blow", "Desde los 35 s y cada 35 s, unos 3200 a 3700 al tanque más un empuje. Con pared atrás casi no lo mueve, así que el tanque vuelve sin necesitar taunt.", "From 35 seconds and every 35 after, about 3200 to 3700 on the tank plus a knockback. A wall behind the tank barely moves them, so no taunt is needed." },
	},
},
["hyjal_03"] = {
	es = { s = "Tres comandantes que se van pasando la pelea: Vaelorian, Basaltus y Astraea. Cada uno cambia al llegar a unos 45 % y vuelve después con lo que le quedó de vida.", t = "Tanque A lleva al comandante activo: Vaelorian unas 25 yardas al oeste, fuera de su fuego; Basaltus y Astraea en la parte este, Basaltus de espaldas. Tanque B agarra cada nuevo que entra.", h = "Cooldowns en cada Metamorphosis y raid lleno antes de Avalanche Wave y Phasic Rend. Priests y paladines quitan Fel Kindling y Arcane Bloom al toque; magos y druidas, Curse of the Mountain.", d = "Melee detrás del comandante, siguiendo a Vaelorian fuera del fuego; nunca delante de Basaltus. Rango a unas 25 yardas al sureste de Vaelorian, separados 10 yardas; matá primero los arqueros.", p = "Separados 10 yardas para que un Chaotic Attack pegue a uno solo. Nadie frente a Basaltus ni en línea con la piedra; al aviso, salí de la línea. Nadie se para en el fuego verde de Chaos Brand." },
	en = { s = "Three commanders take turns: Vaelorian, Basaltus and Astraea. Each hands over around 45% health and returns later with whatever health it had left.", t = "Tank A holds the active commander: Vaelorian about 25 yards west, out of his fel fire; Basaltus and Astraea on the east side with Basaltus facing away. Tank B grabs each new commander as it joins.", h = "Use cooldowns for each Metamorphosis and top the raid before Avalanche Wave and Phasic Rend. Priests and paladins dispel Fel Kindling and Arcane Bloom right away; mages and druids remove Curse of the Mountain.", d = "Melee behind the commander, following Vaelorian out of his fel fire, never in front of Basaltus. Ranged about 25 yards south-east of Vaelorian, 10 yards apart; kill the archers first.", p = "Stay about 10 yards apart so a Chaotic Attack hits one player. Nobody stands in front of Basaltus or in a boulder's line; step out on the call, and never stand in Chaos Brand's green fire." },
	ab = {
		{ "Boulder Toss", "Basaltus tira una piedra que rueda en línea recta, más de 5000 a quien pase. Nadie frente a él ni alineado detrás de alguien; al aviso, todos se corren de costado.", "Basaltus throws a boulder that rolls in a straight line for over 5000 to anyone in its path. Never stand in front of him or lined up behind someone; sidestep on the call." },
		{ "Chaotic Attack", "Vaelorian dispara misiles a jugadores al azar, unos 1400 de Caos a todo a 10 yardas. Mantené 10 yardas entre todos para que cada misil pegue a uno solo.", "Vaelorian fires fel missiles at random players for about 1400 Chaos to everyone within 10 yards. Keep 10 yards between players so each missile hits only one." },
		{ "Prismatic Aegis", "Astraea levanta un escudo de unos 100000 que no se puede interrumpir. Cada 2 s, unos 2400 de Arcano al que lo tiene y a quien esté al lado. Quemá el escudo rápido y separate.", "Astraea raises a shield of about 100000 that cannot be interrupted. Every 2 seconds about 2400 Arcane hits the player who has it and anyone beside them. Burn the shield fast and stay spread." },
		{ "Arcane Bloom", "Círculo rosa sobre un jugador, mágico, unos 937 de Arcano por segundo. Si dura 5 s explota con unos 3000 y deja un charco 60 s. Quitalo de inmediato.", "A pink rune circle on a player, a Magic debuff of about 937 Arcane per second. If it lasts 5 seconds it explodes for about 3000 and leaves a pool for 60 seconds. Dispel it at once." },
		{ "Fel Kindling", "Cast de 1,5 s con unos 344 de Fuego alrededor de Vaelorian; después pone Fel Kindling en 5 jugadores, unos 515 de Fuego por segundo a ellos y a quien esté al lado. Es mágico: quitalo al toque.", "A 1.5 second cast deals about 344 Fire around Vaelorian, then places Fel Kindling on 5 players for about 515 Fire per second to them and anyone beside them. Magic; dispel it immediately." },
		{ "Phasic Rend", "Tajo de Astraea al tanque, unos 850 de Arcano, que carga un debuff que pega al raid. Los tanques cambian a 1 stack, con cuenta 3, 2, 1 para que los sanadores tengan a todos llenos.", "Astraea's slash on her tank for about 850 Arcane builds a debuff that hits the raid when it ends. Tanks swap at one stack and a 3-2-1 countdown lets healers top everyone up." },
		{ "Metamorphosis", "Unos 30 s después de que llega, Vaelorian se vuelve demonio hasta 20 s y golpea a varios cada 1-2 s, incluidos los de distancia. Quedate quieto y separado; el tanque usa un defensivo.", "About 30 seconds after he arrives, Vaelorian becomes a demon for up to 20 seconds, hitting several players every 1-2 seconds, ranged included. Stand still and spread; the tank uses a defensive." },
	},
},
["hyjal_04"] = {
	es = { s = "Arquera y su hipogrifo comparten una sola barra de vida: ella hasta 80 %, el pájaro hasta 60 %, y después los dos. Mantené 10 yardas, salí de la lluvia y quitá cada Ruination en 10 s.", t = "Tanque A la sostiene de espaldas al raid, con defensivo en cada Charged Shot. Cuando el pájaro aterriza al 80 % lo agarra y lo mantiene, aguantando el sangrado de Rupture. Tanque B espera atrás y toma al 60 %.", h = "Curá al tanque antes de cada Charged Shot y mantené al tanque del pájaro con Rupture. Reservá cooldowns para la parte montada, sobre todo cerca del 25 % de vida, donde ocurre la mayoría de los wipes.", d = "Melee pegan al que no tenga Elune's Grace, en un grupo que los sanadores cubren. Rango a unas 25 yardas detrás de ella, nunca a menos de 10 yardas del pájaro montado.", p = "Mantené 10 yardas del siguiente jugador. Rango bien atrás; cuando ella monta, todos se alejan del pájaro. Salí de Rain of Arrows al toque." },
	en = { s = "An archer and her hippogryph share one health pool: her to 80%, the bird to 60%, then both. Stay 10 yards apart, leave Rain of Arrows, and clear every Ruination curse within 10 seconds.", t = "Tank A holds her turned away from the raid, with a defensive for each Charged Shot. When the bird lands at 80%, that tank takes it and keeps it, absorbing Rupture. Tank B waits at her back and takes over at 60%.", h = "Top tank A before each Charged Shot and keep the bird's tank up through Rupture. Save cooldowns for the mounted phase, especially near 25% health where most wipes happen.", d = "Melee hit whichever target lacks Elune's Grace, staying in one pack that healers cover. Ranged stay about 25 yards behind her and never within 10 yards of the mounted bird.", p = "Keep 10 yards from the next player. Ranged stand well back; when she mounts, everyone moves away from the bird. Step out of Rain of Arrows at once." },
	ab = {
		{ "Ruination", "Cada 24 s, una maldición cae sobre 8 jugadores a la vez. Tras 10 s pega unos 8700-10000 de Sombra. Magos y druidas quitan cada una en su parte antes de los 10 s.", "Every 24 seconds a curse lands on 8 players at once; after 10 seconds it hits for about 8700 to 10000 Shadow. Mages and druids each remove their share within those 10 seconds." },
		{ "Ricochet", "Cada 11 s, cast de 2 s: una flecha rebota de jugador en jugador, hasta 20 veces, unos 2200 físico por salto. Rango y sanadores a 10 yardas; el melee no puede separarse.", "Every 11 seconds, a 2 second cast fires an arrow that bounces between up to 20 nearby players for about 2200 Physical per hop. Ranged and healers stay 10 yards apart." },
		{ "Storm Leap", "Cada 16 s desde el 80 %, Stormwraith salta sobre un jugador: unos 2800 de Naturaleza, y ralentiza 30 % por 10 s a quien esté a 10 yardas. Mantené la distancia; si te toca, quedate quieto.", "Every 16 seconds from 80%, Stormwraith leaps onto a player for about 2800 Nature and slows everyone within 10 yards by 30% for 10 seconds. If it lands on you, stay still." },
		{ "Rain of Arrows", "Cada ~20 s, una lluvia cae sobre una zona, sobre todo rango y sanadores; unos 2000 físico por segundo mientras estés adentro. Salí de inmediato y volvé a 10 yardas del siguiente.", "About every 20 seconds arrows rain on a spot, mostly on ranged and healers, for about 2000 Physical per second while inside it. Leave at once and return to 10 yards from the next player." },
		{ "Charged Shot", "Cada 17 s, cast de 4 s al tanque: unos 9300 antes de mitigación, y lo empuja unas 10 yardas. Defensivo y volver caminando; los sanadores lo llenan antes del impacto.", "Every 17 seconds, a 4 second cast on her tank for about 9300 before mitigation, knocking them back about 10 yards. The tank uses a defensive and walks back; healers top them off first." },
		{ "Lightning Aura", "Montada, quien esté a 10 yardas de Stormwraith recibe unos 190 de Naturaleza cada 2,5 s. Solo tanques y melee deberían estar ahí; el rango nunca a 10 yardas del pájaro.", "Once she's mounted, anyone within 10 yards of Stormwraith takes about 190 Nature every 2.5 seconds. Only tanks and melee should stand there; ranged stay out." },
		{ "Elune's Grace", "Elune protege a uno de los dos: 99 % menos daño. Empieza en el pájaro, pasa a ella al 80 % y se cae al 60 %. Pegale al que no la tenga.", "Elune shields one of the two so it takes 99% less damage. It starts on the bird, moves to her at 80%, and drops at 60%. Attack whichever target does not have it." },
	},
},
["hyjal_05"] = {
	es = { s = "Sacerdotisa del Eclipse que deja estrellas y agujeros negros. El raid se mueve con ella en sentido antihorario, separado 3 yardas, y las marcas se quitan en el borde.", t = "Tanque A la lleva despacio en sentido antihorario y avisa cada movimiento. Cuando te cae Lunar Fire, caminá 20 yardas afuera; el otro tanque la agarra. Después de Lunar Cascade, llevala al sur.", h = "Quitá las marcas solo en el borde junto al raid, y el Lunar Fire del tanque solo cuando esté a 20 yardas. Curá a todos durante Astral Bulwark antes de Lunar Cascade; reservá cooldowns para Singularity.", d = "Pegados a ella, moviéndose con el raid en cada Starfall y siguiendo con el daño durante Astral Bulwark. Si te marcan, andá al borde con los demás, te quitan y salí de la estrella o agujero.", p = "Todos a unas 3 yardas, moviéndose en sentido antihorario en cada Starfall. En Singularity, lejos del centro: el tanque la arrastra fuera del agujero." },
	en = { s = "A priestess of the Eclipse who leaves stars and black holes. The raid moves counterclockwise with her about 3 yards apart, and marks get removed at the edge.", t = "Tank A walks her slowly counterclockwise and calls each move. When Lunar Fire lands on you, walk 20 yards out while the other tank takes her. After Lunar Cascade, take her to the south side.", h = "Dispel marks only at the edge beside the raid, and the tank's Lunar Fire only once they're 20 yards clear. Top the raid during Astral Bulwark before Lunar Cascade; save big cooldowns for Singularity.", d = "Stay with her, move with the raid on every Starfall call, and keep hitting through Astral Bulwark. Marked players go to the edge with the others, get dispelled and step out.", p = "Everyone about 3 yards apart, moving counterclockwise on each Starfall call. At Singularity, stay clear of the middle; the tank drags her away from the void." },
	ab = {
		{ "Lunar Mark", "Marca 5 jugadores con unos 700-800 de Arcano por segundo hasta quitarla. Llevá a los marcados al borde junto al raid, agrupados, y quitá ahí; después salí de la estrella que queda.", "Marks 5 players for about 700 to 800 Arcane per second until dispelled. Marked players go to the edge beside the raid, bunch up, get dispelled there, then step out of the star left behind." },
		{ "Starfall", "Canaliza 2,5 s y, al aviso, todos se mueven 3 yardas o más en sentido antihorario. La estrella cae donde estabas, unos 3000 de Arcano a 3 yardas; quedarse quieto es recibirla.", "A 2.5 second cast; on the call everyone moves 3+ yards counterclockwise. A star lands where you stood about 3 seconds later for about 3000 Arcane within 3 yards." },
		{ "Lunar Fire", "Cast de 1,5 s sobre el tanque. Ese tanque se aleja 20 yardas, el otro hace taunt y un sanador lo quita en unos 4 s. Si queda puesto, explota con unos 3000 al terminar.", "A 1.5 second cast on the tank. The tank walks 20 yards out, the other taunts, and a dispeller removes it within about 4 seconds. If left on, it bursts for about 3000 when it ends." },
		{ "Lunar Cascade", "Ella salta al centro y tres golpes de unos 1500 de Arcano caen sobre el raid con empuje. Apilados, curá al raid y volvé a entrar tras cada empuje; después el tanque la lleva al sur.", "She moves to the middle and three hits of about 1500 Arcane land on the raid, each with a knockback. Stack on her, heal up, walk back in after each knock, then the tank takes her south." },
		{ "Singularity", "Hacia los 2:20 se teletransporta al centro y un agujero de 15 s atrae a los jugadores. El tanque la arrastra; el resto se aleja y usa velocidad si hace falta. Caer adentro mata.", "Around 2:20 she teleports to the centre and a 15 second void pulls players in. The tank drags her away; everyone else moves clear, using speed if needed. Falling in is lethal." },
		{ "Umbral Mark", "Marca 3 jugadores con unos 1500-1700 de Sombra cada 3 s hasta quitarla. Igual que Lunar Mark: al borde junto al raid, quitá y alejate del agujero negro que deja.", "Three players get marked for about 1500 to 1700 Shadow every 3 seconds until dispelled. Handle like Lunar Mark: edge beside the raid, dispel, then move away from the black hole left behind." },
	},
},
["hyjal_06"] = {
	es = { s = "Primero curá a Ala'ro, el oso polar amigo, hasta el máximo: Minderel no recibe daño hasta entonces. Después queda solo y hay que quemarlo en cada Crystallize.", t = "Un tanque por Huntress, Sylandris y Aelandra, a 12+ yardas; el principal junta a los Sentinels de la que esté recibiendo golpes. Fase dos: Minderel de espaldas al raid y cambiá de tanque en cada Faerie Fire.", h = "Curá a Ala'ro desde el primer segundo, con uno o dos sobre los tanques. Fase dos: curá el Moonfire, quitá Bloom, quitá Enfeeble en 10 s y disipá Lucent Beam, que es mágico.", d = "Melee: empezá con Sylandris hasta el 50 %, pasá a Aelandra cuando Sylandris castea Lunar Rage, y volvé cuando lo haga Aelandra. Rango a 15-20 yardas al norte; matá a los Talons al aterrizar.", p = "Quedate a 12 yardas de cualquier Huntress que castee Lunar Rage. Salí del lugar de Lucent Beam rápido. En Crystallize guardá el Fuego: Minderel recibe 25 % más ahí." },
	en = { s = "Heal Ala'ro, a friendly polar bear, to full first, since Minderel takes no damage until then. After that he stands alone, and you burn him in each Crystallize.", t = "One tank per Huntress, Sylandris and Aelandra, at least 12 yards apart; the main tank gathers Sentinels onto the Huntress being hit. Phase two: face Minderel away from the raid and swap on every Faerie Fire.", h = "Heal Ala'ro from the first second, with one or two of you on the tanks. Phase two: heal Moonfire, cure Bloom, decurse Enfeeble within 10 seconds and dispel Lucent Beam, which is Magic.", d = "Melee start on Sylandris, switch to Aelandra when Sylandris casts Lunar Rage, and swap back when Aelandra does. Ranged sit 15-20 yards north on the pond side; kill the Talons as they land.", p = "Stay 12 yards from any Huntress casting Lunar Rage. Walk off the Lucent Beam spot fast. Save Fire for Crystallize, when Minderel takes 25% more Fire for 10 seconds." },
	ab = {
		{ "Lunar Rage", "Cuando una Huntress llega al 50 %, canaliza 5 s: unos 2655 de Arcano a 12 yardas y después unos 2000 por segundo. Todos cerca se alejan y cambian a la otra Huntress.", "When a Huntress reaches 50%, she starts a 5 second cast: about 2655 Arcane within 12 yards, then about 2000 more every second. Everyone near her leaves and switches to the other Huntress." },
		{ "Moonfire", "En fase dos cae sobre 7 jugadores (unos 2000 de Arcano) y después unos 1200 cada 3 s durante 12 s. Es casi la mitad del daño del raid: curalo.", "In phase two it lands on 7 players for about 2000 Arcane, then about 1200 every 3 seconds for 12 seconds. It is close to half of all raid damage, so heal it." },
		{ "Glaive", "Las Huntress lanzan gujas que pegan a un jugador y rebotan a los cercanos. Rango y sanadores separados unos metros para que una no encadene a todo un grupo.", "The Huntresses throw glaives that hit a player and bounce to nearby players. Ranged and healers keep a few yards apart so one glaive can't chain through a group." },
		{ "Lucent Beam", "Pega unos 900 de Arcano y después unos 1600 en el lugar. Alejate en 3 s y que nadie quede cerca; sacerdotes o paladines lo disipan, porque es mágico.", "Hits a player for about 900 Arcane, then about 1600 on the spot. Walk off within 3 seconds and keep others away; priests or paladins can dispel it, since it is Magic." },
		{ "Crystallize", "Apenas Ala'ro está lleno, y después cada 45 s, Minderel queda congelado 10 s y recibe 25 % más de Fuego. Ahí van pociones y burst; los magos guardan su Fuego para ese momento.", "The moment Ala'ro is full, and then every 45 seconds, Minderel is frozen for 10 seconds and takes 25% more Fire. Potions and burst go there; mages save their Fire for it." },
		{ "Cyclone", "Tras 2 s de cast, un torbellino sale hacia donde él mira y vuelve. Quien lo toca queda aturdido 6 s con 75 % menos de curación; salí de su línea y el tanque lo mantiene de espaldas.", "After a 2 second cast, a whirlwind runs out in the direction he faces and returns. Anyone hit is stunned for 6 seconds and receives 75% less healing; leave its path and keep him facing away." },
	},
},
["hyjal_07"] = {
	es = { s = "Arquero que alterna mitad fuego y mitad escarcha cada 46 s y clava a seis jugadores con púas. Salí de las trampas, parate en el hielo del centro en cada viento y mantené el raid curado.", t = "Tanque lo sostiene cerca del centro de la meseta, de espaldas al raid. Taunt en cada Pierce Armor, o con 2 stacks de Chilling Blade si no hay ninguno. Llevalo al hielo del centro en cada viento.", h = "Parate entre el rango y el melee. Primero las púas, de a seis, con el raid dividido en mitades; después Biting Chill a todos y al tanque. Curá al tanque antes de cada cambio a fuego.", d = "Melee detrás del tanque, sin quedar delante, esquivando Multi-Shot de costado y saliendo de los anillos en 3 s. Rango a 12-18 yardas al sureste; todos los cooldowns al 15 %.", p = "Tanque cerca del centro de la meseta, de espaldas al raid; rango a 12-18 yardas al sureste, lejos del borde. En cada Howling Wind, todos al hielo del centro y caminan hacia el empuje suave." },
	en = { s = "An archer who swaps between a fire half and a frost half every 46 seconds and pins six players with barbs. Step off traps, stand on the middle ice for each wind and keep the raid healed.", t = "Tank holds him near the middle of the plateau, turned away from the raid. Taunt on every Pierce Armor, or at 2 Chilling Blade stacks when none is up. Bring him onto the middle ice for each wind.", h = "Stand between ranged and melee. Barbs first, six at a time with the raid split in halves; then Biting Chill on everyone and the tank. Top the tank before each switch to fire.", d = "Melee stand behind him, never in front, sidestepping Multi-Shot and leaving any ring within 3 seconds. Ranged spread 12-18 yards south-east. Every cooldown goes at 15% health.", p = "Tank near the plateau middle, back to the raid; ranged 12-18 yards south-east, clear of the ridge edge. For each Howling Wind, everyone moves onto the middle ice and walks toward the light push." },
	ab = {
		{ "Serrated Barb", "Cada ~30 s, seis jugadores reciben 2200-2800 de daño físico y después unos 1100-1200 cada 3 s por 15 s. Curá a los marcados ya; un defensivo ayuda.", "About every 30 seconds, six players get 2200 to 2800 Physical, then about 1100 to 1200 every 3 seconds for 15 seconds. Heal them at once; a personal defensive helps." },
		{ "Biting Chill", "Viento frío que pega unos 150 de Escarcha cada 3 s a todos y ralentiza 10 % toda la pelea. Entre todos suma un cuarto del daño: mantené el raid lleno.", "A freezing wind deals about 150 Frost every 3 seconds to everyone and slows 10% for the whole fight. Small ticks add up to a quarter of damage; keep the raid topped." },
		{ "Burning Blade", "En cada mitad de fuego pega unos 3100-3450 de Fuego al tanque y a quien esté a 5 yardas. Los melee se quedan detrás, lejos del tanque; curá al tanque antes de cada cambio a fuego.", "In each fire half it hits the tank and anyone within 5 yards for about 3100 to 3450 Fire. Melee stay behind, clear of the tank; top the tank before each switch to fire." },
		{ "Multi-Shot", "Dos veces por mitad de fuego, un canal de 4 s con flechas en cono hacia un jugador: unos 1200-1600 de daño físico por segundo. Salí de costado en cuanto empiece, no hacia atrás.", "Twice per fire half, a 4 second channel sweeps a cone of arrows toward one player for 1200 to 1600 Physical per second. Sidestep as soon as it starts, not backward." },
		{ "Freezing Arrow", "En cada mitad de escarcha, un anillo cae bajo un jugador (primero hacia 0:55, después cada ~17 s). Salí de él en 3 s; si explota, deja hielo que ralentiza 35 %.", "In each frost half a ring lands under a player, first at about 0:55 then about every 17 seconds. Step off within 3 seconds; a sprung trap leaves ice that slows 35%." },
		{ "Pierce Armor", "En cada mitad de escarcha, hacia 1:02 y 1:25, pega unos 1100 físico al tanque y le baja la armadura 75 % por 15 s. El otro tanque lo agarra de inmediato con taunt.", "In each frost half, around 1:02 and 1:25, it hits the tank for about 1100 Physical and cuts their armor by 75% for 15 seconds. The other tank taunts him at once." },
		{ "Howling Wind", "Hacia 1:00 y 1:29 canaliza 3 s y el viento sale al norte, este u oeste. Todos en el hielo del centro; caminá hacia el empuje suave. El fuerte tira fuera de la meseta y mata.", "Around 1:00 and 1:29 it casts for 3 seconds and the wind comes from north, east or west. Stand on middle ice and walk toward the light push; the hard push throws you off the plateau and kills." },
	},
},
["hyjal_08"] = {
	es = { s = "Árbol anciano que deja hongos en el piso al disiparle la enfermedad. Disipá detrás de él y caminá en círculo en cada Putrefaction.", t = "Mantené al jefe en el borde del claro, con la espalda al raid. Cambiá en cada Rotting Breath. Al terminar cada Putrefaction, arrastralo en sentido horario.", h = "Dos sanadores quitan Mycosis, solo con el portador ya afuera, detrás del jefe. Curá al tanque en Putrid Strike y a los más marcados por Spore-Scarred al final.", d = "Cuerpo a cuerpo: atrás del jefe y fuera de los parches. Al aviso, caminá con todos. A distancia: unas 20 yardas atrás, mismo movimiento, sin frenarte en hongos.", p = "Jefe en el borde, de espaldas al raid y sin nadie delante. En cada Putrefaction todos giran en círculo por el borde y el tanque lo trae de vuelta." },
	en = { s = "Rotting tree ancient whose dispelled disease leaves lasting fungus on the floor. Dispel behind him and walk clockwise through every Putrefaction.", t = "Keep him on the clearing edge, back to the raid, off-tank beside you. Swap on every Rotting Breath. When each Putrefaction ends, pull him clockwise to clean ground.", h = "Two dispellers handle Mycosis, only once the carrier is out behind him. Keep the tank topped through Putrid Strike and heal the most Spore-Scarred late.", d = "Melee: behind him and off every patch, walking clockwise with the raid on Putrefaction. Ranged: about 20 yards back, same movement, never stop on a mushroom.", p = "Boss on the clearing edge, back to the raid, nobody in front. On each Putrefaction everyone circles the edge and the tank pulls him back around." },
	ab = {
		{ "Mycosis", "Enfermedad en 3 jugadores cada 12-13 s. Quitala solo cuando el portador esté afuera, detrás del jefe, porque el parche que deja no se va nunca.", "Disease on 3 players every 12-13s. Dispel only once the carrier is out behind him, since the patch left behind never goes away." },
		{ "Putrefaction", "Canalización de 8 s cada ~51 s. Todos caminan en círculo sin parar; bajo cada uno nace un hongo que explota a los 5 s.", "8s channel about every 51s. Everyone keeps walking clockwise; a mushroom sprouts under each player and bursts 5s later." },
		{ "Rotting Breath", "Cono de 15 yardas delante del jefe, cada 17-20 s. Reduce 25 % la curación por 30 s. Los tanques se turnan en cada uno.", "Cone 15 yards in front every 17-20s, cuts healing 25% for 30s. Tanks swap on each one." },
		{ "Putrid Strike", "Golpe fuerte al tanque, unos 3300 cada ~13 s. Curá al tanque sin pausa.", "Heavy hit on the tank for about 3300 every ~13s. Keep the tank healed through it." },
		{ "Spore-Scarred", "Cada vez que te quitan la enfermedad recibís 20 % más de daño de Naturaleza por 5 min, y se apila. Curá primero a los más marcados.", "Each dispel adds 20% more Nature damage taken for 5 min, stacking. Heal the most marked players first." },
		{ "Spore Explosion", "Hongo bajo cada jugador durante Putrefaction, explota a los 5 s con unos 3000 de daño. Nunca te quedes parado sobre uno.", "Mushroom under each player during Putrefaction, bursts after 5s for about 3000. Never stop on one." },
	},
},
["hyjal_09"] = {
	es = { s = "Lagarto con el fantasma de Kathris adentro. Un tanque lo aguanta en la orilla, se cura cada Boiling Scream y, al caer el cuerpo, hay que quemar a Kathris hasta 40 %.", t = "Sos el único tanque, de principio a fin. Sostenelo en la orilla y llevalo por el agua cuando se acumule ácido. Bajo 10 % llevalo al centro y agarrá a Kathris al instante.", h = "Un cooldown para cada Boiling Scream, con todo el raid lleno antes. Uno asignado al tanque por el sangrado de Vicious Bite. No gastes disipaciones en Reeking Miasma.", d = "Cuerpo a cuerpo: repartidos atrás del jefe, fuera de los ácidos y del agua en cada Scream. A distancia: igual, y tres traen las perlas antes del pull.", p = "Jefe en la orilla del lago, el raid repartido detrás de él. Las perlas van en los tres pedestales vacíos antes de que suba; bajo 10 % pasa al centro." },
	en = { s = "Lizard beast with Kathris's ghost inside. One tank holds him at the lakeside, heal every Boiling Scream, then burn Kathris to about 40% when his body falls.", t = "You are the only tank, start to finish. Hold him at the lakeside and walk him along the water when acid piles up. Below 10% take him to the middle and grab Kathris at once.", h = "A cooldown for each Boiling Scream, raid topped beforehand. One healer is assigned to the tank for the Bite bleed. Don't spend dispels on Reeking Miasma.", d = "Melee: spread behind him, out of acid and out of the water at each Scream. Ranged: same spots, and three carry the pearls in before the pull.", p = "Boss at the lakeside, raid spread behind him. Pearls go on the three empty pedestals before he climbs; below 10% he moves to the middle for Kathris." },
	ab = {
		{ "Boiling Scream", "Cada 20-35 s desde los 14 s: golpe de unos 900-1500 a todos en 60 yardas, después sangrado de 30 s. Cooldown de sanador y raid lleno antes.", "Every 20-35s from 14s: a hit of about 900-1500 to everyone within 60 yards, then a 30s bleed. Use a healing cooldown and top the raid first." },
		{ "Reeking Miasma", "Tres jugadores quedan lentos 30 % y se queman, sin disipación posible. Con el agua en calma, metete al lago para lavarlo y volvé antes del próximo Scream.", "Three players are slowed 30% and burn, and it can't be dispelled. Once the water settles, wash it off in the lake and return before the next Scream." },
		{ "Boiling Water", "Tras cada Scream el agua hierve y pega unos 2000-3000 cada medio segundo. Nadie puede estar dentro cuando cae el Scream.", "After each Scream the water boils, hitting for about 2000-3000 every half second. Nobody stands in it when a Scream lands." },
		{ "Rotting Spit", "Cada ~18 s: proyectiles de ácido que dejan charcos ardientes 40 s. Salí del charco en seguida; si se acumulan, el tanque lo mueve por el agua.", "Every ~18s acid bolts leave burning pools for 40s. Step out at once; if pools pile up, the tank walks him along the water." },
		{ "Vicious Bite", "Cada ~20 s, golpe grande al tanque y sangrado de 20 s. Un solo tanque la recibe toda, con un sanador asignado al sangrado.", "Every ~20s a big hit on the tank plus a 20s bleed. One tank takes every bite, with a healer assigned to the bleed." },
		{ "Piercing Wail", "Cuando Kathris huye al 40 %, aturde a todo el raid 8 s, sanadores incluidos. Llená a todos antes de que llegue a ese punto.", "When Kathris flees at about 40%, it stuns the whole raid for 8s, healers included. Top everyone off before she reaches that point." },
		{ "Unstable Possession", "Si Kathris no está al 40 % cuando se acaban sus 30 s, vuelve al cuerpo, que se levanta con vida plena y 20 % más de daño. Otra ronda de burst.", "If Kathris is not at 40% when her 30 seconds end, he rises at full health taking 20% more damage. Another burst round is needed." },
	},
},
["hyjal_10"] = {
	es = { s = "Fantasma que sale del cuerpo de Gharalis. Dos tanques la sostienen y en 30 % y 20 % hay que frenar las almas antes de que lleguen a ella. Al 10 % se ignoran y se quema.", t = "Dos tanques. Tomen turnos con taunt en cada Shrouding Bolt, arrástrenla al oeste y repitan tras cada oleada de almas. Tengan listo Fear Ward o Berserker Rage.", h = "Un cooldown por cada Haunt y uno guardado para la última oleada al 10 %. Curá fuerte después de cada Fractured Soul. Druidas y magos quitan Tortured Mind de inmediato.", d = "Cuerpo a cuerpo: turnos para interrumpir cada Shriek, y retrocedé cuando canaliza Soul Tether por el miedo. A distancia: juntos detrás de ella, daño en área a las almas.", p = "Arrastrala al oeste con el raid detrás. Los jugadores con Soul Rip van a un lado acordado, afuera del raid y a 8 yardas uno del otro." },
	en = { s = "Ghost that flees Gharalis's body. Two tanks hold her, and at 30% and 20% souls must be stopped before they reach her. At 10% ignore souls and burn her.", t = "Two tanks. Trade her with a taunt on each Shrouding Bolt, drag her west, and repeat after each soul wave. Keep Fear Ward or Berserker Rage ready.", h = "A cooldown for every Haunt, and one held for the last wave at 10%. Heal hard after each Fractured Soul. Druids and mages remove Tortured Mind at once.", d = "Melee: take turns kicking every Shriek, and back off during Soul Tether since her fear hits anyone in melee. Ranged: stand together behind her and AoE the souls.", p = "Drag her west with the raid behind her. Ripped players go to one agreed side outside the raid, 8 yards apart, and step off their puddle." },
	ab = {
		{ "Malady", "Cada alma que llega a ella da Malady a todos en 100 yardas, apilable. Es lo que más mata: frená las almas antes de que la alcancen.", "Each Fragmented Soul that reaches her gives everyone within 100 yards Malady, stacking. It kills the most, so stop souls before they arrive." },
		{ "Haunt", "Cada ~1 minuto: cast de 1,5 s y luego ~600 de Sombra por segundo durante 5 s a todos en 100 yardas. Gastá un cooldown de sanador.", "About once a minute, a 1.5s cast then about 600 Shadow per second for 5s to everyone within 100 yards. Spend a healing cooldown." },
		{ "Shriek", "Cada ~10 s, cast de 2 s. Si pega, hace más de 2000 de Sombra y silencia a todo el raid 6 s. Interrumpí cada uno, en rotación de 2 o 3.", "Every ~10s, a 2s cast. If it lands, over 2000 Shadow and a 6s silence for the raid. Kick every one in a rotation of 2 or 3." },
		{ "Shrouding Bolt", "Al tanque, unos 5000-5900 de Sombra cada 17 s o más. Quien lo recibe toma 100 % más del siguiente por 25 s, así que hay que cambiar de tanque.", "On the tank, about 5000-5900 Shadow every 17s or more. The tank takes 100% more from the next bolt for 25s, so swap on each one." },
		{ "Fractured Soul", "Al 30 %, 20 % y 10 % marca 5, 8 y 10 jugadores. Cada uno pierde 30 % de vida en Sombra, queda aturdido 2 s y se separa un alma con su charco.", "At 30%, 20%, and 10% she marks 5, 8, then 10 players. Each takes 30% of health as Shadow, is stunned 2s, and a soul splits off with a puddle." },
		{ "Tortured Mind", "Maldición en unos 7 jugadores cada ~minuto, que a los 12 s se vuelve control mental. Magos y druidas la quitan de inmediato.", "A curse on about 7 players roughly every minute, turning into mind control after 12s. Mages and druids remove it at once." },
		{ "Soul Tether", "Ella se teletransporta al centro y canaliza atrayendo las almas. Todos menos el tanque aturden y hacen daño en área a las almas en el camino; después ~30 s sin ataques normales.", "She teleports to the middle and channels, pulling every soul in. Everyone but the tank stuns and AoEs souls on the way; then ~30s of no normal casts." },
	},
},
["hyjal_11"] = {
	es = { s = "Cuatro druidas con una sola barra de vida. Sendariel y los Treants quedan en la plataforma oeste, sin matarlos, y el raid pelea al resto a 60 yardas al este. Interrumpí cada Tranquility.", t = "Cuatro tanques, uno por druida. El de Sendariel lo lleva a la plataforma oeste y gira en círculo, saliendo del Hurricane. El de Mave toma la primera interrupción en cada Tranquility.", h = "Dos sanadores al oeste con el tanque de Sendariel. Los del este curan cada Mass Insect Swarm al instante y mantienen a los tres tanques arriba con Maul.", d = "Cuerpo a cuerpo: a la calavera, en un druida que alcances sin estar cerca de otro, y cambiá si tiene Barkskin. A distancia: DoTs sobre varios druidas; uno o dos cazadores o magos al oeste.", p = "Sendariel y todos los Treants en la plataforma oeste. Los tres druidas del este a más de 20 yardas uno del otro, con el raid en el medio." },
	en = { s = "Four druids sharing one health pool. Sendariel and the Treants stay on the west platform, never killed, while the raid fights the rest 60 yards east. Kick every Tranquility.", t = "Four tanks, one per druid. Sendariel's tank holds him and every Treant on the west platform, circling out of Hurricane. Mave's tank takes the first kick on each Tranquility.", h = "Two healers go west with Sendariel's tank. East healers cure every Mass Insect Swarm at once and keep the three tanks up through Maul and the bleeds.", d = "Melee: hit the skull on a druid you can reach away from the others, and switch off Barkskin. Ranged: DoTs on several druids; one or two hunters or frost mages go west.", p = "Sendariel and all Treants on the west platform. Keep the three east druids more than 20 yards apart, with the raid between them." },
	ab = {
		{ "Hurricane", "Tormenta de 30 s sobre los cercanos a Sendariel, con 50 % de lentitud. Salí en seguida, aunque estés casteando; el raid del este está a salvo.", "A 30s storm on players near Sendariel with a 50% slow. Walk out at once, even mid-cast; the raid 60 yards east is safe." },
		{ "Mass Insect Swarm", "Veneno en 10 jugadores cada 47 s: daño de Naturaleza y 25 % menos de acierto. Curalo de inmediato.", "Poison on 10 players every 47s, Nature damage and 25% lower chance to hit. Cure it right away." },
		{ "Tranquility", "Cast de 1,5 s de Mave cada ~22 s que cura a todo el consejo unos 350000 en total. Interrumpí cada una, en orden: tanque de Mave, pícaro, chamán.", "Mave's 1.5s cast about every 22s, healing the whole council for about 350,000 total. Kick every one: Mave's tank, then a rogue, then a shaman." },
		{ "Maul", "Baelin alterna 30 s de gato y 30 s de oso. En oso, Maul cada 6 s; al terminar ruge y todos suben 10 % de daño por stack. Usá cooldowns en esa forma.", "Baelin cycles 30s cat and 30s bear. In bear form Maul hits every 6s; when it ends he roars for 10% more damage per stack. Use cooldowns in bear form." },
		{ "Starsurge", "Cast de 3 s a un jugador, unos 3900 de Arcano. El tanque de Starsong se esconde detrás del pilar sureste para cortar la línea de visión.", "A 3s cast on one player for about 3900 Arcane. Starsong's tank steps behind the southeast pillar to break line of sight." },
		{ "Barkskin", "Un druida recibe 75 % menos de daño por 30 s. Como comparten vida, cambiá de objetivo hasta que se acabe.", "A druid takes 75% less damage for 30s. They share one health pool, so switch to another druid until it fades." },
	},
},
["hyjal_12"] = {
	es = { s = "Dragón de corteza y enredaderas que no se mueve. Tanques al sur, el raid apilado al este. Hay que romper las zarzas y quemarlo en el Dreamless Waking; se rinde cerca del 10 %.", t = "Quedate unas 25 yardas al sur, donde él respira. Cambiá en cada Breath of Decay y volvé a hacer taunt después del empuje de Unstable Dream. Si un compañero queda atrapado, taunt ya.", h = "Quedate en la pila al este. Curación de raid todo el combate por Rootbound Agony, curá directo a los atrapados y a los cazadores lejanos, y gastá lo mejor durante Unstable Dream.", d = "Cuerpo a cuerpo y distancia: en la pila al este, nunca al sur. Zarzas primero, jefe después. Aturdí o asustá la zarza que está por terminar, y guardá cooldowns para el Dreamless Waking.", p = "Jefe fijo. Tanques al sur, todos en pila al este a unas 20 yardas. Uno o dos cazadores solos a 13 yardas de todos, para recibir el rayo." },
	en = { s = "Bark-and-vine dragon that never moves. Tanks south, raid piled east. Break the brambles and burn him during Dreamless Waking; he yields near 10%.", t = "Stand about 25 yards south where he breathes. Swap on each Breath of Decay and taunt back after Unstable Dream. Taunt at once if a partner is trapped in a bramble.", h = "Stay in the pile on his east side. Raid heal all fight for Rootbound Agony, direct-heal trapped players and far hunters, and spend big heals during Unstable Dream.", d = "Melee and ranged stand in the pile east, never south. Brambles first, boss second. Stun or fear any bramble about to finish, and save cooldowns for Dreamless Waking.", p = "Boss never moves. Tanks south, everyone piled about 20 yards east. One or two hunters stand 13 yards from everyone to take the lightning." },
	ab = {
		{ "Crushing Brambles", "Cada ~51 s, zarzas en 5 jugadores (tanques incluidos). Cada una tiene unos 25000 de vida y pega unos 1200 de Naturaleza cada 1,5 s. Rompela; primero la del cazador lejano.", "Every ~51s, brambles wrap 5 players including tanks. Each has about 25,000 health and hits for about 1200 Nature every 1.5s. Break the far hunter's first." },
		{ "Rootbound Agony", "Unos 250 de Naturaleza a todos cada 2 s todo el combate. Es más de la mitad del daño: mantené la curación de raid constante.", "About 250 Nature to everyone every 2s the whole fight. Over half of all damage, so keep raid healing going all fight." },
		{ "Emerald Lightning", "Cada ~16 s, cast de 2 s al jugador más lejano, que salta a quien esté a 12 yardas. Los cazadores lejanos reciben unos 2500. Si cae en la pila, alguien se metió.", "Every ~16s, a 2s cast on the farthest player that jumps within 12 yards. Far hunters take about 2500 each. If it lands in the pile, someone drifted in." },
		{ "Breath of Decay", "Cono al tanque cada ~18 s, unos 3750 de Naturaleza y 60 % más de daño de Naturaleza por 30 s. Nadie más se pone al sur.", "A cone at the tank every ~18s, about 3750 Nature plus 60% more Nature damage taken for 30s. Nobody else stands south." },
		{ "Unstable Dream", "Hacia 0:51 empuja a todos. Por 30 s todos ganan maná y celeridad pero reciben 15 % más de daño. Los tanques vuelven a hacer taunt al retroceder.", "Around 0:51 it knocks everyone back. For 30s players gain mana and haste but take 15% more damage. Tanks taunt straight back." },
		{ "Dreamless Waking", "Hacia 1:26 queda aturdido 10 s y recibe el doble de daño. Todos los cooldowns y pociones van acá, para bajarlo a 10 %.", "Around 1:26 he is stunned for 10s and takes double damage. Put every damage cooldown and potion here to bring him to about 10%." },
	},
},
["hyjal_13"] = {
	es = { s = "Valdrus cambia de forma cada ~40 s, y desde el 65 % empiezan los espíritus salvajes. Cambiá de lugar en cada forma y matá cada espíritu apenas aparece.", t = "Tanque principal de frente, con el jefe centrado y nadie delante. Off tank detrás con los melee, a 10 yardas del principal en forma de lagarto. Taunt en cada Dire Laceration.", h = "Unas 12 yardas detrás del jefe. Curá fuerte desde 85 % por Dreamfall, curá Malignancy y quitá Dreadful Screech. Guardá maná para la Wild Form.", d = "Cuerpo a cuerpo: atrás del jefe; en araña, a 10 yardas; en lagarto, a 10 yardas del tanque. Si un espíritu te elige, llevalo lejos. Salí de los charcos.", p = "Jefe centrado. Rango unas 18 yardas atrás; en lagarto, 22 yardas y 5 de separación; en araña, a 10 yardas. Evitá los charcos de Assimilation." },
	en = { s = "Valdrus shifts beast forms about every 40s, and Wild Spirits start near 65%. Change spots for each form and kill every spirit the moment it appears.", t = "Main tank holds him centered facing away, taking Chain Lightning. Off-tank stays behind with melee, 10 yards off the main tank in Lizard form, and taunts each Dire Laceration.", h = "About 12 yards behind him. Raid heal from 85% for Dreamfall, cure Malignancy, dispel Dreadful Screech, and save mana for Wild Form.", d = "Melee: at his back. In Spider form stay within 10 yards, in Lizard 10 yards off the main tank. If a spirit picks you, lead it away. Step out of pools.", p = "Boss centered. Ranged about 18 yards back, spread to 22 yards 5 apart in Lizard, within 10 yards in Spider. Stay out of Assimilation pools." },
	ab = {
		{ "Convoke the Spirits", "Desde 65 %, cada 8 s aparece una esfera que va hacia un jugador. Si lo alcanza, explota con unos 6900 de Naturaleza en 10 yardas. Matala al aparecer y llevala lejos.", "From about 65%, an orb targets a random player every 8s. If it reaches them it explodes for about 6900 Nature within 10 yards. Kill it on sight and lead it away." },
		{ "Dreamfall", "Desde 85 % hasta el final, unos 330 de Naturaleza a todos cada 2 s: cerca de dos tercios del daño. Tótem de resistencia y pociones ayudan.", "From 85% to the end, about 330 Nature to everyone every 2s, roughly two thirds of all damage. Resistance totems and potions help." },
		{ "Wild Form", "Cast de 15 s al 44 %. Usá todos los cooldowns al terminar. Desde ahí mezcla partes de cada forma hasta el final.", "A 15s cast at about 44%. Use every cooldown when it ends. After that he mixes pieces of every form until the kill." },
		{ "Dire Laceration", "En Wild Form, cada ~20 s desgarra al tanque: unos 1250 cada 2 s por 30 s, y reduce su curación a la mitad. El otro tanque hace taunt.", "In Wild Form about every 20s he claws the tank for about 1250 every 2s over 30s, halving healing. The other tank taunts after each one." },
		{ "Spider Form", "Durante 30 s todos se acercan a 10 yardas. Unos 18 s después envuelve a 5 jugadores en capullos de unos 15000 de vida: el daño en área o la dinamita los rompen.", "For 30s everyone moves within 10 yards. About 18s in, 5 players are cocooned in about 15,000-health webs, broken by area damage or dynamite." },
		{ "Savage Slam", "Dos veces por forma de lagarto salta sobre un jugador al azar y golpea con unos 2800 de daño físico a 15 yardas, con aturdimiento de 4 s. Los cercanos al aterrizaje se alejan.", "Twice per Thunder Lizard form he leaps onto a random player, then slams for about 2800 Physical within 15 yards and stuns 4s. Everyone near the landing runs out." },
		{ "Dreadful Screech", "En forma de cuervo, un grito asusta hasta 5 jugadores. Tirá un Tremor Totem antes; es mágico, así que se disipa.", "In Raven form a scream fears up to 5 players. Drop a Tremor Totem before it, and dispel it since it's Magic." },
	},
},
["barrow_01"] = {
	es = { s = "Yeti de escarcha que arrastra a todo el raid con Frigid Squall y después golpea todo a 20 yardas. Hay que salir antes de que termine el canal.", t = "Empezá con el jefe contra la pared cerca de la entrada. Tras cada Furious Smash llevalo entre 30 y 50 yardas siempre para el mismo lado. Cambiá en el primer pisotón y después en cada vuelta.", h = "Cooldowns en cada Frigid Squall, que es cuando el Blizzard pega fuerte a todos. Después curá con HoT a los objetivos de Stalagmite y vigilá la vida del tanque, porque Rime Slam crece con cada stack.", d = "Cuerpo a cuerpo: medio círculo detrás de él, separados 5 yardas, y salí corriendo al empezar la Squall. Distancia: fuera de 20 yardas, detrás del melee, separados 5 yardas.", p = "Separados 5 yardas todo el combate. Si te encara, movete unas 6 yardas de costado. Nunca te quedes cerca de otro jugador, porque las estalagmitas pegan en área de 5 yardas." },
	en = { s = "A frost yeti that drags the whole raid in with Frigid Squall, then hits everyone within 20 yards. Get out of range before the channel ends.", t = "Start him against the wall near the entrance. After each Furious Smash, walk him 30 to 50 yards in the same direction. Swap on the first stomp, then on every loop.", h = "Use cooldowns on each Frigid Squall, when Blizzard hits the raid hard. Then HoT the Stalagmite targets and watch the tank, since Rime Slam grows with every stack.", d = "Melee: half circle at his back, 5 yards apart, and leave when the Squall starts. Ranged: stay outside 20 yards behind melee, 5 yards apart; step aside when he turns to you.", p = "Stay 5 yards from everyone all fight. If he turns toward you, move about 6 yards to the side. Never stand near another player, since Stalagmite hits everyone within 5 yards." },
	ab = {
		{ "Furious Smash", "Golpe que sale justo al terminar Frigid Squall: pega a todos a 20 yardas y deja hielo en el piso. Tenés que estar afuera de 20 yardas y volver recién cuando caiga.", "Hits everyone within 20 yards as Frigid Squall ends and leaves ice. Be out of range when it ends, and return only after it lands." },
		{ "Frigid Squall", "Canal de 10 s que arrastra a todos hacia él. Corré para afuera antes de que termine, porque el Furious Smash pega justo cuando se corta.", "A 10 second channel that pulls players toward him. Run out before it ends, because Furious Smash lands the moment it stops." },
		{ "Stalagmite Upheaval", "Estalagmita que sale bajo tierra hacia un jugador y explota. Pega en 5 yardas alrededor de ese jugador, así que mantené distancia de todos.", "A stalagmite rises under one player and bursts, hitting everyone within 5 yards of that target. Stay spread and never walk into someone." },
		{ "Rime Slam", "Golpe al tanque cada 10 s que crece con cada stack de Bitter Cold. Los stacks no se caen, así que cambiá antes si el tanque pasa de 15.", "Tank hit every 10 seconds that grows with each Bitter Cold stack. Stacks never drop off, so swap early if a tank passes about 15." },
		{ "Blizzard", "Nevada que cae junto con Frigid Squall durante unos 10 s. Es cerca de un tercio del daño del raid, así que cooldowns en cada Squall.", "Snow falls with each Frigid Squall for about 10 seconds. It is roughly a third of the raid's damage, so save cooldowns for every Squall." },
		{ "Snowlder Toss", "Te encara: movete unas 6 yardas de costado; 1,5 s después cae una bola de nieve que empuja a quien esté a 5 yardas.", "He turns to a player. Step about 6 yards aside; 1.5 seconds later a snow boulder lands and knocks back anyone within 5 yards of that spot." },
	},
},
["barrow_02"] = {
	es = { s = "Elemental de agua en un pozo corrupto que nunca se mueve. Es una carrera de daño contra el enrage de 4 minutos, así que siempre tiene que haber alguien en cuerpo a cuerpo.", t = "Quedate en el borde del pozo y mantené a alguien en melee todo el combate para que no arranque Violent Swell. Juntá las Corrupted Tears que aparecen y no dejes que lleguen a los sanadores.", h = "Power Overwhelming y Merciless Flood son dos tercios del daño. Organizá los charcos y llamá nombres, curá todo antes de cada Merciless Flood y guardá cooldowns para los últimos.", d = "Cuerpo a cuerpo: repartidos alrededor del pozo, nunca detrás. Si cargás Power Overwhelming, separate 8 yardas del resto y limpiá cerca de 18 stacks. Distancia: 20 a 35 yardas al oeste.", p = "Separados 5 yardas, u 8 si cargás Power Overwhelming. Cargá solo mientras los sanadores aguanten, y limpiá en el charco verde (Fel Drenched) cerca de 18 stacks o cuando te llamen." },
	en = { s = "A water elemental in a corrupted moonwell that never moves. The 4 minute enrage makes it a damage race, so always keep someone in melee range.", t = "Stand at the pool's edge and keep someone in melee all fight so Violent Swell never starts. Gather the Corrupted Tears as they spawn, and taunt any that run at healers.", h = "Power Overwhelming and Merciless Flood make up two-thirds of the damage. Run the puddles, call names, top the raid before each Flood, and save cooldowns for the late ones.", d = "Melee: spread around the Well, never behind it. Keep 8 yards from other melee while carrying Power Overwhelming, and clear near 18 stacks. Ranged: 20 to 35 yards west, 5 yards apart.", p = "Stay 5 yards apart, or 8 while carrying Power Overwhelming. Carry only while healers can keep up. Clear in the green puddle (Fel Drenched) near 18 stacks, or when a healer calls you." },
	ab = {
		{ "Power Overwhelming", "Empieza a los 11 s y después cada 30, en tres jugadores. Los hechizos salen gratis y más rápido, pero cada stack pega Escarcha a vos y a 8 yardas. Limpiá en el charco verde cerca de 18 stacks.", "Starts about 11 seconds in, then every 30, on three players. Spells become free and faster, but each stack pulses Frost on you and within 8 yards. Clear in a green puddle near 18 stacks." },
		{ "Merciless Flood", "Cast de 2 s que pega a todos cada ~28 s. Antes de cada uno, curá al raid; los que vienen después de 2:48 necesitan cooldowns.", "A 2 second cast about every 28 seconds that hits everyone. Top the raid before each one, and save healing cooldowns for the late ones after about 2:48." },
		{ "Violent Swell", "Daño de Escarcha a todos unas cuatro veces por segundo cada vez que nadie está en melee. Es lo que más mata en los wipes: alguien tiene que quedarse cuerpo a cuerpo.", "Frost damage to everyone about four times a second whenever nobody is in melee range. It kills the most players in wipes, so keep a melee on it." },
		{ "Hydraulic Press", "Golpe de unos 2700-2800 de Escarcha al tanque cada ~18 s, sin barra de cast. Mantené al tanque lleno y tomá una poción si sale mal.", "Roughly 2,700 to 2,800 Frost to the tank every 18 seconds, with no cast bar. Keep the tank topped and drink a potion after a bad hit." },
		{ "Corrupted Tears", "Tres adds al oeste del pozo. Que los tome el tanque; matalos de a uno con calavera, separados 8 a 10 yardas para que los charcos verdes no se toquen.", "Three adds spawn west of the Well. Tank them, kill one at a time on skull, 8 to 10 yards apart so the green puddles do not touch." },
	},
},
["barrow_03"] = {
	es = { s = "Gigante de cristal con una vuelta de unos 61 s que se repite todo el combate. Es una pelea de tanques: taunt después de cada Crystal Breaker y llevalo en círculo por la pared.", t = "Cada Crystal Breaker borra la amenaza del tanque, así que el otro hace taunt enseguida. Tanque A toma el primero y el tercero, con defensivo en el tercero. Espalda contra la pared.", h = "Raid bien alto antes del primer Geode Pulse y recuperalo en la pausa de 12 s. Curá y escudá al tanque antes de cada Crystal Breaker.", d = "Cuerpo a cuerpo: detrás de él, nunca de frente, porque Crystal Breaker es un cono con empuje. Distancia: 25 a 40 yardas atrás, moviéndote en sentido horario con el raid.", p = "Llevalo en sentido horario por la pared: unas 25 yardas después de Attunement y 30 a 40 después de Expulsion. Nunca vuelvas por encima de los cristales viejos." },
	en = { s = "A crystal giant on a single loop of about 61 seconds all fight. It is a tank fight first: taunt after every Crystal Breaker and walk him clockwise along the wall.", t = "Crystal Breaker resets the tank's threat, so the other tank taunts at once. Tank A takes the first and third, with a defensive on the third, and the order flips each loop. Keep your back to the wall.", h = "Have the raid high before the first Geode Pulse and catch up in the 12 second gap. Heal and shield the tank before every Crystal Breaker.", d = "Melee: stand straight behind him, never in front, since Crystal Breaker is a knockback cone. Ranged: 25 to 40 yards back, moving clockwise with the raid around each crystal.", p = "Walk him clockwise along the wall: about 25 yards after Attunement and 30 to 40 after Expulsion. Never go back through old crystals, and finish him while clean wall remains." },
	ab = {
		{ "Crystal Breaker", "Golpe en cono de 1 s al tanque, unas tres veces por vuelta. Borra su amenaza y deja Jagged Wounds: el siguiente golpe pega 50 % más. Taunt enseguida después de cada uno.", "A 1 second cone punch on the tank, three times a loop. It resets the target's threat and leaves Jagged Wounds, making the next hit 50 percent harder. Taunt right after each one." },
		{ "Geode Pulse", "Cast de 1,9 s a los 6 y 18 s de cada vuelta. Pega a todos y después hace daño cada segundo durante 5. Usá la pausa de 12 s para curar al raid.", "A 1.9 second cast around 6 and 18 seconds into each loop. It hits everyone, then ticks for 5 seconds. Use the 12 second gap to top the raid up." },
		{ "Amethyst Attunement", "Cast de 3 s a los 30 s de cada vuelta, que deja un cristal grande donde está parado. Llevalo unas 25 yardas en sentido horario después de cada uno.", "A 3 second cast about 30 seconds into each loop that leaves a big crystal where he stands. Walk him about 25 yards clockwise after it." },
		{ "Amethyst Expulsion", "Cast hacia 1:01 que deja un segundo cristal grande. Después llevalo 30 a 40 yardas en sentido horario.", "A cast around 1:01 into each loop that leaves a second big crystal. Walk him 30 to 40 yards clockwise after it." },
		{ "Unstable Amethyst", "Daño Arcano cada segundo a quien esté cerca de los cristales, y sube a medida que avanza la pelea. Los cristales grandes no desaparecen: caminá solo por piso limpio.", "Arcane damage every second to anyone near the crystals, rising as the fight goes on. Big crystals never vanish, so walk only on clean floor." },
	},
},
["barrow_04"] = {
	es = { s = "Dos arañas a la vez: un tanque sostiene a Broodweaver Arrax en el medio y Khalith persigue a un jugador por vez. Hay que matar las dos con pocos segundos de diferencia.", t = "Tomá a Arrax en el medio de la cueva y no la muevas. Escudo o defensivo en cada Dreadful Pierce, que pega unos 3600-4600 después de un cast de 2 s.", h = "Ruinous Blight es dos tercios del daño: llega a los 20 s y después cada 25. Curá a todos antes, limpiá el veneno rápido (paladín, druida o chamán) y escudá al tanque antes de cada Pierce.", d = "Cuerpo a cuerpo: a los costados y atrás de Arrax, y pegale a Khalith cada vez que pase. Si te persigue, salí solo un poco. Distancia: 25 a 35 yardas al sur de Arrax, fuera de las telarañas.", p = "Si Khalith te persigue, dá la vuelta alrededor de Arrax pasando por el melee, con una ralentización puesta todo el combate. Rompé las telarañas y volvé enseguida a Arrax." },
	en = { s = "Two spiders at once: one tank holds Broodweaver Arrax in the middle while Khalith chases one player at a time. Both must die within a few seconds of each other.", t = "Hold Arrax in the cave's middle and never move her. Use a shield or defensive on every Dreadful Pierce, which hits for about 3,600 to 4,600 after a 2 second cast.", h = "Ruinous Blight is about two-thirds of all damage, first landing near 20 seconds and then every 25 or so. Top everyone before it, cleanse the Poison fast, and shield the tank before each Pierce.", d = "Melee: stand on Arrax's sides and back, and hit Khalith as it is kited through. Ranged: group 25 to 35 yards south of Arrax, off the webs, and follow the health caller at the end.", p = "If Khalith fixates you, circle Arrax past the melee with a slow on Khalith all fight. Break webs at once and head straight back to Arrax. Kill both within seconds of each other." },
	ab = {
		{ "Ruinous Blight", "Golpe de unos 2300 de Naturaleza a todos y después veneno de 375 cada 3 s durante 15. Paladín, druida o chamán lo limpian. Si cae junto con un Pierce, el tanque recibe los dos.", "A hit of about 2,300 Nature to everyone, then a poison doing 375 every 3 seconds for 15. Paladins, Druids and Shamans can cleanse it. If Dreadful Pierce lands with it, the tank takes both." },
		{ "Dreadful Pierce", "Cast de 2 s en el tanque desde los 11 s y después cada ~15. Escudo o defensivo en cada uno; son 11 a 13 por pelea.", "A 2 second cast on the tank from about 11 seconds, then every 15 or so. Shield or defensive every time; 11 to 13 per kill." },
		{ "Fixate", "Khalith no se puede tanquear. Cada 21 s elige a alguien, incluso al tanque, y lo persigue 20 s. Dá la vuelta alrededor de Arrax y mantenele una ralentización.", "Khalith cannot be tanked. Every 21 seconds a 1 second cast picks a target, even the tank, and chases for 20 seconds. Loop around Arrax and keep a slow on Khalith." },
		{ "Coiled Gallows", "Te envuelve en un capullo y no podés actuar. Los que están cerca rompen la tela ya y después vuelven a Arrax. Los sanadores mantienen arriba al atrapado.", "Whoever Khalith catches is wrapped in a cocoon and cannot act. Everyone nearby breaks it at once, then returns to Arrax. Healers keep the webbed player up." },
		{ "Binding Webs", "Telarañas en el piso que ralentizan 30 % a quien esté adentro y hacen más difícil escapar de Khalith. No te pares en ellas.", "Webbing on the floor that slows anyone inside by 30 percent, making it harder to outrun Khalith. Stay out of it." },
	},
},
["barrow_05"] = {
	es = { s = "Chamán furbolg que tira dos tótems a la vez. Un tanque lo sostiene quieto mientras el raid mata los tótems en orden; al 30 % saca todos juntos y es el tramo más duro.", t = "Sostenelo donde está, con el raid detrás, y mantené tomados a los Rumblers en vez de dejarlos morir. Usá cooldowns mientras haya un tótem de viento. Los golpes normales son más de la mitad del daño.", h = "Curá al raid por el tótem de fuego y Chain Lightning, y al tanque por el de viento. Guardá cooldowns para el 30 %, cuando están los cuatro tótems.", d = "Cuerpo a cuerpo: agrupados detrás de él; cambiá al tótem que se anuncia. Distancia: en abanico detrás del melee, separados 5 yardas. A los tótems solo les sirve el daño a un objetivo.", p = "Orden de tótems: Fuego, Agua, Viento y Tierra, cada uno con unos 24400 de vida. Reventá todas las burbujas de Crushing Waters, primero las de los sanadores. Tierra va último." },
	en = { s = "A furbolg shaman who drops two random totems at a time. One tank holds him in place while the raid kills totems in order; at 30 percent all four stand at once, the hardest stretch.", t = "Hold him where he stands with the raid behind. Use cooldowns while a Wind totem is up, and hold the Rumblers rather than letting them die. Plain hits are most of the damage.", h = "Heal the raid through Fire's ramp and Chain Lightning, and the tank through Wind. Save cooldowns for the 30 percent mark, when all four totems stand.", d = "Melee: group at his back and switch to the called totem as it lands. Ranged: fan out 5 yards apart behind melee and use single-target spells on totems. Totems ignore area damage.", p = "Totem order: Fire, Water, Wind, Earth, each about 24,400 health. Pop every Crushing Waters bubble, healers first. Kill Earth last, since it removes all Rumblers at once." },
	ab = {
		{ "Totems", "Cada ~45 s suelta dos de sus cuatro tótems al azar. Matalos en orden: Fuego, Agua, Viento, Tierra. Al 30 %, Totemic Resurgence revive los que faltan y cura al resto.", "About every 45 seconds he drops two of four random totems. Kill them Fire, Water, Wind, then Earth. At 30 percent Totemic Resurgence revives missing ones and heals the rest." },
		{ "Chain Lightning", "Cast de 3 s de unos 2000 de Naturaleza que salta a hasta cinco jugadores. Separados 5 yardas, lo recibe uno solo.", "A 3 second cast for about 2,000 Nature that jumps to up to five players. Stay 5 yards apart and it hits only one." },
		{ "Flame Nova", "El tótem de fuego pega unos 510 de Fuego a todos cada 3 s, y cada pulso sube 20 %. No se puede escapar del rango: matá primero ese tótem.", "The Fire totem bursts about 510 Fire on everyone every 3 seconds, growing 20 percent each time. Kill the Fire totem first." },
		{ "Crushing Waters", "El tótem de agua encierra a un jugador en una burbuja: no puede actuar y recibe unos 700 cada 1,5 s. Matar el tótem no la quita: reventá la burbuja.", "The Water totem traps a player in a bubble that cannot act and hits about 700 every 1.5 seconds. Killing the totem does not remove it, so pop the bubble too." },
		{ "Furious Assault", "Mientras está el tótem de viento, cada golpe le acelera los ataques 10 %, y se acumula hasta que muere el tótem. Ahí van los cooldowns del tanque.", "While the Wind totem stands, each swing speeds his attacks 10 percent, stacking until it dies. This is when the tank uses cooldowns." },
	},
},
["barrow_06"] = {
	es = { s = "Íncubo y súcubo unidos que encantan jugadores para ponerlos de su lado. Todavía no hay victorias conocidas: esto sale de los datos del juego y puede cambiar.", t = "Sin victorias no hay plan de tanques confirmado. Según los datos, cada jugador encantado los hace más fuertes hasta que se enfurecen con siete.", h = "Sin plan de curación confirmado. Puede que compartan una sola barra de vida o que tengan dos; no está verificado.", d = "Sin datos de pelea verificados. El daño y las posiciones se van a saber cuando alguien llegue; por ahora no hay recomendaciones firmes.", p = "Primal Attraction atrae a los jugadores desde hasta 40 yardas hacia su pareja, y quien llega queda Love Crazed. Conviene planear posiciones con intentos reales." },
	en = { s = "An incubus and succubus bound together who charm players to their side. No known kills yet: this comes from the game files and may change.", t = "No kill yet, so there is no confirmed tank plan. Per the game data, each charmed player makes them stronger until they enrage at seven.", h = "No confirmed healing plan. They may share one health pool or have two bars; this is unverified.", d = "No verified damage or positioning data. These details will only be known once a raid gets there, so there are no firm recommendations yet.", p = "Primal Attraction pulls players from up to 40 yards toward their partner, and whoever reaches one becomes Love Crazed. Plan positioning once real pulls exist." },
	ab = {
		{ "Eternal Bondage", "Une a Ravus y Darlissa. Puede ser una sola barra de vida o dos; sin confirmar.", "Binds Ravus and Darlissa together. May be one shared health pool or two bars; unconfirmed." },
		{ "Primal Attraction", "Atrae a los jugadores desde hasta 40 yardas hacia su pareja. Quien llega queda Love Crazed.", "Pulls players from up to 40 yards toward their partner. Whoever reaches one becomes Love Crazed." },
		{ "Love Crazed", "Jugador encantado: pasa a pelear para ellos, con 50 % más de velocidad de ataque. Cada uno los hace más fuertes; con siete se enfurecen.", "A charmed player fights for them with 50 percent more attack speed. Each one makes them stronger; they enrage at seven." },
	},
},
["barrow_07"] = {
	es = { s = "Lanzador arcano con imágenes espejo, una esfera que persigue y un Time Stop que congela al raid. Todavía no hay victorias conocidas: esto sale de los datos del juego.", t = "Sin plan de tanques confirmado. Las imágenes no reciben daño, así que todo va al jefe real.", h = "Time Stop aturde al raid 12 s: la curación tiene que estar hecha antes, no durante.", d = "Las imágenes no reciben daño: pegale a Del'lynar. Las posiciones se van a definir con los primeros intentos.", p = "Arcane Orb tiene 4 cargas y cada toque pega unos 780 a quien toca; las que sobran pegan a todo el raid. Movete antes de que llegue." },
	en = { s = "An arcane caster with mirror images, a chasing orb and a Time Stop that freezes the raid. No known kills yet: this comes from the game files.", t = "No confirmed tank plan. His images cannot be hurt, so damage goes to the real boss.", h = "Time Stop stuns the raid for 12 seconds, so healing has to be done before it lands, not during it.", d = "His images cannot be hurt, so hit Del'lynar. Positioning will be defined by the first attempts.", p = "The Arcane Orb has 4 charges and each touch hits about 780 on that player; leftover charges hit the whole raid. Move before it reaches you." },
	ab = {
		{ "Arcane Orb", "Esfera que persigue a un jugador, con 4 cargas. Cada toque pega unos 780 y gasta una carga; lo que sobra pega a todo el raid.", "An orb chases a player with 4 charges. Each touch deals about 780 Arcane and uses a charge; leftover charges hit the whole raid." },
		{ "Time Stop", "Aturde a todo el raid 12 s. Tené la curación y los cooldowns listos antes de que pegue.", "Stuns the whole raid for 12 seconds. Have healing and cooldowns ready before it lands." },
		{ "Inexorable Advance", "Se teletransporta por la sala y explota a todos a 10 yardas de él y de cada imagen, unos 2800 de Arcano. Salí de ese rango.", "He blinks across the room and blasts everyone within 10 yards of him and each image for about 2,800 Arcane. Stay out of that range." },
		{ "Runic Tempest", "Una runa queda en un jugador 12 s y pega unos 620 a todo lo que esté a 5 yardas. Alejate de quien la tenga.", "A rune sits on one player for 12 seconds and hits everyone within 5 yards for about 620 Arcane. Keep away from the rune holder." },
		{ "Overflowing Mana", "Sus explosiones dejan charcos arcanos que pegan unos 620 cada medio segundo. Salí de los charcos.", "His blasts leave arcane pools that hit for about 620 every half second. Leave the pools." },
	},
},
["barrow_08"] = {
	es = { s = "La guardiana caída. Lanza cuchillos, aparece junto a los jugadores y deja charcos de sombra. Todavía no hay victorias conocidas: esto sale de los datos del juego.", t = "Sin plan de tanques confirmado. Según los datos, sus cuchillos y ondas de sombra pegan fuerte y empujan.", h = "Los charcos de sombra pegan unos 470 por segundo: mantené al raid fuera de ellos.", d = "Fan of Knives pega a todos alrededor y Shadow Barrage empuja. Quedate lejos de ella y de los charcos hasta tener un plan firme.", p = "Shadowstep manda una onda de sombra al lugar de un jugador: no te quedes donde cae. Las posiciones se van a definir con los primeros intentos." },
	en = { s = "The fallen warden. She throws knives, appears beside players and leaves shadow pools. No known kills yet: this comes from the game files.", t = "No confirmed tank plan. Per the game data, her knives and shadow waves hit hard and knock back.", h = "Shadow pools hit about 470 per second, so keep the raid out of them.", d = "Fan of Knives hits everyone around her and Shadow Barrage knocks back. Stay away from her and the pools until there is a firm plan.", p = "Shadowstep sends a shadow wave at a player's spot, so do not stand where it lands. The first attempts will define positioning." },
	ab = {
		{ "Fan of Knives", "Cuchillos a todos alrededor, unos 2650 de daño físico, y después sangrado cada 3 s durante 15. Alejate cuando empiece.", "Knives hit everyone around her for about 2,650 Physical, then bleed every 3 seconds for 15 seconds. Move out before it starts." },
		{ "Shadowstep", "Aparece junto a un jugador y manda una onda de sombra a ese lugar, unos 2340 de Sombra. Salí de ahí.", "She appears beside a player and sends a shadow wave at that spot for about 2,340 Shadow. Step out of the spot." },
		{ "Shadow Barrage", "Cast de 3 s: anillo de cuchillos de sombra con empuje, unos 2970 de daño, que deja un charco.", "A 3 second cast throwing a ring of shadow knives for about 2,970 Shadow with a knockback, leaving a pool behind." },
		{ "Shadow Pool", "Los charcos pegan unos 470 de Sombra por segundo mientras estés adentro. Salí enseguida.", "Pools hit for about 470 Shadow every second while you stand in them. Leave them at once." },
		{ "Enveloping Shadows", "Cast de 3 s que cubre de sombra a ella y al raid, y después lanza una lluvia de cuchillos al lugar de un jugador.", "A 3 second cast that covers her and the raid in shadow, then sends a barrage of knives at one player's position." },
	},
},
["barrow_09"] = {
	es = { s = "Señor del foso de la Legión encerrado debajo de Sonya: después de matarla, resucitá su cuerpo y se abre el pasaje verde. Tiene unos 2,25 millones de vida y se enfurece hacia los 8:30. Con pocas victorias, el plan puede cambiar.", t = "Sostenelo donde está, sin moverlo. Al final entran Felhunters y un Felguard enfurecido: otro tanque los junta, porque Leeching Strike cura al Felguard con cada golpe.", h = "Disipá Mark of Doom recién cuando el marcado esté lejos de los demás. Curá al grupo que comparte Infernal Slash y a quien quede en Hellfire o en la lluvia.", d = "Todos juntos delante de él en una marca para repartir Infernal Slash. Matá los diablillos del portal; en el tramo final, quemalo con zapadores y dinamita entre los demonios.", p = "El raid apilado en una marca frente al jefe. El que tiene Mark of Chaos se va lejos, porque al terminar aparece un Infernal en su lugar. Salí de Legion Flames y de Rain of Chaos." },
	en = { s = "A Legion pit lord caged below Sonya: after killing her, resurrect her corpse and a green passage opens. About 2.25 million health and berserk near 8:30. Few kills so far, so the plan may change.", t = "Hold him where he stands. Near the end Felhunters and an Enraged Felguard join: another tank gathers them, since Leeching Strike heals the Felguard with every hit.", h = "Dispel Mark of Doom only once the marked player is away from others. Heal the group sharing Infernal Slash and anyone caught in Hellfire or the rain.", d = "Everyone together in front of him on one marker to split Infernal Slash. Kill the imps from the portal; in the last part, burn him with sappers and dynamite through the demons.", p = "Raid stacked on one marker in front of the boss. The Mark of Chaos player goes far away, since an Infernal spawns where it ends. Leave Legion Flames and Rain of Chaos." },
	ab = {
		{ "Infernal Slash", "Cono de 25 yardas: el daño se reparte entre los que están delante, y cada uno recibe 50 % más del siguiente durante 20 s. Por eso se comparte con todo el raid junto.", "A 25 yard cone whose damage is split among everyone in front, each taking 50% more from the next one for 20s. That is why the whole raid shares it." },
		{ "Marks of the Legion", "Marca a dos jugadores: uno con Doom y otro con Chaos, durante 10 s o hasta que se disipe.", "Marks two players, one with Doom and one with Chaos, for 10s or until dispelled." },
		{ "Mark of Doom", "Si no se disipa, a los 10 s mata al marcado y a los que estén a 3 yardas. Al disiparla explota sobre los cercanos: alejate y después que te la quiten.", "If not dispelled, after 10s it kills the target and anyone within 3 yards. Dispelling it bursts on nearby allies: move away, then get it dispelled." },
		{ "Mark of Chaos", "El marcado deja Legion Flames donde pisa y, al terminar, aparece un Infernal en su lugar. Llevalo lejos del raid.", "The marked player leaves Legion Flames behind and an Infernal appears where the mark ends. Take it away from the raid." },
		{ "Hellfire", "El Infernal quema a todos a 10 yardas cada 3 s. Mantenelo lejos del grupo.", "The Infernal burns everyone within 10 yards every 3 seconds. Keep it away from the group." },
		{ "Nether Tear", "Abre un portal cerca que sigue mandando diablillos viles al raid durante 15 s.", "Opens a Nether Portal nearby that keeps sending Fel Imps at the raid for 15s." },
		{ "Phase Explosion", "Los diablillos parpadean y cada salto explota con daño de Fuego a 10 yardas. Matalos rápido.", "The imps blink around and each blink explodes for Fire damage within 10 yards. Kill them fast." },
		{ "Rain of Chaos", "Lluvia de fuego infernal en una zona durante 6 s. Salí de ella.", "A rain of hellfire on an area for 6 seconds. Step out of it." },
		{ "Leeching Strike", "Cada golpe del Felguard enfurecido lo cura. Que lo tome un tanque y quemalo con el resto.", "Every melee hit heals the Enraged Felguard. Have a tank hold it and burn it with the rest." },
	},
},
["ony_01"] = {
	es = { s = "Dragona en tres fases: en tierra hasta 65 %, volando hasta 40 % y de nuevo en tierra con miedo y lava. Traé resistencia al fuego. En Forever pega más que la original.", t = "Fase 1: llevala al fondo de la cueva, de espaldas a la pared y con la cabeza lejos del raid. Fase 3: retomala apenas aterriza; la amenaza se reinicia. Fear Ward o Berserker Rage para el rugido.", h = "Fase 1: tanque y melee. Fase 2: curá las bolas de fuego en el raid repartido y a quien reciba Deep Breath. Fase 3: curá al tanque durante cada miedo; tótem de Tremor si hay chamanes.", d = "Fase 1: desde los costados, nunca delante (aliento) ni detrás (cola). Fase 2: daño a distancia sobre ella y en área a los dragoncitos. Fase 3: volvé a los costados y salí de las grietas de lava.", p = "Fase 1: todos a los costados. Fase 2: repartidos a 10 yardas, lejos de la línea por donde ella cruza la sala. Fase 3: a los costados otra vez, sin pararte sobre las grietas." },
	en = { s = "A dragon in three phases: grounded to 65%, flying to 40%, then grounded again with fear and lava. Bring fire resistance. On Forever she hits harder than the original.", t = "Phase 1: take her to the back of the cave, back to the wall and head away from the raid. Phase 3: pick her up the moment she lands; threat resets. Fear Ward or Berserker Rage for the roar.", h = "Phase 1: tank and melee. Phase 2: heal fireball hits on the spread raid and anyone caught by Deep Breath. Phase 3: heal the tank through each fear; Tremor Totem if you have shamans.", d = "Phase 1: from the sides, never in front (breath) or behind (tail). Phase 2: ranged damage on her and area damage on the whelps. Phase 3: back to the sides and off the lava cracks.", p = "Phase 1: everyone on her sides. Phase 2: spread 10 yards apart, away from the line she crosses the room on. Phase 3: on the sides again, never on the cracks." },
	ab = {
		{ "Flame Breath", "Cono de fuego delante de ella. Solo el tanque va de frente.", "A fire cone in front of her. Only the tank stands in front." },
		{ "Tail Sweep", "Golpe con la cola que daña y tira lejos a quien esté detrás. Nadie atrás.", "A tail swipe that damages and throws back anyone behind her. Nobody stands behind." },
		{ "Wing Buffet", "Golpe de alas delante que empuja y baja la amenaza del tanque. Curá y volvé a ganar amenaza.", "A wing strike in front that knocks back and lowers the tank's threat. Heal and rebuild threat." },
		{ "Fireball", "Fase 2: bolas de fuego sobre jugadores al azar, con daño en área. Separados 10 yardas.", "Phase 2: fireballs on random players with splash damage. Stay 10 yards apart." },
		{ "Deep Breath", "Fase 2: se va a un lado y cruza la sala soltando fuego en línea. Es lo más letal: corré de costado, fuera de su recorrido.", "Phase 2: she moves to one side and crosses the room breathing fire in a line. It is the deadliest part: run sideways out of her path." },
		{ "Onyxian Whelps", "Fase 2: salen dragoncitos de las cuevas laterales. Juntalos y matalos con daño en área.", "Phase 2: whelps pour out of the side caves. Gather them and kill them with area damage." },
		{ "Bellowing Roar", "Fase 3: rugido que asusta a todo el raid y hace brotar lava de las grietas. Fear Ward, Tremor Totem y no pararse sobre las grietas.", "Phase 3: a roar that fears the raid and makes lava erupt from the floor cracks. Fear Ward, Tremor Totem, and stay off the cracks." },
	},
},
}

-------------------------------------------------------------------------------
-- Modelo 3D de cada jefe (números del juego: modelo y criatura), retrato de su cara
-- (Media\Bosses) e íconos de sus habilidades (número de hechizo del juego).
-------------------------------------------------------------------------------
local FACE_DIR = "Interface\\AddOns\\GuildHub\\Media\\Bosses\\"
local MODEL = {
	hyjal_01 = { 136071, 249790 }, hyjal_02 = { 140148, 250070 }, hyjal_03 = { 136165, 250080 }, hyjal_04 = { 140306, 257638 },
	hyjal_05 = { 136065, 249787 }, hyjal_06 = { 138023, 253861 }, hyjal_07 = { 136167, 250074 }, hyjal_08 = { 137771, 250076 },
	hyjal_09 = { 138177, 250075 }, hyjal_10 = { 136184, 250077 }, hyjal_11 = { 136168, 250082 }, hyjal_12 = { 137726, 250078 },
	hyjal_13 = { 136172, 250079 },
	barrow_01 = { 141938, 259867 }, barrow_02 = { 144287, 259866 }, barrow_03 = { 144670, 259907 }, barrow_04 = { 144154, 259902 },
	barrow_05 = { 145087, 259904 }, barrow_06 = { 105317, 259905 }, barrow_07 = { 142070, 259911 }, barrow_08 = { 142071, 259912 },
	barrow_09 = { false, 259913 },
	ony_01 = { 8570, 10184 },
}

local SPELL = {
	hyjal_01 = { ["Heaven's Wrath"] = 1250387, ["Thorns Aura"] = 1250462, ["Wild Slash"] = 1250494, ["Force of Nature"] = 1250316, ["Entangling Roots"] = 1250381 },
	hyjal_02 = { ["Writhing Agony"] = 1271867, ["Gruesome Wail"] = 1271848, ["Beseech the Mists"] = 1315307, ["Renewing Fog"] = 1289927, ["Mournful Blow"] = 1306438 },
	hyjal_03 = { ["Boulder Toss"] = 1291088, ["Chaotic Attack"] = 1294592, ["Prismatic Aegis"] = 1291152, ["Arcane Bloom"] = 1291383, ["Fel Kindling"] = 1290729, ["Phasic Rend"] = 1291146, ["Metamorphosis"] = 1291019 },
	hyjal_04 = { ["Ruination"] = 1272973, ["Ricochet"] = 1272758, ["Storm Leap"] = 1272959, ["Rain of Arrows"] = 1272606, ["Charged Shot"] = 1272771, ["Lightning Aura"] = 1307007, ["Elune's Grace"] = 1272794 },
	hyjal_05 = { ["Lunar Mark"] = 1271351, ["Starfall"] = 1286114, ["Lunar Fire"] = 1270650, ["Lunar Cascade"] = 1288388, ["Singularity"] = 1293989, ["Umbral Mark"] = 1271352 },
	hyjal_06 = { ["Lunar Rage"] = 1306794, ["Moonfire"] = 1280468, ["Glaive"] = 1288471, ["Lucent Beam"] = 1288490, ["Crystallize"] = 1293889, ["Cyclone"] = 1289916 },
	hyjal_07 = { ["Serrated Barb"] = 1287976, ["Biting Chill"] = 1289375, ["Burning Blade"] = 1294270, ["Multi-Shot"] = 1288961, ["Freezing Arrow"] = 1288847, ["Pierce Armor"] = 1288908, ["Howling Wind"] = 1285990 },
	hyjal_08 = { ["Mycosis"] = 1258971, ["Putrefaction"] = 1258041, ["Rotting Breath"] = 1258572, ["Putrid Strike"] = 1258277, ["Spore-Scarred"] = 1258753, ["Spore Explosion"] = 1315458 },
	hyjal_09 = { ["Boiling Scream"] = 1263086, ["Reeking Miasma"] = 1298627, ["Boiling Water"] = 1328846, ["Rotting Spit"] = 1263733, ["Vicious Bite"] = 1263129, ["Piercing Wail"] = 1287735, ["Unstable Possession"] = 1287664 },
	hyjal_10 = { ["Haunt"] = 1269872, ["Shrouding Bolt"] = 1269404, ["Fractured Soul"] = 1269557, ["Tortured Mind"] = 1289435, ["Soul Tether"] = 1270498 },
	hyjal_11 = { ["Hurricane"] = 1289129, ["Mass Insect Swarm"] = 1289133, ["Tranquility"] = 1280634, ["Maul"] = 1289144, ["Starsurge"] = 1280472, ["Barkskin"] = 1289128 },
	hyjal_12 = { ["Crushing Brambles"] = 1334278, ["Rootbound Agony"] = 1270257, ["Emerald Lightning"] = 1270262, ["Breath of Decay"] = 1315237, ["Unstable Dream"] = 1270643, ["Dreamless Waking"] = 1270648 },
	hyjal_13 = { ["Convoke the Spirits"] = 1269047, ["Dreamfall"] = 1269045, ["Wild Form"] = 1269150, ["Dire Laceration"] = 1269603, ["Savage Slam"] = 1269868, ["Dreadful Screech"] = 1269585 },
	barrow_01 = { ["Furious Smash"] = 1304936, ["Frigid Squall"] = 1302882, ["Stalagmite Upheaval"] = 1302987, ["Rime Slam"] = 1302623, ["Blizzard"] = 1311628, ["Snowlder Toss"] = 1302766 },
	barrow_02 = { ["Power Overwhelming"] = 1293537, ["Merciless Flood"] = 1293569, ["Violent Swell"] = 1293604, ["Hydraulic Press"] = 1293599, ["Corrupted Tears"] = 1293401 },
	barrow_03 = { ["Crystal Breaker"] = 1322304, ["Geode Pulse"] = 1305867, ["Amethyst Attunement"] = 1304518, ["Amethyst Expulsion"] = 1305127, ["Unstable Amethyst"] = 1306262 },
	barrow_04 = { ["Ruinous Blight"] = 1292328, ["Dreadful Pierce"] = 1292327, ["Fixate"] = 1308207, ["Coiled Gallows"] = 1292267, ["Binding Webs"] = 1310530 },
	barrow_05 = { ["Totems"] = 1298801, ["Chain Lightning"] = 1302131, ["Flame Nova"] = 1298920, ["Crushing Waters"] = 1301177, ["Furious Assault"] = 1299004 },
	barrow_06 = { ["Eternal Bondage"] = 1292353, ["Primal Attraction"] = 1292375, ["Love Crazed"] = 1292383 },
	barrow_07 = { ["Arcane Orb"] = 1295764, ["Time Stop"] = 1297966, ["Inexorable Advance"] = 1297898, ["Runic Tempest"] = 1295651, ["Overflowing Mana"] = 1297904 },
	barrow_08 = { ["Fan of Knives"] = 1292396, ["Shadowstep"] = 1293181, ["Shadow Barrage"] = 1305053, ["Shadow Pool"] = 1305327, ["Enveloping Shadows"] = 1292989 },
	barrow_09 = { ["Nether Tear"] = 1295984, ["Marks of the Legion"] = 1296016, ["Mark of Doom"] = 1295704, ["Mark of Chaos"] = 1295767, ["Rain of Chaos"] = 1295719, ["Infernal Slash"] = 1295687, ["Hellfire"] = 1295874, ["Leeching Strike"] = 1296665, ["Phase Explosion"] = 1296425 },
	ony_01 = { ["Flame Breath"] = 18435, ["Tail Sweep"] = 15847, ["Wing Buffet"] = 18500, ["Fireball"] = 18392, ["Deep Breath"] = 17086, ["Onyxian Whelps"] = 17646, ["Bellowing Roar"] = 22686 },
}

-- Modelo del jefe: número de modelo y de criatura (la criatura también se aprende al marcarlo).
function G.Model(key)
	local m = key and MODEL[key]
	local learned = key and H.db and H.db.bossNpc and H.db.bossNpc[key]
	return m and m[1] or nil, (m and m[2]) or learned
end

-- Retrato de la cara del jefe.
function G.Face(key)
	return key and MODEL[key] and (FACE_DIR .. key) or nil
end

local function SpellIcon(id)
	if not id then return nil end
	local ok, tex
	if C_Spell and C_Spell.GetSpellTexture then ok, tex = pcall(C_Spell.GetSpellTexture, id)
	elseif GetSpellTexture then ok, tex = pcall(GetSpellTexture, id) end
	return ok and Plain(tex) or nil
end

-------------------------------------------------------------------------------
-- Consulta
-------------------------------------------------------------------------------
function G.Has(key) return key and DATA[key] ~= nil end

local function Section(icon, title, body)
	if not body or body == "" then return "" end
	return ("%s|cffffd100%s|r\n%s\n\n"):format(icon and ("|T" .. icon .. ":14|t ") or "", title, body)
end

-- Texto completo de la guía de un jefe, en el idioma elegido.
function G.Text(key)
	local d = key and DATA[key]
	if not d then return L("|cff888888Todavía no hay guía para este jefe.|r") end
	local t = (H.lang == "en" and d.en) or d.es
	local en = H.lang == "en"
	local RI = H.Data and H.Data.ROLE_ICON or {}
	local out = {}
	out[#out + 1] = "|cffffffff" .. t.s .. "|r\n\n"
	out[#out + 1] = Section(RI.TANK, L("Tanques"), t.t)
	out[#out + 1] = Section(RI.HEALER, L("Sanadores"), t.h)
	out[#out + 1] = Section(RI.MELEE or RI.RANGED, L("Daño"), t.d)
	out[#out + 1] = Section("Interface\\Minimap\\Tracking\\None", L("Posiciones"), t.p)
	if d.ab and #d.ab > 0 then
		out[#out + 1] = "|cffffd100" .. L("Habilidades") .. "|r  |cff777777" .. L("(pasá el mouse por el nombre: descripción del juego)") .. "|r\n"
		local spells = SPELL[key] or {}
		for _, a in ipairs(d.ab) do
			local id = spells[a[1]]
			local tex = SpellIcon(id)
			local icon = tex and ("|T" .. tex .. ":18:18:0:0:64:64:5:59:5:59|t ") or "|cffff8040•|r "
			local name = id and ("|cff71d5ff|Hspell:%d|h%s|h|r"):format(id, a[1]) or ("|cffffffff" .. a[1] .. "|r")
			out[#out + 1] = icon .. name .. " — " .. (en and a[3] or a[2]) .. "\n"
		end
		out[#out + 1] = "\n"
	end
	out[#out + 1] = L("|cff777777Resumen propio armado con información pública; los números son aproximados y pueden cambiar con los parches.|r")
	return table.concat(out)
end

-- Botín conocido de cada jefe: "objeto:veces que salió:veces que se lo mató" (registro público).

-- Botín conocido de cada jefe: "objeto:veces que salió:veces que se lo mató" (registro público).
-- Tabla de botín de cada jefe: objeto o objeto:probabilidad (%).
local DROPS = {
	["barrow_01"] = "278607 279493 278615 278666 278555 278657 18204 278611 278656 278616",
	["barrow_02"] = "278931 278661 279495 278928 278929 278927 278933 278667 278930 278932",
	["barrow_03"] = "278663 278914 278658 278662 278918 278919 278921 278614 278920 279494",
	["barrow_04"] = "279496 278934 278664 278942 278936 278935 278939 278660 278938 278659",
	["barrow_05"] = "278669 278960 278961 278958 278947 278962 278959 278668 278963 279497",
	["hyjal_01"] = "278209 278513 278215 278206 278202 18202 278211 278207 278205 278212 278210 278203 278214 278208 278496 278213 278509 278519 278204",
	["hyjal_02"] = "278416 278503 278227 278424 278422 278426 278417 278508 278413 278414 278419 278425 278420 278514 278421 278418 278510 278226",
	["hyjal_03"] = "278498 278539 278269 278256 278255 278254 278268 278258 278267 278266 278520 278526 278259 278218 278257 278263 279489 278264 278260",
	["hyjal_04"] = "278296 278272 278275 278294 18203 278219 278295 278537 278277 278278 278547 278273 278546 278298 278220 278274 278280 278297",
	["hyjal_05"] = "278300 278500 278302 278221 278310 278524 278308 278306 278538 278301 278304 278311 278299 278303 278309 278307 278305 279487",
	["hyjal_06"] = "278222 278501 278314 278313 278542 278480 278316 278312 278318 278315 278319 278317 278541 278320 278322 278323 278321 278544",
	["hyjal_07"] = "278412 279042 279041 279040 278451 278390 278411 278410 278502 278389 278224",
	["hyjal_08"] = "278251 278216 278497 278270 279486 278253 279485 278239 278247 278511 278248 278237 278236 278240 278271 279484 278250 278238 278217 272403",
	["hyjal_09"] = "280206 278435 279492 278428 278545 278441 278504 278228 278432 278436 278433 278439 278431 278430 278438 278434 279491 278442 278440",
	["hyjal_10"] = "279030 279029 279028 278474 278450 278505 278463 278229 278449 278445 278453",
	["hyjal_11"] = "278455 278443 279488 278506 278456 279490 278269 278259 278407 278408 278457 278454 278409 278447",
	["hyjal_12"] = "278395 278405 278394 278429 278464 278475 278461 278473 278441 266151",
	["hyjal_13"] = "279026 279025 279024 280213 278477 278488 278427 278481 279482 280207 278487 291869",
	["ony_01"] = "18422:100 18423:100 226404:100 18705:40 18205:25 18813:25 17078:25 17068:8 17064:8 17075:8 279047 278549 279033 279032 279031 228162 228165 278552 228166 278551 278553 278550 278548 15410 17067 21106 21108",
}


local KNOWN = {
	barrow_01 = "277172:588:651 278611:85:651 278666:85:651 278657:78:651 278616:76:651 278555:73:651 278656:69:651 278615:63:651 18204:42:651 278607:37:651 279493:15:651",
	barrow_02 = "277178:148:193 278661:31:193 278933:29:193 278929:25:193 278930:24:193 278928:21:193 278927:19:193 278931:18:193 278932:10:193 278667:9:193 279495:3:193",
	barrow_03 = "277179:291:316 278614:46:316 278918:43:316 278662:42:316 278919:38:316 278658:36:316 278663:30:316 278920:29:316 278921:25:316 278914:18:316 279494:6:316",
	barrow_04 = "277174:299:332 278942:47:332 278936:42:332 278939:42:332 278660:41:332 278659:36:332 278664:30:332 278934:29:332 278938:25:332 278935:24:332 279496:9:332",
	barrow_05 = "277175:304:332 278668:48:332 278669:46:332 278958:43:332 278960:38:332 278961:38:332 278963:36:332 278962:31:332 278947:21:332 278959:17:332 279497:12:332",
	barrow_09 = "278988:1:1 278946:1:1 278913:1:1",
	hyjal_01 = "278214:87:649 278204:84:649 278207:83:649 278208:83:649 278206:81:649 278202:78:649 278212:78:649 278215:77:649 278509:76:649 278213:75:649 278203:73:649 278513:69:649 278519:67:649 278210:66:649 278209:59:649 18202:42:649 278211:38:649 278205:37:649 278496:17:649",
	hyjal_02 = "278425:65:400 278421:60:400 278227:56:400 278419:56:400 278510:56:400 278418:52:400 278514:48:400 278420:46:400 278417:44:400 278413:44:400 278508:42:400 278226:41:400 278424:39:400 278426:37:400 278416:35:400 278422:25:400 278414:19:400 278503:15:400",
	hyjal_04 = "278546:9:50 278278:7:50 278547:7:50 278296:7:50 278274:7:50 278275:6:50 18203:6:50 278298:6:50 278280:5:50 278272:5:50 278220:4:50 278294:4:50 278277:4:50 278295:4:50 278537:4:50 278273:4:50 278297:4:50 278219:2:50",
	hyjal_05 = "278304:6:32 278303:6:32 278309:5:32 278221:4:32 278306:4:32 278300:4:32 278310:4:32 278299:3:32 278305:3:32 278302:3:32 278538:3:32 278307:3:32 279487:3:32 278311:3:32 278301:1:32 278524:1:32",
	hyjal_06 = "278542:5:18 278317:3:18 278318:3:18 278320:3:18 278321:3:18 278541:2:18 278322:2:18 278480:1:18 278312:1:18 278313:1:18 278319:1:18 278222:1:18 278501:1:18 278315:1:18 278314:1:18 278544:1:18",
	hyjal_07 = "279042:4:8 278412:4:8 279041:2:8 279040:2:8 278390:2:8 278410:1:8 278389:1:8",
	hyjal_08 = "279486:38:252 278216:35:252 278240:34:252 278511:32:252 278236:29:252 278253:28:252 278237:27:252 279484:27:252 278247:25:252 278250:24:252 278217:24:252 278238:24:252 278270:23:252 279485:22:252 278271:22:252 278239:19:252 278251:16:252 278248:16:252 278497:13:252",
	hyjal_09 = "278435:12:54 279492:12:54 280206:9:54 278442:8:54 278438:8:54 278433:6:54 278439:6:54 278430:6:54 278428:5:54 278434:5:54 278440:5:54 278228:4:54 279491:4:54 278545:4:54 278431:3:54 278432:2:54 278504:1:54",
	hyjal_10 = "279030:27:45 279029:21:45 279028:19:45 278449:10:45 278229:9:45 278474:8:45 278453:7:45 278450:3:45 278445:2:45 278505:1:45",
	hyjal_13 = "279024:2:2 291869:2:2 280207:1:2 278481:1:2 279482:1:2 278427:1:2",
	ony_01 = "279032:133:217 279033:126:217 279031:118:217 18422:84:217 18423:84:217 18705:50:217 228165:26:217 278549:26:217 278551:25:217 228162:24:217 278550:24:217 18205:22:217 17067:21:217 278548:20:217 228166:19:217 278552:17:217 17064:16:217 278553:15:217 17078:14:217 18813:12:217 17068:11:217 279047:8:217 17075:3:217",
}

-------------------------------------------------------------------------------
-- Botín de cada jefe según el historial de la guild
-------------------------------------------------------------------------------
-- Devuelve { {iid, link, n, pct}, ... }, cantidad de veces que se lo mató (con botín).
function G.Loot(key)
	local items, kills = {}, {}
	local nk = 0
	local mapFor = H.BossMap and H.BossMap.MapFor
	if not mapFor or not key then return {}, 0 end
	local cache = {}
	for _, r in pairs(H.G().loot or {}) do
		if type(r) == "table" and not r.del and r.boss and r.iid then
			local k = cache[r.boss]
			if k == nil then k = mapFor(r.boss) or false; cache[r.boss] = k end
			if k == key then
				-- una muerte del jefe = el botín repartido en la misma media hora
				local slot = math.floor((r.at or 0) / 1800)
				if not kills[slot] then kills[slot] = true; nk = nk + 1 end
				local it = items[r.iid]
				if not it then it = { iid = r.iid, link = r.item, n = 0 }; items[r.iid] = it end
				it.n = it.n + 1
				it.last = math.max(it.last or 0, r.at or 0)
			end
		end
	end
	-- lo conocido del registro público (probabilidad) se suma a lo de la guild
	for id, seen, of in (KNOWN[key] or ""):gmatch("(%d+):(%d+):(%d+)") do
		id, seen, of = tonumber(id), tonumber(seen), tonumber(of)
		local it = items[id]
		if not it then it = { iid = id, n = 0 }; items[id] = it end
		it.rate = of > 0 and seen / of * 100 or nil
	end
	-- la tabla de botín completa: todo lo que puede soltar, aunque la guild no lo haya visto
	for entry in (DROPS[key] or ""):gmatch("%S+") do
		local id, pct = entry:match("^(%d+):?([%d.]*)$")
		id = tonumber(id)
		if id then
			local it = items[id]
			if not it then it = { iid = id, n = 0 }; items[id] = it end
			if not it.rate and pct ~= "" then it.rate = tonumber(pct) end
		end
	end
	-- sólo épicos o mejores: fuera los objetos sueltos verdes y azules. Si el juego todavía
	-- no conoce un objeto, se pide y aparece cuando llega.
	local list = {}
	for _, it in pairs(items) do
		it.pct = nk > 0 and math.min(100, it.n / nk * 100) or 0
		local q = C_Item.GetItemQualityByID and Plain(C_Item.GetItemQualityByID(it.iid))
		if q == nil then q = Plain((select(3, C_Item.GetItemInfo(it.iid)))) end
		if q == nil and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, it.iid) end
		if type(q) == "number" and q >= 4 then list[#list + 1] = it end
	end
	table.sort(list, function(a, b)
		local x, y = a.rate or a.pct, b.rate or b.pct
		if x ~= y then return x > y end
		return a.iid < b.iid
	end)
	return list, nk
end

-------------------------------------------------------------------------------
-- Aviso: al entrar a una de estas bandas o al marcar a un jefe
-------------------------------------------------------------------------------
local RAID_FIRST = { { "hyjal", "hyjal_01" }, { "barrow", "barrow_01" }, { "onyxia", "ony_01" } }
local toast
local told = {}

local function Toast(text, key)
	if H.db.guideAuto == false then return end
	if not toast then
		toast = CreateFrame("Frame", "GuildHubBossToast", UIParent, "BackdropTemplate")
		toast:SetSize(300, 58)
		toast:SetPoint("TOP", 0, -150)
		toast:SetFrameStrata("HIGH")
		UI.Backdrop(toast, 0.95, 0.35)
		toast:SetBackdropColor(0.05, 0.05, 0.06, 0.95)
		toast:EnableMouse(true)
		toast:SetMovable(true)
		toast:RegisterForDrag("LeftButton")
		toast:SetScript("OnDragStart", toast.StartMoving)
		toast:SetScript("OnDragStop", toast.StopMovingOrSizing)
		toast:SetClampedToScreen(true)
		toast.icon = toast:CreateTexture(nil, "ARTWORK")
		toast.icon:SetSize(32, 32); toast.icon:SetPoint("LEFT", 10, 0)
		toast.icon:SetTexture("Interface\\Icons\\INV_Misc_Book_09")
		toast.text = UI.Text(toast, "GameFontNormal")
		toast.text:SetPoint("TOPLEFT", 50, -10); toast.text:SetPoint("RIGHT", -28, 0)
		toast.text:SetJustifyH("LEFT"); toast.text:SetWordWrap(false)
		toast.open = UI.Button(toast, L("Ver guía"), 90, 20, function()
			toast:Hide()
			G.Open(toast.key, "guide")
		end)
		toast.open:SetPoint("BOTTOMLEFT", 50, 8)
		toast.loot = UI.Button(toast, L("Botín"), 70, 20, function()
			toast:Hide()
			G.Open(toast.key, "loot")
		end)
		toast.loot:SetPoint("LEFT", toast.open, "RIGHT", 6, 0)
		local x = CreateFrame("Button", nil, toast, "UIPanelCloseButton")
		x:SetSize(22, 22); x:SetPoint("TOPRIGHT", 0, 0)
		x:SetScript("OnClick", function() toast:Hide() end)
		toast:SetScript("OnUpdate", function(self)
			if GetTime() > (self.untilT or 0) and not self:IsMouseOver() then self:Hide() end
		end)
	end
	toast.key = key
	toast.icon:SetTexture(G.Face(key) or "Interface\\Icons\\INV_Misc_Book_09")
	toast.text:SetText(text)
	toast.untilT = GetTime() + 20
	toast:Show()
end

local function InRaidInstance()
	local ok, inInst, kind = pcall(IsInInstance)
	return ok and Plain(inInst) and Plain(kind) == "raid"
end

local function OnZone()
	wipe(told)
	if not InRaidInstance() then return end
	local name = Plain((GetInstanceInfo()))
	if type(name) ~= "string" then return end
	local n = name:lower()
	for _, r in ipairs(RAID_FIRST) do
		if n:find(r[1], 1, true) then
			if told["zone:" .. r[2]] then return end
			told["zone:" .. r[2]] = true
			Toast((L("Estás en %s")):format(name), r[2])
			return
		end
	end
end
H:On("PLAYER_ENTERING_WORLD", function() C_Timer.After(3, OnZone) end)
H:On("ZONE_CHANGED_NEW_AREA", function() C_Timer.After(1, OnZone) end)

H:On("PLAYER_TARGET_CHANGED", function()
	if H.db.guideAuto == false or not InRaidInstance() then return end
	if not UnitExists("target") then return end
	local ok, enemy = pcall(UnitCanAttack, "player", "target")
	if not ok or not Plain(enemy) then return end
	local name = Plain(UnitName("target"))
	local key = name and H.BossMap and H.BossMap.MapFor(name)
	if not key then return end
	-- aprender el número de criatura (para el modelo 3D si faltaba)
	local guid = Plain(UnitGUID("target"))
	local npc = type(guid) == "string" and tonumber((select(6, strsplit("-", guid))))
	if npc and guid:find("^Creature") then
		H.db.bossNpc = H.db.bossNpc or {}
		H.db.bossNpc[key] = H.db.bossNpc[key] or npc
	end
	if told[key] then return end
	told[key] = true
	Toast((L("Jefe: %s")):format(name), key)
end)

-------------------------------------------------------------------------------
-- Sección «Guías de jefes»: lista de jefes a la izquierda; a la derecha su modelo,
-- la guía, el botín y el mapa.
-------------------------------------------------------------------------------
local MAP_DIR = "Interface\\AddOns\\GuildHub\\Media\\Maps\\"
local state = { key = nil, tab = "guide" }

local function BossInfo(key)
	for _, z in ipairs(H.BossMap and H.BossMap.BOSSES or {}) do
		for _, m in ipairs(z.list) do
			if m[1] == key then return L(m[2]), L(z.raid) end
		end
	end
end

local function ListItems()
	local out = {}
	for _, z in ipairs(H.BossMap and H.BossMap.BOSSES or {}) do
		out[#out + 1] = { raid = L(z.raid) }
		for _, m in ipairs(z.list) do out[#out + 1] = { key = m[1], name = L(m[2]) } end
	end
	return out
end

local function Build(f)
	local hdr = UI.Header(f, L("Guías de jefes"))
	hdr:SetPoint("TOPLEFT", 4, -4)
	f.auto = UI.Check(f, L("Avisarme al entrar a la banda o al marcar a un jefe"), function() return H.db.guideAuto ~= false end,
		function(v) H.db.guideAuto = v and true or false end)
	f.auto:SetPoint("TOPRIGHT", -330, -6)

	-- jefes
	local lp = UI.Panel(f)
	lp:SetPoint("TOPLEFT", 0, -30); lp:SetPoint("BOTTOMLEFT", 0, 0); lp:SetWidth(220)
	f.list = UI.List(lp, 26, function(row)
		row.face = row:CreateTexture(nil, "ARTWORK"); row.face:SetSize(22, 22); row.face:SetPoint("LEFT", 6, 0)
		row.text = UI.Text(row, "GameFontHighlightSmall"); row.text:SetPoint("LEFT", 34, 0); row.text:SetPoint("RIGHT", -4, 0)
		row.text:SetWordWrap(false)
		row.sel = row:CreateTexture(nil, "BACKGROUND", nil, 2)
		row.sel:SetAllPoints(); row.sel:SetColorTexture(UI.ACCENT[1], UI.ACCENT[2], UI.ACCENT[3], 0.18)
		row:SetScript("OnClick", function(self)
			if self.item and self.item.key then state.key = self.item.key; H.db.guideSel = state.key; UI.RefreshCurrent() end
		end)
	end, function(row, it)
		if it.raid then
			row.face:Hide()
			row.text:ClearAllPoints(); row.text:SetPoint("LEFT", 6, 0); row.text:SetPoint("RIGHT", -4, 0)
			row.text:SetText("|cffffd100" .. it.raid .. "|r")
			row.sel:Hide()
		else
			row.face:SetTexture(G.Face(it.key)); row.face:Show()
			row.text:ClearAllPoints(); row.text:SetPoint("LEFT", 34, 0); row.text:SetPoint("RIGHT", -4, 0)
			row.text:SetText((G.Has(it.key) and "|cffffffff" or "|cff888888") .. it.name .. "|r")
			row.sel:SetShown(it.key == state.key)
		end
	end)
	f.list:SetPoint("TOPLEFT", 4, -4); f.list:SetPoint("BOTTOMRIGHT", -4, 4)

	-- detalle
	local rp = UI.Panel(f)
	rp:SetPoint("TOPLEFT", lp, "TOPRIGHT", 6, 0); rp:SetPoint("BOTTOMRIGHT")
	f.face = rp:CreateTexture(nil, "ARTWORK"); f.face:SetSize(40, 40); f.face:SetPoint("TOPLEFT", 10, -8)
	f.name = UI.Text(rp, "GameFontNormalLarge"); f.name:SetPoint("TOPLEFT", f.face, "TOPRIGHT", 10, -2)
	f.raid = UI.Text(rp, "GameFontDisableSmall"); f.raid:SetPoint("TOPLEFT", f.name, "BOTTOMLEFT", 0, -4)
	f.tabs = {}
	local prev
	for _, t in ipairs({ { "map", L("Mapa") }, { "loot", L("Botín") }, { "guide", L("Guía") } }) do
		local b = UI.Button(rp, t[2], 76, 22, function() state.tab = t[1]; UI.RefreshCurrent() end)
		if prev then b:SetPoint("RIGHT", prev, "LEFT", -4, 0) else b:SetPoint("TOPRIGHT", -10, -14) end
		b.label, b.key = t[2], t[1]
		f.tabs[#f.tabs + 1] = b
		prev = b
	end
	local body = CreateFrame("Frame", nil, rp)
	body:SetPoint("TOPLEFT", 8, -58); body:SetPoint("BOTTOMRIGHT", -8, 8)
	f.body = body

	-- Guía: modelo 3D (se gira arrastrando) y texto
	f.model = CreateFrame("PlayerModel", nil, body)
	-- quieto: sin animación (la pose de reposo congelada en su primer cuadro)
	local function Freeze(m)
		if m.cam and m.SetCamDistanceScale then pcall(m.SetCamDistanceScale, m, m.cam) end
		if m.FreezeAnimation then pcall(m.FreezeAnimation, m, 0, 0, 0) end
		if m.SetPaused then pcall(m.SetPaused, m, true) end
		if m.SetAnimation and not m.FreezeAnimation then pcall(m.SetAnimation, m, 0) end
	end
	if f.model:HasScript("OnModelLoaded") then f.model:SetScript("OnModelLoaded", Freeze) end
	f.model:HookScript("OnShow", function(self) C_Timer.After(0, function() Freeze(self) end) end)
	f.FreezeModel = Freeze
	f.model:SetPoint("TOPLEFT"); f.model:SetPoint("BOTTOMLEFT"); f.model:SetWidth(220)
	f.model:EnableMouse(true)
	f.model.facing = 0.5
	f.model:SetScript("OnMouseDown", function(self)
		self.dragX = GetCursorPosition()
		self:SetScript("OnUpdate", function(s)
			local x = GetCursorPosition()
			s.facing = s.facing + (x - s.dragX) * 0.012
			s.dragX = x
			pcall(s.SetFacing, s, s.facing)
		end)
	end)
	f.model:SetScript("OnMouseUp", function(self) self:SetScript("OnUpdate", nil) end)
	f.model:EnableMouseWheel(true)
	f.model:SetScript("OnMouseWheel", function(self, delta)
		-- rueda: acercar o alejar la cámara (los jefes grandes se alejan)
		if self.SetCamDistanceScale then
			self.cam = H.Clamp((self.cam or 1) - delta * 0.15, 0.4, 5)
			pcall(self.SetCamDistanceScale, self, self.cam)
		else
			self.zoom = H.Clamp((self.zoom or 0) + delta * 0.1, 0, 0.9)
			pcall(self.SetPortraitZoom, self, self.zoom)
		end
	end)
	f.model:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText(L("Arrastrá para girar · Rueda: acercar"))
		GameTooltip:Show()
	end)
	f.model:SetScript("OnLeave", function() GameTooltip:Hide() end)
	f.modelBg = body:CreateTexture(nil, "BACKGROUND", nil, 2)
	f.modelBg:SetPoint("TOPLEFT", f.model); f.modelBg:SetPoint("BOTTOMRIGHT", f.model)
	UI.Gradient(f.modelBg, "VERTICAL", 0.02, 0.02, 0.03, 0.9, 0.12, 0.10, 0.06, 0.6)
	f.bigFace = body:CreateTexture(nil, "ARTWORK")
	f.bigFace:SetSize(128, 128); f.bigFace:SetPoint("CENTER", f.model, "CENTER")
	f.text = UI.ScrollText(body, "GameFontHighlight")
	f.text:SetPoint("TOPLEFT", f.model, "TOPRIGHT", 12, -2); f.text:SetPoint("BOTTOMRIGHT", -4, 2)
	-- nombres de habilidades con enlace: al pasar el mouse, la descripción del juego
	local holder = f.text.fs:GetParent()
	if holder.SetHyperlinksEnabled then holder:SetHyperlinksEnabled(true) end
	holder:SetScript("OnHyperlinkEnter", function(self, link)
		GameTooltip:SetOwner(self, "ANCHOR_CURSOR")
		if not pcall(GameTooltip.SetHyperlink, GameTooltip, link) then GameTooltip:Hide() return end
		GameTooltip:Show()
	end)
	holder:SetScript("OnHyperlinkLeave", function() GameTooltip:Hide() end)
	holder:SetScript("OnHyperlinkClick", function(_, _, text)
		if IsModifiedClick and IsModifiedClick("CHATLINK") and ChatEdit_InsertLink then ChatEdit_InsertLink(text) end
	end)

	-- Botín
	f.lootHead = UI.Text(body, "GameFontNormalSmall")
	f.lootHead:SetPoint("TOPLEFT", 4, -2); f.lootHead:SetPoint("RIGHT", -4, 0); f.lootHead:SetJustifyH("LEFT")
	f.loot = UI.List(body, 26, function(row)
		row:RegisterForClicks("LeftButtonUp")
		row.icon = row:CreateTexture(nil, "ARTWORK"); row.icon:SetSize(22, 22); row.icon:SetPoint("LEFT", 4, 0)
		row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
		row.name = UI.Text(row, "GameFontHighlight"); row.name:SetPoint("LEFT", 32, 0); row.name:SetPoint("RIGHT", -170, 0); row.name:SetWordWrap(false)
		row.n = UI.Text(row, "GameFontHighlightSmall", nil, "RIGHT"); row.n:SetPoint("RIGHT", -8, 0); row.n:SetWidth(160)
		row:SetScript("OnEnter", function(self)
			if not self.item then return end
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			pcall(GameTooltip.SetItemByID, GameTooltip, self.item.iid)
			GameTooltip:Show()
		end)
		row:SetScript("OnLeave", function() GameTooltip:Hide() end)
		row:SetScript("OnClick", function(self)
			if self.item and self.item.link and IsModifiedClick and IsModifiedClick("CHATLINK") and ChatEdit_InsertLink then
				ChatEdit_InsertLink(self.item.link)
			end
		end)
	end, function(row, it)
		row.icon:SetTexture(H.Char.ItemIcon(it.iid))
		if not it.link then
			local _, link = C_Item.GetItemInfo(it.iid)
			it.link = Plain(link)
		end
		row.name:SetText(it.link or ("|cff888888#" .. it.iid .. "|r"))
		local parts = {}
		if it.rate then parts[#parts + 1] = ("|cffffd100%s%%|r"):format(it.rate >= 10 and ("%d"):format(math.floor(it.rate + 0.5)) or ("%.1f"):format(it.rate)) end
		if it.n > 0 then parts[#parts + 1] = (L("|cff40ff40guild %d/%d|r")):format(it.n, f.lootKills or 0) end
		row.n:SetText(table.concat(parts, "  "))
	end)
	f.loot:SetPoint("TOPLEFT", 0, -20); f.loot:SetPoint("BOTTOMRIGHT")
	f.lootEmpty = UI.Text(body, "GameFontDisable", L("Todavía no hay botín registrado de este jefe. Se va llenando solo con lo que la guild saca en cada banda."), "CENTER")
	f.lootEmpty:SetPoint("CENTER"); f.lootEmpty:SetWidth(400)

	-- Mapa: la imagen de la sala del jefe, con su proporción
	f.map = body:CreateTexture(nil, "ARTWORK")
	f.mapNone = UI.Text(body, "GameFontDisable", L("Este jefe no tiene mapa."), "CENTER")
	f.mapNone:SetPoint("CENTER")
	f.mapHint = UI.Text(body, "GameFontDisableSmall", L("Las posiciones de tu core se dibujan desde Cores / Raid → Asignaciones → Mapa."), "CENTER")
	f.mapHint:SetPoint("BOTTOM", 0, 2)
	local function FitMap()
		local w, h = body:GetWidth(), body:GetHeight() - 18
		if not w or w <= 0 or not h or h <= 0 then return end
		local mw, mh = w, w * 440 / 640
		if mh > h then mh = h; mw = h * 640 / 440 end
		f.map:ClearAllPoints()
		f.map:SetPoint("TOP", body, "TOP", 0, 0)
		f.map:SetSize(mw, mh)
	end
	body:SetScript("OnSizeChanged", FitMap)
	f.FitMap = FitMap
end

-- Cámara de los jefes grandes: más lejos para que entren enteros.
local CAM = { hyjal_12 = 2.6, hyjal_08 = 1.8, ony_01 = 2.2, barrow_02 = 1.6 }

local function Refresh(f)
	state.key = state.key or H.db.guideSel or "hyjal_01"
	f.auto:Refresh()
	f.list:SetItems(ListItems())
	local key = state.key
	local name, raid = BossInfo(key)
	f.face:SetTexture(G.Face(key))
	f.name:SetText(name or "?")
	f.raid:SetText(raid or "")
	for _, b in ipairs(f.tabs) do
		b.text:SetText(b.key == state.tab and ("|cffffd100" .. b.label .. "|r") or b.label)
	end
	local guide, loot, map = state.tab == "guide", state.tab == "loot", state.tab == "map"
	f.model:SetShown(guide); f.modelBg:SetShown(guide); f.text:SetShown(guide); f.bigFace:Hide()
	f.loot:SetShown(loot); f.lootHead:SetShown(loot); f.lootEmpty:Hide()
	f.map:SetShown(false); f.mapNone:SetShown(false); f.mapHint:SetShown(map)
	if guide and f.shownKey == key then
		-- ya está dibujado: no tocar el texto (ni su desplazamiento) ni el modelo
	elseif guide then
		f.shownKey = key
		f.text:SetText(G.Text(key))
		local display, npc = G.Model(key)
		local shown = false
		f.model:ClearModel()
		if display then shown = pcall(f.model.SetDisplayInfo, f.model, display) end
		if not shown and npc then shown = pcall(f.model.SetCreature, f.model, npc) end
		f.model.facing, f.model.zoom = 0.5, 0
		f.model.cam = CAM[key] or 1
		pcall(f.model.SetFacing, f.model, 0.5)
		pcall(f.model.SetPortraitZoom, f.model, 0)
		if f.model.SetCamDistanceScale then pcall(f.model.SetCamDistanceScale, f.model, f.model.cam) end
		C_Timer.After(0.25, function() if f.model.SetCamDistanceScale then pcall(f.model.SetCamDistanceScale, f.model, f.model.cam) end end)
		f.FreezeModel(f.model)
		C_Timer.After(0.2, function() f.FreezeModel(f.model) end)
		local face = G.Face(key)
		f.bigFace:SetTexture(face)
		f.bigFace:SetShown(not shown and face ~= nil)
	elseif loot then
		local list, kills = G.Loot(key)
		f.lootKills = kills
		f.loot:SetItems(list)
		f.lootHead:SetText(L("|cffffd100%|r probabilidad conocida · |cff40ff40guild|r lo que sacó la guild") ..
			(kills > 0 and (L(" (%d veces muerto)")):format(kills) or "") .. L(" · Mayús+clic: enlazar"))
		f.lootEmpty:SetShown(#list == 0)
	else
		f.map:SetTexture(MAP_DIR .. key)
		f.FitMap()
		f.map:Show()
	end
end

UI.RegisterPage("guides", "Guías de jefes", "Interface\\Icons\\INV_Misc_Book_11", Build, Refresh, 47)

-- Abre la sección en un jefe y una pestaña (guide, loot o map).
function G.Open(key, tab)
	if key and BossInfo(key) then state.key = key; H.db.guideSel = key end
	if tab then state.tab = tab end
	UI.ShowPage("guides")
end

-- redibujar el botín cuando llegan entregas o nombres de objetos
local lootSoon = H.Debounce(0.5, function()
	if UI.IsPageShown("guides") and state.tab == "loot" then UI.RefreshCurrent() end
end)
H:On("GET_ITEM_INFO_RECEIVED", function() if UI.IsPageShown("guides") and state.tab == "loot" then lootSoon() end end)
H:On("GH_DATA_CHANGED", function(coll) if coll == "loot" then lootSoon() end end)

-- Todos los objetos de las tablas de botín (para el buscador de objetos).
function G.AllItems()
	local out, seen = {}, {}
	for _, src in ipairs({ DROPS, KNOWN }) do
		for _, s in pairs(src) do
			for id in s:gmatch("(%d+)[:%d.]*") do
				id = tonumber(id)
				if id and id > 1000 and not seen[id] then seen[id] = true; out[#out + 1] = id end
			end
		end
	end
	return out
end
