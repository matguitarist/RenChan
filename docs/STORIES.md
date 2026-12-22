# RenChan — User stories

Source of truth for what RenChan builds. Brief: `docs/BRIEF.md`. Research: `docs/research/`.
The roadmap is the "RenChan Roadmap" project in Thimble. Snapshot pages are named in `Screens:`.
Test games: `Tests/Fixtures/` holds tiny generated Ren'Py games (one per version line); `[live]` lines run against real games in `~/Games/RenPy`.

---

## M1 Play any Ren'Py game (0.1.0)

### S-001 Add a game
As the user, I drop a game folder, a `.app` or a zip on the window (or use File › Add Game…, ⌘O), and it appears in the library with its title and icon.
Screens: library-empty, library
UX: empty library says "Drop a Ren'Py game here" with an Add Game… button; a zip is unpacked into RenChan's folder after showing its size; a folder that isn't a Ren'Py game is refused in one line naming what was missing (`game/`).
Acceptance:
- [unit] Finds the base folder in a plain folder, a `.app` (`Contents/Resources/autorun`) and a zip with one top folder.
- [unit] Zip extraction refuses paths that escape the target (Zip Slip).
- [self] Dropping each fixture adds one game; dropping it again doesn't add a duplicate.
Status: done

### S-002 Detect the Ren'Py version
As the user, I see each game's Ren'Py version and whether it is Python 2 or 3 in its details.
Screens: game-details
Depends: S-001
Acceptance:
- [unit] Reads `vc_version.py` + `__init__.py`, then `log.txt`, `script_version.txt`, `lib/` names, then the `.rpyc` header, in that order, and says which one it used.
- [unit] Every fixture version line (6.99, 7.4, 7.8, 8.0, 8.3, 8.6) is detected with the right Python line.
- [live] 20 real games detected; none with the wrong Python line.
- 2026-11-23, 3 of 20: Eden (8.5.3), Eternum (8.3.2) and Cosy Cafe (8.3.2), all read from vc_version.py as Python 3.
Waiting: the [live] line needs 17 more real games (Plan › "Pick 20 real test games"), with 7.x and 6.99 among them.
Status: doing

### S-003 Get a runtime
As the user, the first time I play a game, RenChan downloads the runtime it needs from renpy.org with progress, checks it, and keeps it for other games.
Screens: runtime-download, runtimes
Depends: S-002
UX: a sheet with the version, size and progress; Cancel keeps nothing half-done; the Runtimes page lists each runtime, its size, the games using it and Remove.
Acceptance:
- [unit] Picks 7.8.7 for Python 2 games from 7.4 on, the newest 8.x for Python 3 games, and the exact version for older games.
- [unit] A checksum mismatch deletes the download and reports it.
- [live] Downloads and unpacks 7.8.7 and 8.6.1; their Python starts. (`RENCHAN_LIVE=1 swift test --filter Live`, passed 2026-11-22)
Status: done

### S-004 Play a game
As the user, I press Play (⌘Return) and the game opens natively, running from a working copy so the original is never changed.
Screens: library, game-details
Depends: S-003
UX: the button reads Play, then Playing… with a Stop item in the Game menu; Intel-only runtimes show "Runs under Rosetta" before the first launch.
Acceptance:
- [unit] The working copy is an APFS clone; on another volume, RenChan asks before a full copy.
- [self] A fixture game launches, writes its `.rpyc` files only into the copy, and the original's checksum is unchanged.
- [live] A Windows-only Ren'Py 8 game and a 7.x game play on Apple Silicon.
- 2026-11-23: Eden (8.5.3), Eternum (8.3.2) and Cosy Cafe (8.3.2), Mac builds, each played 6 s on 8.6.1 from an APFS clone with HOME in a temp folder; the originals were not touched.
Waiting: the [live] line still needs a Windows-only Ren'Py 8 game and a 7.x game.
Status: doing

### S-005 See why a game didn't start
As the user, when a game quits with an error, RenChan shows Ren'Py's traceback and log, with Copy and Show in Finder, and offers to try the game's exact Ren'Py version.
Screens: launch-error
Depends: S-004
Acceptance:
- [self] A fixture with a broken script shows the traceback with file and line.
- [unit] "Try exact version" is offered only when the default runtime differs from the detected one.
Status: done

### S-006 Library grid and list
As the user, I browse games as a cover grid or a list (⌘1 / ⌘2), search by title (⌘F), and sort by title, added, or last played.
Screens: library, library-list
Depends: S-001
Acceptance:
- [snap] Grid and list in light and dark, English and French.
- [self] Search narrows as I type; sort survives a relaunch.
Status: done

### S-007 Open saves
As the user, I open a game's save folder from its details, and RenChan shows where the saves are and how many there are.
Screens: game-details
Depends: S-002
Acceptance:
- [unit] Finds `config.save_directory` from `options.rpy`/`.rpyc` or the folder Ren'Py created.
Status: done

### S-008 Remove a game
As the user, I remove a game from the library; RenChan deletes its working copy and asks separately before touching saves. The original is never deleted.
Depends: S-004
Acceptance:
- [self] Removing deletes the copy, keeps saves, keeps the original.
Status: done

## M2 A library worth keeping (0.2.0)

### S-009 Playtime and last played
As the user, I see how long I've played each game and when I last played it.
Screens: game-details, library-list
UX:
- Flow: Play → the game quits, even with an error → the inspector's Playtime and Last Played update; the list has a Playtime column; Sort › Playtime.
- Surface: inline, in a "Play" section of the inspector and a list column (values on screen, nothing to open).
- States: never played "Never"; while playing "Playing now"; under a minute "Less than a minute". If RenChan quits while a game runs, the time counts up to the game's last log line.
- Words: "Playtime" / « Temps de jeu », "Last Played" / « Dernière partie », "Never" / « Jamais », "Playing now" / « En cours ».
- Access: VoiceOver reads "Playtime, 3 hours, 20 minutes".
Acceptance:
- [unit] Time counts from launch to quit; a crash still records it.
Status: done

