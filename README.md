# GuildHub

All-in-one guild management addon for **WoW Forever** (Interface 16001). Everything lives in one window, and data is shared automatically between guild members who use the addon, so the board, events, cores and records are the same for everyone.

*Gestión de gremio todo en uno para WoW Forever. Versión en español más abajo.*

**Current version:** 1.3.0 — see [CHANGELOG.md](CHANGELOG.md)

## Features

- **Guild board:** announcements, pinned posts, important notices and a "since your last visit" summary.
- **Calendar and events:** raids, dungeons, PvP, transmog and custom events, with banners, one-click sign-ups and a role summary.
- **Cores / raid teams:** sizes, raid days, loot rules, roles and groups, plus a composition check for buffs and cooldowns. Members can be imported in bulk from CSV.
- **Members:** member list with a full profile for each person. It shows gear, talent tree, stats, resistances, gear history and recent performance. A right-click menu lets you whisper, invite or add to a core.
- **Crafters:** who in the guild can make each item. You can search, filter and sort, and item tooltips show crafters anywhere in the game.
- **Raid analysis:** every boss pull is saved automatically. Includes rankings, per-night and per-day trends, attendance, deaths, consumables and CSV export.
- **Detailed combat logs:** temporarily disabled to keep the addon light. The game's own damage meter still feeds raid analysis.
- **Boss progress:** attempts, kills, best and average times per boss.
- **Loot:** automatic loot history, officer assignments, soft reserves in tooltips, and items won but never equipped.
- **Raid tools:** cooldown and buff trackers, plus auto-invite by whisper keywords.
- **Bilingual:** Spanish and English.

## Installation

1. Download this repository, or a release.
2. Copy the `GuildHub` folder to `World of Warcraft\_forever_\Interface\AddOns\`.
3. Restart the game. Open GuildHub from the minimap button or with `/gh`.

Everyone in the guild should run the same version so that shared data and pictures show up for all.

## Tools (optional, separate from the addon)

The `tools` folder is **not** part of the addon and is not needed to play. These tools run on your PC, outside the game.

### `tools/GuildHub-Logs.html` — combat log processor

**Currently disabled in the addon** (GuildHub no longer loads its data). A local web page (Chrome or Edge) that reads the game's `WoWCombatLog` files and saves a compressed, detailed copy of each boss pull into GuildHub. It powers the **Detailed log** window: timelines, spells, rotation, consumables and comparisons.

- It runs entirely on your PC. Nothing is uploaded anywhere.
- It remembers your log folder and your GuildHub folder, and it only reads new lines on each run.
- The page includes setup steps and an FAQ, in Spanish and English.

Usage: open the file in Chrome or Edge, pick the folders, then press process and save. Run `/reload` in game to load the new data.

### `tools/ConvertBanners.ps1` — event banners

A PowerShell script that converts your own images (.jpg, .png, .bmp) into the `.tga` banners used by calendar events. Put the images in a `Banners` folder next to `GuildHub`, then run the script and restart the game.

### `tools/Package.ps1` — release package

Builds `GuildHub-<version>.zip`, ready to upload. It leaves out personal log data (the `Datos` folder).

## License

© GuildHub. All rights reserved. You may download and use the addon. Copying, modifying or redistributing the code requires permission.

---

## Español

**GuildHub** junta en una sola ventana todo lo que el gremio necesita: tablón, calendario con inscripciones, cores, fichas de miembros con equipo y árbol de talentos, artesanos, banco, análisis de bandas, progreso por jefe e historial de botín. Todo se sincroniza solo entre los miembros que tienen el addon.

**Instalación:** copiá la carpeta `GuildHub` a `World of Warcraft\_forever_\Interface\AddOns\` y reiniciá el juego. Para abrirlo, usá el botón del minimapa o `/gh`.

**Herramientas (aparte del addon):** la carpeta `tools` no es parte del addon.

- `GuildHub-Logs.html` (desactivado por ahora en el addon) es una página local (Chrome o Edge) que procesa el registro de combate del juego y guarda en GuildHub el detalle de cada intento: línea de tiempo, hechizos, rotación, consumibles y comparaciones. Todo queda en tu PC.
- `ConvertBanners.ps1` convierte tus imágenes en banners para los eventos del calendario.