### S-010 Details from VNDB
As the user, I match a game to VNDB and get its cover, developer, release date and description, and my own edits stay when I refresh.
Screens: game-details, vndb-search
UX:
- Flow: inspector "Find on VNDB…" (or Game › Find on VNDB…, ⇧⌘D) → sheet "Find on VNDB" with the title already searched → pick a result → "Use This Game" (Return) → cover, developer, release date and description fill in. Escape cancels and changes nothing.
- Matched: the Details section shows developer, released, description (four lines, "More" opens the rest), "Open on VNDB", and a … menu with "Refresh from VNDB" and "Unlink from VNDB".
- Cover: right-click › "Choose Cover…" picks an image; "Reset Cover" goes back to VNDB's cover or the game's own art. A chosen cover is never replaced by a refresh.
- Surface: a sheet (one short task that finishes or cancels); details inline in the inspector.
- States: searching shows a spinner in the list; no results "No games on VNDB match “…”." with the field to try another title; offline "VNDB can't be reached. Check your connection and try again." inline under the field.
- Words: "Find on VNDB…" / « Chercher sur VNDB… », "Use This Game" / « Utiliser ce jeu », "Refresh from VNDB" / « Actualiser depuis VNDB ».
- Access: Return picks the selected result, arrows move in the list; VoiceOver reads title, developer and year per row.
Acceptance:
- [unit] A title search returns candidates; a manual cover is kept on refresh.
- [live] Matches three known games. (`RENCHAN_LIVE=1 swift test --filter Live`, passed 2026-11-22)
Status: done

### S-011 Labels, rating and notes
As the user, I add labels, a rating and notes to a game, and filter the library by label, rating, or status (not started, playing, finished).
Screens: game-details, library-filtered
UX:
- Flow: inspector "My Game" section → Status picker (Not Started, Playing, Finished), five stars, labels (type and Return adds one, × removes it), notes (saved as you type). Playing a game moves Not Started to Playing.
- Filter: toolbar Filter menu with Status, Rating ("3 Stars or More"…) and each label; the button fills when a filter is on; "Clear Filters" in the menu and in the empty state.
- Surface: inline in the inspector; a toolbar menu for the filter (a few choices tied to one control).
- States: no labels "No labels"; nothing matches "No Games Match These Filters" with "Clear Filters".
- Words: "Status" / « Statut », "Not Started" / « Pas commencé », "Playing" / « En cours », "Finished" / « Terminé », "Rating" / « Note », "Labels" / « Étiquettes », "Notes" / « Notes ».
- Access: stars are one control with a value ("3 stars") and increment/decrement; labels are buttons "Remove label Romance".
Status: done

### S-012 Back up saves
As the user, I back up a game's saves with one click, see past backups by date, and restore one.
Screens: game-details, save-backups
UX:
- Flow: inspector "Back Up Saves" (or Game › Back Up Saves, ⌥⌘B) → a backup with today's date, the inspector's Saves section says when the last backup was made. "Backups…" (Game › Save Backups…) → sheet "Save Backups" listing each backup with its date, number of saves and size → "Restore…" asks "Restore the saves from <date>?" with "Restore" → RenChan backs up the current saves first, then restores. Move to Trash removes a backup (it can come back from the Trash).
- Surface: a button inline; the list in a sheet; a confirmation dialog for Restore.
- States: no saves folder yet "Found the first time you play" and the buttons off; no backups "No backups yet" with "Back Up Now"; while the game plays, Restore is off with "Quit the game to restore".
- Words: "Back Up Saves" / « Copier les sauvegardes », "Save Backups" / « Copies des sauvegardes », "Restore…" / « Restaurer… », "Before restore" / « Avant restauration ».
- Access: the list is a Table; Return on a row asks to restore.
Acceptance:
- [unit] A restore keeps a backup of the saves it replaces.
Status: done

### S-013 Update a game to a new version
As the user, I point a game at its new version's folder or zip; its labels, playtime, filter and mods carry over.
Screens: game-details
UX:
- Flow: Game › Update to New Version… (⇧⌘U), right-click, or the inspector's Files › Update… → a panel opens beside the current version → pick the new folder, .app or zip → "Update “Eternum 0.9.5” to Eternum-0.10-pc.zip?" with Update → the game keeps its place, playtime, status, rating, labels, notes, cover and save backups, and the next Play makes a fresh working copy.
- Surface: an open panel, then a confirmation dialog (it changes which files the game plays).
- States: playing "Quit Eternum before updating it."; the same version "Eternum already plays this version."; another game's files "This version is already in the library as …"; not a game or not a zip: the same one-line refusals as Add Game.
- Words: "Update to New Version…" / « Mettre à jour vers une nouvelle version… », "Update" / « Mettre à jour ».
- Access: the dialog's Update is the default button; Escape cancels.
Acceptance:
- [unit] An update keeps the id, playtime, status, rating, labels, notes, VNDB details and cover, and clears a runtime picked for the old version.
- [self] A folder update and a zip update; the old version's files are untouched and RenChan's copy of an old zip is removed.
Status: done

### S-028 Discover games on VNDB
As the user, I search VNDB for Ren'Py games, see where each one is sold or downloaded, and the game I add after visiting one of those pages gets its VNDB details.
Screens: discover
UX:
- Flow: sidebar Discover → popular Ren'Py games until I type → search (Return) in the toolbar field; "Ren'Py Only" toggle → pick a game → inspector "Where to Get It" lists releases (official first) with buttons such as Itch.io, Steam, Patreon → the page opens in the browser → I download and drop the game on RenChan → it is linked to that entry.
- Surface: a sidebar page (a place to come back to) with the inspector.
- States: loading spinner; offline "VNDB Can't Be Reached" with Try Again; no results; a game already in the library shows "In Library" and "Show in Library".
- Words: "Discover" / « Découvrir », "Where to Get It" / « Où l’obtenir », "Fan release" / « Version de fans ».
- Notes: VNDB hosts no games, so RenChan opens the store pages; itch.io and Steam need the person's own account.
Acceptance:
- [unit] A Ren'Py-only search, popular games when the search is empty, official releases first, title matching for the added game.
- [self] Only a game with a matching title, added after opening a page, is linked.
- [live] Finds Eternum among Ren'Py games with an official release and its links.
Status: done

### S-029 Get a game's new version
As the user, from a game linked to VNDB, I open the page where its new version is downloaded, then update it.
Screens: game-details
UX:
- Flow: inspector Files › New version › "Get It" menu (official download pages) → browser → Update… with the downloaded file (S-013).
- Words: "Get It" / « Obtenir ».
Acceptance:
- [self] Get It lists official pages only, each once.
Status: done

### S-030 Find games already on this Mac
As the user, RenChan finds the Ren'Py games already in my Applications, Games, Downloads and Desktop folders, and I add the ones I want at once.
Screens: find-games, library-empty
UX:
- Flow: File › Find Games on This Mac… (⇧⌘O) or the empty library's button → sheet "Find Games on This Mac" while it looks → each new game with a checkbox (all on), its Ren'Py version and path → "Add 2 Games" (Return). "Look in Another Folder…" scans a folder I pick.
- Surface: a sheet (one short task); the scan reads only and never opens a game.
- States: looking (spinner and words); nothing new "No New Games Found"; games already in the library are left out; RenChan's own copies are never listed.
- Words: "Find Games on This Mac…" / « Trouver les jeux sur ce Mac… », "Add 2 Games" / « Ajouter 2 jeux ».
Acceptance:
- [unit] Finds Mac builds and game folders (game/ with renpy/ or lib/) two levels down; skips other apps, bare game/ folders and RenChan's folder.
- [self] Finds a folder game and a Mac build; adds only the chosen ones.
Status: done

## M3 Screen filters (0.3.0)

### S-014 Turn on a filter
As the user, I pick a filter for a game (Sharpen, CRT, Night warmth, Grayscale, Protanopia, Deuteranopia, Tritanopia) and it applies the next time it plays.
Acceptance:
- [unit] On 7.7+/8.2+ the loader sets `config.layer_transforms[None]`; on 7.4.6–7.6 it uses `camera`; below 7.4 the picker is off and says why.
- [live] Each filter shows on an 8.6 and a 7.8 game.
- [self] The filter file lands in the working copy only, and leaves when the filter is off.
UX:
- Flow: select a game → inspector › Screen Filter › Filter (None, Sharpen, CRT, Night Warmth, Grayscale; Color Blindness: Protanopia, Deuteranopia, Tritanopia) → Strength slider → Play.
- Surface: inline in the inspector (one value of the selection).
- States: None hides Strength; a runtime before 7.4.6 disables the picker and says why; while playing, "Changes show the next time you play."
- Words: "Screen Filter" / « Filtre d’écran », "Strength" / « Intensité », "Color Blindness" / « Daltonisme ».
Status: done

### S-015 Tune a filter live
As the user, I change a filter, its strength, or my own filter's code while the game runs and see it change in the game.
Acceptance:
- [unit] RenChan writes the filter's state (strength, passes, a key that changes with the code) to a file the loader reads twice a second; None keeps the loader on 7.7+ and 8.2+, drawing nothing.
- [live] Grayscale started at 0 turns gray once the file says 1; Grayscale switches to Sepia while the game runs; a shader with a mistake keeps Grayscale and reports the compiler's error (7.8.7 and 8.6.1).
- [self] Another filter or strength while playing is written for the game.
UX:
- Flow: game playing → inspector › Screen Filter › Filter or Strength → the game changes within a second. Saving your own .glsl file while the game runs does the same. A shader that doesn't compile keeps the last filter, and an orange note under the filter shows the compiler's error (also in the Log).
- Surface: the same inline picker and slider as S-014.
- Words: "Changes show in the game within a second, including edits saved to your own filter's file." / "The game kept the last filter: this one didn't compile. …"
Status: done

### S-016 Add my own shader
As the user, I add a `.glsl` fragment shader with a small JSON header and it shows up as a filter.
Acceptance:
- [unit] A file needs a header with a name and some code; a broken file in the folder is skipped; a filter whose file is gone plays without a filter.
- [live] A Sepia shader turns red brown on 7.8.7 and 8.6.1.
- [self] An added filter is listed and played.
UX:
- Flow: inspector › Screen Filter › Add Filter… → open panel (.glsl) → copied into RenChan's Filters folder and picked for this game → listed under "Your Filters" in every game's picker. "Show Filters Folder" opens the folder.
- States: no header, no name or no code → a notice that shows the header to write; file gone → "(missing)" in the picker and an orange note.
- Words: "Add Filter…" / « Ajouter un filtre… », "Your Filters" / « Vos filtres ». Format in docs/custom-filters.md.
Status: done

## M4 Mods (0.4.0)

### S-031 FSR sharpening and upscaling
As the user, I pick "FSR" as a filter and a game made for 720p looks sharp in fullscreen: AMD FidelityFX FSR 1 (MIT), RCAS sharpening always, EASU upscaling when Ren'Py can hand over the game's own resolution. MetalFX is out: Ren'Py draws with OpenGL in its own process.
Acceptance:
- [live] FSR draws on 7.8.7 and 8.6.1; a hard edge stays sharper than with bilinear scaling (4 px of ramp against 6).
- [live] FSR draws on the game's images (the master layer) only: an edge in a screen stays as hard as without FSR (0 px of ramp).
- [unit] FSR Upscale is two passes, the first at the game's resolution (`gl_drawable_resolution=False`).
UX:
- Flow: Screen Filter › Filter › FSR Upscale or FSR Sharpen → Strength sets RCAS sharpness, live.
- States: FSR Upscale explains itself under the slider: the game's pictures are upscaled from its own size; text and menus stay sharp.
- Words: "FSR Upscale" / « Agrandissement FSR », "FSR Sharpen" / « Netteté FSR ». License in THIRD-PARTY.md.
Status: done

### S-017 Install a mod
As the user, I drop a mod (zip, `.rpa`, `.rpy`) on a game and it appears in that game's Mods list, stored by RenChan, not in the game. Walkthrough mods are mods: the same import covers them.
Acceptance:
- [unit] Zip Slip is refused; a zip's `game/` folder is found at any depth.
- [self] A mod is added and kept by RenChan; a mod no game uses leaves the library.
UX:
- Flow: inspector › Mods › Add Mod… (zip, folder, .rpy/.rpyc/.rpa) or drop on the Mods section → copied to RenChan's Mods folder → on, last in the list.
- States: empty explains drop and that the game is never changed; not a mod / no scripts / Zip Slip → a notice saying why.
- Words: "Add Mod…" / « Ajouter un mod… », "Remove from This Game" / « Retirer de ce jeu ».
Status: done

### S-018 Turn mods on and off, and order them
As the user, I switch each mod on or off and drag to set load order; the next launch uses exactly that set.
Acceptance:
- [self] Turning a mod off removes its files from the working copy before launch.
- [unit] A later mod wins a shared file; turning mods off brings back the game's own files.
- [live] A placed mod runs in real Ren'Py 7.8.7 and 8.6.1.
UX:
- Flow: a switch per mod; drag rows, or Move Up / Move Down in the context menu, to set the order. Mods on → the game plays from a second clone (play-modded).
Status: done

### S-019 Conflicts
As the user, I'm warned when two enabled mods replace the same file or screen, and told which one wins.
- [unit] Shared files (with the winner) and shared screen names are found.
UX:
- States: an orange line per conflict under the list, also written to the log at launch.
Status: done

### S-020 Modded saves stay apart
As the user, modded play keeps its own saves by default, and my saves are backed up before the first modded launch.
Acceptance:
- [unit] Launch sets `RENPY_PATH_TO_SAVES` to the game's modded save folder when any mod is on.
- [live] Saves land in the modded saves folder, not ~/Library/RenPy.
- [self] Modded saves stay apart, after one "Before mods" backup.
Status: done

### S-021 Install URM
As the user, I add my own copy of Universal Ren'Py Mod once and turn it on for any game with one switch.
- [self] A library mod goes on another game in one step.
UX:
- Flow: Mods › Add from Library › Universal Ren'Py Mod. One copy in the library serves every game.
Status: done

### S-032 Read a walkthrough beside the game
As the user, I keep a game's PDF or text walkthrough (like Eternum's on itch.io) in RenChan and read it in a window that floats above the game, back at the page I left.
Screens: walkthrough, game-mods
Acceptance:
- [unit] A PDF is copied in; a file named .pdf that isn't one (an expired itch.io link) is refused; text works; other files are refused.
- [self] Added, opens with its pages, page remembered, fake refused with why, removed with its file.
UX:
- Flow: inspector › Walkthroughs › Add Walkthrough… or drop (also on Mods) → Open, or Game › Show Walkthrough (⇧⌘J) → window titled "<walkthrough> — <game>", at the last page.
- Surface: its own window (kept open beside the game), pinned above other apps by default; the pin toggles it.
- States: empty explains drop and itch.io; not really a PDF → says the link may have expired; removed → "Walkthrough Removed".
- Words: "Walkthrough" / « Soluce », "Float Above Game" / « Garder au-dessus du jeu », "Find in Walkthrough".
Status: done

## M5 Mod API and tools (0.5.0)

### S-022 Developer console
As the user, I switch on Ren'Py's console (Shift+O) and fast skip for a game, and keep on the walkthrough a game has built in.
Acceptance:
- [unit] The dev tools file goes in the copy and leaves when all are off.
- [live] config.console and config.fast_skipping are on in real 7.8.7 and 8.6.1.
- [live] Game's Walkthrough turns a game's `default walkthrough = False` on in real 7.8.7 and 8.6.1; Desirium's `walkthrough` reads True (2026-11-26).
UX:
- Flow: inspector › Ren'Py › Console (Shift+O), Fast Skip (>), Game's Walkthrough switches; used from the next launch.
- Game's Walkthrough: on/off values named walkthrough, show_walkthrough, walkthrough_enabled… in the store or persistent data are set on each time the game's defaults are set (new game, load, rollback), so Desirium shows its hints beside choices in old saves too. Games without one aren't changed.
- Words: "Console (Shift+O)" / « Console (Maj+O) », "Fast Skip (>)" / « Avance rapide (>) », "Game's Walkthrough" / « Soluce du jeu ».
Status: done

### S-023 RenChan mod API
As a mod author, I write a mod with a `renchan-mod.json` manifest and the `renchan` module (on start, after load, menu entry, keymap, own state kept outside saves) that works on Ren'Py 7.4+ and 8.x.
Acceptance:
- [unit] The sample mod loads on the 7.8 and 8.6 fixtures.
- Docs in `docs/MODDING.md`.
- [live] A template mod and a checker mod use on_start, menu_entry, keymap and state in real 7.8.7 and 8.6.1.
- [self] The API file sits beside the mods in the modded copy.
UX:
- In game: F8 opens a small Mods menu with each mod's entries.
Status: done

### S-024 New mod from a template
As a mod author, I create a mod for a game from a template and open it in my editor; RenChan reloads it on relaunch.
Acceptance:
- [unit] The template uses the API; files added later go in at the next launch.
- [self] New Mod makes a mod from the template and plays it.
UX:
- Flow: inspector › Mods › New Mod… → alert with a Name field → Create → mod on for this game, script opened in the default editor. Row context menu › Show in Finder. The row shows version · author · files from the manifest.
Status: done

## M6 Ready to share (1.0.0)

### S-025 Signed, notarized, updates
As the user, I download a notarized RenChan that updates itself (Sparkle).
Acceptance:
- [live] `tools/release.sh` signs with Developer ID, notarizes and staples: `spctl` accepts the app and the DMG as "Notarized Developer ID" (0.7.1, 2026-11-23).
- [live] The feed (appcast.xml on the latest GitHub release) offers the new version, signed with the app's SUPublicEDKey.
- [unit] Sparkle stays off in test runs and in builds without a real key (`Updater`).
Status: done

### S-026 French everywhere
As the user, every screen reads well in French.
Acceptance:
- [snap] APP_LANG=fr tools/snap.sh shoots all 18 pages in French; reviewed 2026-11-22: no clipped French, French spacing, vous throughout.
Status: done

### S-027 Compatibility report
As the user, I see per game whether it ran, on which runtime, and can export that for a bug report.
Acceptance:
- [unit] The report lists each game with its last run; at most 20 runs are kept per game.
- [self] A run is recorded with its runtime and outcome; the report lists it.
UX:
- Flow: inspector › Ren'Py › Last Run ("Worked on Ren'Py 8.6.1", relative date). File › Export Compatibility Report… (Markdown, shown in Finder) or Copy Compatibility Report.
Status: done

## M7 New versions (0.6.0)

### S-033 Know when a new version is out
As the user, I set a game's itch.io page or F95zone thread, and RenChan tells me when a newer version is out.
Screens: library, game-details, settings
Depends: S-013
UX:
- Flow: inspector › Files › Watch › Watch Page… → alert with the page field → Watch → checked at once, then once a day (Settings › General › New Versions) and with Game › Check All for New Versions (⇧⌘K). A newer version shows "New 1.1" on the card, "Version 1.1 is out" in the inspector, and a notification once. The row's menu: Open Page, Check Now, Dismiss This Version, Change Page…, Stop Watching.
- States: not checked yet; "Page shows 0.9"; "Version 1.1 is out" in the accent; "Couldn't check: The page needs a login." in orange.
- Words: "Watch Page…" / « Suivre une page… », "Game Version" / « Version du jeu », "New 1.1" / « Nouvelle 1.1 ».
- Polite: one page every 3 s, at most once every 20 h per game, nothing downloaded.
Acceptance:
- [unit] Versions compare the way people write them (0.10 > 0.9, v1.2 = 1.2, 0.9a > 0.9); itch.io download names and F95zone titles give the newest version; only itch.io pages and F95zone threads are accepted; a dismissed version stays hidden; the game's own version comes from config.version or its folder name.
- [live] The real Eternum itch.io page gives 0.9 or later; a real F95zone thread gives the version in its title.
- [self] A newer version on a page shows on the game; Dismiss hides it.
Status: done

### S-034 Import from F95Checker
As the user, I bring my F95Checker library into RenChan, and each game watches its F95zone thread.
Screens: find-games
Depends: S-030, S-033
UX:
- Flow: File › Import from F95Checker… → F95Checker's db.sqlite3 from its usual folder, or a file panel → the Find Games sheet titled "Import from F95Checker", listing its games that are on this Mac, with how many aren't → Add N Games. Games already in the library start watching their thread.
Acceptance:
- [unit] The database is read without being changed; relative executables use F95Checker's default folder; an .app or a game folder is found from an executable's path.
- [self] Games on this Mac are listed with their thread and version; games elsewhere are counted, not listed.
Status: done

## M8 Saves (0.7.0)

### S-035 Browse a game's saves
As the user, I see each save of a game with its picture, name, place, date and playtime.
Screens: saves
Depends: S-012
UX:
- Flow: inspector › Saves › "N Saves", or Game › Browse Saves… (⇧⌘B) → the Saves window: saves newest first on the left, the chosen one on the right. Saves / Modded Saves when the game has both. Context menu: Show in Finder, Move to Trash… (confirmation; it can come back).
- Words: "Browse Saves…" / « Parcourir les sauvegardes… », "Page 1, slot 3" / « Page 1, emplacement 3 », "Quick 2" / « Rapide 2 ».
Acceptance:
- [unit] Ren'Py's save zips are read (stored and deflated); a file that isn't one is left out; -LT1 is dropped from the slot's name.
- [live] A save made by real Ren'Py 7.8.7 and 8.6.1 is listed with its name and picture.
- [self] Saves are listed newest first with their name and picture.
Status: done

### S-036 Change a save's variables
As the user, I change a save's on/off values, numbers and text, and the game loads it as usual.
Screens: saves
Depends: S-035
UX:
- Flow: the Saves window reads the chosen save's variables with the game's own Ren'Py (a few seconds, "Reading the save with Ren'Py…"); toggles for on/off, fields for numbers and text, other values shown read-only; a dot marks a change; Save Changes (⌘S) backs up the saves ("Before editing a save"), writes, and reads the save again; Revert drops the changes. Refused while the game plays.
- How: RenChan's save tool is a Ren'Py command in RenChan's copy of the game, run without a window. It reads the save with the game's real classes, changes the values in the save and in its rollback records (loading rolls back to the start of the statement), and signs the save with this Mac's key, so Ren'Py loads it without asking.
Acceptance:
- [unit] Values must fit their kind (numbers, on/off, text); the tool goes in the copy only.
- [live] On real 7.8.7 and 8.6.1: points, a name and a flag are changed, a list is refused, and Ren'Py loads the save with the new values and no warning.
- [self] Variables are read; a change is backed up first, then written.
Status: done

## M9 Everyday care (0.8.0)

### S-037 Open from the Finder and the Dock
As the user, I double-click a `.rpa`, use Open With › RenChan on a game zip, or drop a game folder on the Dock icon, and RenChan adds the game, or asks which game the mod is for.
Screens: add-mod
Depends: S-001, S-017
UX:
- Flow: a game folder, `.app` or game zip → added as if dropped on the window (a zip still asks first). A `.rpa`, `.rpy`, `.rpyc`, a mod zip or folder, or a walkthrough → sheet "Add “0x52_URM.rpa” to Which Game?" with a Game picker (the selected game first) → Add (Return) or Cancel (Escape).
- States: an empty library says "Add the game first, then open … again to add it to that game."
- Words: "Add “%@” to Which Game?" / « Ajouter « %@ » à quel jeu ? ».
- Notes: RenChan is the default app for `.rpa` files and an Open With choice for `.rpy`, `.rpyc` and zips; folders only from the Dock.
Acceptance:
- [unit] A zip with game/ beside renpy/ or lib/ (two folders down at most) or a Mac build is a game; a zip of scripts is a mod; a game folder is a game, a folder of scripts a mod.
- [self] An opened game folder is added; an opened `.rpy` asks with the selected game, and Add puts it on that game.
- Opening a game folder with `open -n -a RenChan.app --env APP_STORE=/tmp/…` starts RenChan and adds it (checked 2026-11-23).
Status: done

### S-038 Back up saves before each play
As the user, my saves are backed up before every launch, so a bad choice, a broken mod or an edit can be undone.
Screens: save-backups, settings-general
Depends: S-012
UX:
- Flow: Play → when anything in the saves folder is newer than the newest backup, RenChan backs it up ("Before playing") → the newest five such backups stay; backups the person made, and those before a restore, mods or an edit, are never pruned.
- Setting: Settings › General › Saves › "Back up saves before each play" (on).
- Words: "Before playing" / « Avant de jouer », "Back up saves before each play" / « Copier les sauvegardes avant chaque partie ».
Acceptance:
- [unit] No saves, or nothing changed since the last backup: no backup; seven changed launches keep five; a manual backup stays.
- [self] A launch after a change makes one; with the setting off, none.
Status: done

### S-039 Pick a game's language
As the user, I pick which of a game's translations it starts in, including one a translation mod adds, or go back to its original language.
Screens: game-details
Depends: S-004, S-018
UX:
- Flow: inspector › Ren'Py › Language: Game’s Choice, Original Language, then each translation (from `game/tl/<name>/`, the game's `.rpa` archives, and its mods that are on) → used from the next launch.
- States: no translations hides the row; a picked translation that is gone shows "French (missing)".
- How: RenChan writes `zz_renchan_language.rpy` (`config.language`) into its copy only. Ren'Py remembers the last language in its preferences, so Game’s Choice starts in the one last used; Original Language clears it.
- Words: "Language" / « Langue », "Game’s Choice" / « Choix du jeu », "Original Language" / « Langue d’origine ».
Acceptance:
- [unit] Languages come from tl/ folders, mod paths and RPA-2.0/3.0 indexes; None is left out; the file goes in the copy and leaves with Game’s Choice.
- [live] On real 7.8.7 and 8.6.1, a game with a French translation starts in French with "Bonjour", keeps it under Game’s Choice, and Original Language goes back to "Hello".
- [self] The game's translations are listed; the file lands in the copy and leaves.
Status: done

### S-040 Change persistent data
As the user, I see and change what a game remembers across saves (endings seen, gallery flags) and unlock every image in its gallery.
Screens: saves-persistent
Depends: S-036
UX:
- Flow: Saves window › "Persistent Data" (the first row) → its values, edited like a save's (toggles, numbers, text; Save Changes ⌘S) → "Gallery Images: 42 images" with "Unlock All…" → "Mark all 42 images as seen?" → Unlock All Images. Every change backs up the saves first ("Before editing a save").
- Games with their own gallery (Cosy Cafe keeps `lucy_img_main8_201_unlocked`, `gallery_lucy1`…) ignore seen images: "Unlock Values: 238 of 240 off" with "Turn All On" turns on every on/off value whose name has "unlock" or "gallery", and with a search, "Turn On 12 Shown" turns on the matching ones. Both wait for Save Changes.
- A save's page has the same "Unlock Values" row: Eden opens each character's renders and scenes from cards gated by `ravenaUnlocked`, `yukiUnlocked`… kept in the save, not in persistent data.
- Turn All On reaches every on/off value whose name has unlock, gallery, seen, ending, achiev(ement), replay, complete or cleared.
- "Scenes Seen: 30 of 120" with "Mark All Seen…" marks every label of the game as played, which unlocks replays made with Ren'Py's Replay (it checks seen labels). Seen labels are kept apart from seen dialogue, so Skip still stops at unread text.
- Lists and dictionaries open up (three levels, 5,000 values at most): Eden's `persistent.renders` shows as `renders[0].unlocked` with the item's name ("Hawaiian Dream") under it, so Turn All On and search reach them. Tuples, sets and objects stay read-only.
- How: RenChan's save tool runs Ren'Py without a window; Ren'Py has already loaded the persistent data, the tool changes it and saves it Ren'Py's own way, signed for this Mac. Unlock marks each image the game defines as seen (`persistent._seen_images`), which is what Ren'Py galleries check. Ren'Py's own fields (starting with _) are not shown.
- Values the game sets as you play but hasn't set yet are found in its code (`persistent.gallery_lillian = True`, `== True`, SetField) and listed as off, "Not set by the game yet", so Turn All On reaches them: City Devil Restart's 28 gallery switches. Numbers set the same way (Echoes of Allure's `highest_chapter_completed`, which opens chapters and early replays) can be typed in.
- "Unlock Lists: 74 to add" with "Add All…" → "Add 74 names to the game's unlock lists?" → Add All. A list or set in the persistent data whose name has an unlock word gets every name the game's own code would add to it: string literals passed to the functions that add to it, followed through functions that pass their argument on (Echoes' `scene_replay_end("ch05_quickie")` → `_mark_scene_replay_unlocked`), and every scene for a replay list that holds scene names (Desirium's `replay_gallery_unlocked`). Desirium: 9 girls and 66 scenes; Echoes of Allure: 62 scene replays and 3 bonus galleries.
- Words: "Unlock Lists" / « Listes de déblocage », "Add All…" / « Tout ajouter… », "Not set by the game yet" / « Pas encore défini par le jeu ».
- Words: "Persistent Data" / « Données persistantes », "Unlock All…" / « Tout débloquer… ».
Acceptance:
- [live] On real 7.8.7 and 8.6.1: an int and a flag are read and changed, _ fields and unknown names are refused, values inside a list of dictionaries and a dictionary change, a tuple and a missing index are refused, images are unlocked, two unplayed scenes are marked as seen, and the game sees all of it without asking.
- Eden (8.5.3, a copy of its persistent data in a temp HOME): 60 gallery entries listed with their names, the 59 that were off turned on (2026-11-23).
- [unit] A game's own unlock values are found by name (unlock, gallery) among on/off values only.
- [live] On real 7.8.7 and 8.6.1: a gallery switch never set is listed and set, an unknown one is refused, and Add All fills a set and a list with the names the game's functions add, so the game sees all of it.
- Desirium 0.12.5a, Echoes of Allure 10.0.3 and City Devil Restart 0.4.0 (8.6.1, clones in a temp HOME): 9 + 66, 62 + 3 names added and 28 switches found (2026-11-26).
- [self] Values are read, Unlock backs up then unlocks, Add All backs up then fills the lists, a change is sent.
Status: done

### S-041 Change saves with care
As the user, I see exactly what Save Changes will write, write the same change into every save at once, and keep the values I change often at the top.
Screens: saves
Depends: S-036, S-040
UX:
- "Show Only the 12 Changes" appears above the variables once anything is changed, so Turn All On never writes what I didn't see.
- "Save to All Saves…" next to Save Changes (a save's page, two saves or more) → "Write 4 changes into all 9 saves?" → one backup, then every save gets the values it has; the others are left as they are. Eden: turn on the four character cards in every save in one go.
- Right-click a variable → "Pin to Top" / "Unpin": pinned values (money, affection) come first for that game, in every save and in persistent data.
- A backup made before the first save holds only the persistent data: the Backups list shows "—" for Saves, and the log says "Backed up the persistent data".
- Language names follow RenChan's language: a game's "french" folder shows as "Français" in French.
Acceptance:
- [live] On real 7.8.7 and 8.6.1: one change is written into two saves, and the second save reads it back.
- [unit] Translation folders show in the person's language; unknown ones keep their name.
- [self] Save to All Saves sends one change and every slot; a pinned variable is kept with the game.
- Snapshots: saves (pinned row, Save to All Saves…), game-language (inspector scrolled to Language), light and dark, English and French.
Status: done

### S-042 A gallery of the game's pictures
As the user, I see every picture of a game (its CGs and renders) in RenChan, without playing it or unlocking anything.
Screens: gallery
Depends: S-036
UX:
- Flow: inspector › Files › Pictures › "Gallery…" (or Game › Gallery…, ⌥⌘G) → "Gallery of Eden": All Pictures and each folder on the left with counts, a grid of thumbnails, Search Pictures. Click a picture → large view with Previous/Next (← →), Copy (⌘C), Export… (⌘E, the game's own bytes), Back to All (Esc).
- Interface pictures (gui/, ui/, buttons, icons) are hidden; the toolbar's Interface Pictures shows them. Refresh lists them again after an update.
- How: Ren'Py lists each picture once (loose files first, as Ren'Py does, then archives: the file, offset and length, with the leading bytes Ren'Py 7 keeps in the index). RenChan keeps that list and reads the bytes itself, so the gallery opens at once next time, even while the game plays. Nothing is written to the game.
- Words: "Gallery" / « Galerie », "All Pictures" / « Toutes les images ».
Acceptance:
- [live] On real 7.8.7 and 8.6.1: a loose picture and one in a real RPA-3.0 archive (leading bytes in the index) are listed, read byte for byte, and decoded.
- [unit] Bytes come from a file, or from an archive's parts in order; folders, names and interface pictures are told apart.
- [self] The gallery lists 8 pictures, hides the interface one, keeps its list, and decodes a picture.
- Eden (8.5.3, a temp clone): 13,127 pictures in 176 folders listed in 2.4 s, 13,125 of them inside cache.rpa; sampled ones read as WebP (2026-11-23).
Status: done

### S-043 Details for games VNDB doesn't know
As the user, every game in my library has a clean title, a cover, and details, even when VNDB doesn't know it.
Screens: library, inspector › Details, Find Details sheet, inspector › Files › Watch
Depends: S-010, S-033
UX:
- The game itself, offline: its own name (`config.name` in options.rpy, the Mac app's Info.plist, or the compiled options.rpyc, even inside an .rpa archive) and a cover from its main menu picture, also read from its archives. Flat template backgrounds and soft gradients are skipped for a menu, cover or title picture with detail.
- Titles made from folder names are tidied once: no version ("echoes of allure 10.0.3" → "Echoes of Allure"), CamelCase split ("CityDevilRestart" → "City Devil Restart"), all-lowercase capitalized. A title the person typed is never touched.
- After a game is added (and once for older games): its watched itch.io page or F95zone thread, then an exact title match on VNDB, itch.io, then Steam. Steam goes through SteamKit (store details, portrait cover).
- Game › Find Details… (⇧⌘D), was Find on VNDB…: VNDB · itch.io · Steam tabs, and "Or paste a link to its itch.io, Steam or F95zone page" → Use Link. No match on VNDB says so, with Search itch.io and Search Steam.
- F95zone is opt-in: RenChan reads only a thread the person linked (watch page or pasted link) and never searches the site. F95zone shows a login page to visitors, so RenChan says "The page needs a login. RenChan can't read it." instead.
- Details: Developer (click to show only their games), Tags, description, Open on itch.io, Refresh, Remove These Details.
- A new version on a watched page fetches its changelog: the itch.io devlog post naming the version (else the newest), or the thread's Changelog spoiler. Files › What's New in 1.1 › Show.
- Filter: Developer and Tags (the 20 most common); search matches developers.
Limits found:
- itch.io search hides adult games from visitors, so they match only by a watched or pasted page.
- Steam's search knows few adult Ren'Py games.
Acceptance:
- [live] A real itch.io page gives title, author, tags, cover and description, and a devlog post; a real Steam page gives details and a cover; an F95zone thread reports its login wall.
- [unit] RPA-3.0 index and file bytes, config.name in a compiled script, Info.plist name, flat pictures refused, title tidying, itch page, search and devlog, Steam search and details, F95 thread title, overview, tags and changelog.
- [self] Folder names are tidied, old raw titles once, typed titles never; developer and tag filters and search; a link to another site is refused; Remove These Details.
- Echoes of Allure, CityDevil Restart, DESIRIUM (temp copies): names from their options.rpyc and Info.plist; Echoes' and Desirium's covers come from their archives (2026-11-27).
- Snapshots: find-details-none, game-other-details, library-by-developer, light and dark, English and French.
Status: done

## M10 Unlock with less fuss (done)

### S-044 Game's Walkthrough only when the game has one
As the user, I see the Game's Walkthrough switch only for games that ship a walkthrough mode, such as Desirium.
Depends: S-040
UX:
- The switch shows when the scripts define a bool named like `walkthrough`, `walkthrough_on` or `*_walkthrough_enabled` (`default`, `define` or a python block, in loose .rpy files or the compiled scripts in the archives, as S-043 reads config.name; translations are skipped). A switch already turned on stays visible so it can be turned off.
- Read once per version of the game's files, off the main thread, after it is added or updated; the help names the game's own switch.
Acceptance:
- [unit] A switch is found in source and in a compiled Default statement (Ren'Py 7 and 8 pickles); a screen action, dialogue, a picture folder and a number aren't one; translations are skipped.
- [self] A game whose scripts define walkthrough_on gets the switch; a game without one doesn't.
- The six games in the library (read only): Desirium → `walkthrough` (0.05 s); Eternum, Cosy Cafe, Eden, Echoes of Allure and City Devil Restart → none, at most 0.2 s each. Echoes and City Devil have no walkthrough mode of their own (2026-11-27).
- Snapshots: game-language, game-runtime, light and dark.
Status: done

### S-045 Suggest the chapter value
As the user, I see a suggested value for chapter counters (Echoes' `highest_chapter_completed`) in persistent data, so unlocking a chapter gallery doesn't need guessing.
Screens: saves-persistent
Depends: S-040
UX:
- The highest number the scripts compare the counter against or set it to is offered as "Set to 10" / « Mettre à 10 » beside the value, while the value is lower; it waits for Save Changes.
- Followed through the code: `highest_chapter_completed = max(chapter_num, …)` and `init_chapter(10)` setting `store.chapter_num` give 10; a literal comparison (`>= 4`) counts too. Only counters of progress or unlocks (chapter, episode, day, act, part, stage, season, progress, or an unlock word) get one, so a text size or a volume doesn't.
Acceptance:
- [live] On real 7.8.7 and 8.6.1: a counter set from max(chapter_num, …) with init_chapter(3) and init_chapter(7) suggests 7; an unset counter checked in an if statement is listed with 4.
- [unit] A suggestion shows only for a number below it.
- [self] The persistent data's counter offers 3; an on/off value offers nothing.
- Echoes of Allure 10.0.3 (8.6.1, a temp clone and HOME): `highest_chapter_completed` → 10. Desirium's settings (text size, volume) get none. Eternum's persistent data now opens (2026-11-27, see FIXLOG).
- Snapshots: saves-persistent, light and dark, English and French.
Status: done

### S-046 Unlock Everything…
As the user, one button unlocks a game's images, scenes, replays and unlock lists, with one backup first.
Screens: saves-persistent
Depends: S-040
UX:
- Saves › persistent data › Everything › "Unlock Everything…" → "Unlock 40 images, 90 scenes, 5 list entries and 12 values?" → Unlock Everything: one backup, then in one Ren'Py run the unlock values (off switches turned on, counters set to their suggestion, S-045), the unlock lists, every scene, every image. What there's none of is left out of the question.
- It waits while the page has unsaved changes ("Save or revert your changes first.") or the game plays.
- Words: "Everything" / « Tout », "Unlock Everything…" / « Tout débloquer d’un coup… » (Unlock All… is already « Tout débloquer… »), "%lld list entries" / « %lld entrées de liste », "%lld values" / « %lld valeurs ».
Acceptance:
- [live] On real 7.8.7 and 8.6.1: one run sets an unset gallery switch and a chapter counter to 5, fills a set, and marks scenes and images as seen, and the game sees all of it.
- [unit] Unlock Everything turns on off switches and raises counters only.
- [self] One backup, the off switches and the counter's suggestion are sent, and the images, scenes, names and values come back.
- Temp clones in a temp HOME (8.6.1): Echoes of Allure 1 value (chapter 10), 65 names, 295 scenes, 3,395 images in 3.1 s; Cosy Cafe 133 values, 203 scenes, 20,265 images; Eternum 1 value, 435 scenes, 14,178 images (2026-11-27).
- Snapshots: saves-persistent, light and dark, English and French.
Status: done

### S-047 Walkthrough mods from F95zone threads
As the user, when a linked F95zone thread names a walkthrough mod, RenChan offers it on the game's Mods page.
Screens: game-mods
Depends: S-043, S-021
UX:
- Only from a thread the person linked (watched page or pasted link); RenChan never searches the site. It reads the thread once when the game's Mods are first shown, and again with "Look Again".
- Mods › each offered mod: its name, "From the F95zone thread · mega.nz", Open (the download page in the browser, since download sites need one) → the person drops the download on Mods as before.
- Found on a line of the first post that names a walkthrough mod ("Walkthrough Mod: MEGA - PIXELDRAIN"), a link whose text does ("Echoes Walkthrough Mod by Nova", a mod's own thread), or under such a heading or spoiler. A walkthrough alone (a PDF guide) and other mods aren't offered.
- A login wall is said as such: "The F95zone thread needs a login, so RenChan can't read its mods…" with Open Thread.
Limits found:
- F95zone shows its login page to visitors for adult games' threads, so for most games RenChan can only open the thread.
Acceptance:
- [unit] Walkthrough mods are found on a line, in a link's text, and under a spoiler; a PDF walkthrough, a gallery mod, a soundtrack and member links aren't; masked links show their host.
- [live] A real thread open to visitors is read with its mods; an adult one reports its login wall.
- [self] A linked thread's mods are kept with the game; a test run never reads F95zone.
- Snapshots: game-mods, light and dark, English and French.
Status: done

## M11 F95zone sign-in (done)

### S-048 Sign in to F95zone
As the user, I sign in to F95zone once, so RenChan can read the adult threads I link to games (changelogs, walkthrough mods), and new versions are checked even without it.
Screens: settings-accounts, game-mods
Depends: S-047
UX:
- F95zone has no public API. Versions come from its version endpoint (sam/checker.php, the one F95Checker uses), which answers for any thread without a sign-in; the thread's page is the fallback.
- Settings › Accounts › F95zone: Not signed in · Sign In… → a window with F95zone's own login page; RenChan never sees the password. Once the page says the person is signed in, RenChan keeps F95zone's cookies in the Keychain and closes the window. Signed in: "Signed In As <name>" · Sign Out.
- The cookies go only to f95zone.to, through a session whose cookies stay in memory; the web view's own store is private and thrown away.
- Mods › a thread behind a login: "Sign In to F95zone…" beside Open Thread; when F95zone stops accepting the sign-in: "Sign In Again…". Signing in reads the threads that showed a login again.
Acceptance:
- [unit] The version endpoint's answer gives each thread's version; a sign-in keeps only F95zone's cookies, as session cookies; it is saved in and removed from the Keychain.
- [live] An adult thread's version is read without a sign-in, and matches what the page check gives.
- [self] Signing in keeps the sign-in (in the test run's in-memory Keychain) and sends it only to F95zone; signing out forgets it.
- Snapshots: settings-accounts, light and dark, English and French.
Status: done

## M12 Everyday trust (0.12.0)

### S-049 When a game's original is gone
As the user, when a game I added was moved, deleted or is on a disk that isn't connected, RenChan says so, still plays its own copy, and never deletes the last copy for good.
Screens: game-missing
Depends: S-004, S-008, S-013
UX:
- Files › Location: "“Eden.app” was moved or deleted. RenChan plays its own copy." with Locate… in place of Show in Finder. A disk that isn't connected is named. Checked off the main thread at launch and each time RenChan comes to the front.
- Locate… takes the folder or .app: the same version is pointed at and everything stays; another version becomes an update, which asks first.
- Mods, languages and the cover come from RenChan's working copy when the original is gone; a modded copy made from it leaves its saves out (S-020).
- Remove and Update: when RenChan holds the last copy (the original is gone, or the zip was deleted), that copy goes to the Trash and the question says so.
- Words: "Locate…" / « Localiser… ».
Acceptance:
- [unit] A missing original is told from a disk that is away; the last copy is found for a folder, an .app and a zip; a copy made from the working copy has no saves.
- [self] A moved original is reported and still plays, with mods; Locate keeps the copy and playtime, and another version asks to update; Remove and Update move the last copy to the Trash; Play with no files says so.
- Snapshots: game-missing, light and dark, English and French.
Status: done

### S-050 Continue where I left off
As the user, I go back to the game I played last without looking for it: from the Game menu, or from RenChan's Dock icon.
Depends: S-009
UX:
- Game › Continue “Eternum” (⇧⌘Return) plays the last game played and selects it in the library; "Continue Last Game", dimmed, before any game was played.
- Right-click the Dock icon › Continue Playing: the five games played last, without those playing now.
- Words: "Continue “%@”" / « Reprendre « %@ » », "Continue Playing" / « Reprendre ».
Acceptance:
- [unit] Recent games are newest first, never one not played.
- [self] Nothing is offered before a first play; after one, the menu and the Dock menu offer that game.
Status: done

### S-051 Sort the list by its columns
As the user, I click a column's header in the list to sort by it, and click again to turn the order around.
Screens: library-list
Depends: S-006
UX:
- Title, Rating, Date Added, Last Played and Playtime sort. Titles start from A, the others from the newest or highest. The Sort menu has the same sorts plus Ascending and Descending, so the grid gets them too.
- Games that tie (never played, not rated) stay in title order. The sort and its direction survive a relaunch.
Acceptance:
- [unit] Each way, with ties by title.
- [self] A header click turns the order around; another sort starts in its usual order.
- Snapshots: library-list, light and dark, English and French.
Status: done

## Later
- Download Windows-only Steam games with SteamCMD.
- `renchan` CLI and MCP server.
- Windows and Linux apps reusing `Resources/RenChanRuntime/`.

## Dropped
- A Rust reimplementation of Ren'Py: real games need Ren'Py's own Python and API.
- Wine fallback: Whisky is dead and the native runtime covers Ren'Py games.
