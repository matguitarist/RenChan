# RenChan — Fix log

## 2026-12-24 The build could install an app with a broken signature

Symptom: `./build.sh` said "installed … (signed: …)", but the app's signature didn't verify.
Cause: the script took the first certificate listed, which can be listed and still not sign, and hid codesign's failure with `|| true`.
Fix: `build.sh` tries each certificate on a small file and uses the first that signs, stops when compiling, signing or verifying fails, and replaces the installed app only after that.
Rule: Never hide a signing failure. Verify the finished app before it replaces the one that works.

## 2026-12-21 Removing or updating a game could delete its last copy for good

Symptom: Remove from Library says "The game you added … stay where they are", but when that game had been deleted since (Eden.app), or its zip had, RenChan deleted the only copy left, for good. Update to New Version did the same with the old version.
Cause: `remove` and `applyUpdate` took every copy in RenChan's folder as one that can be made again, without checking that the original was still there.
Fix: `Originals.lastCopies` names the folder that holds the last copy (the unpacked zip, else a working copy); both actions put it in the Trash first, keep the game when that fails, and their questions say so. Mods, languages and Play read the working copy when the original is gone, instead of failing with "Couldn't clone …".
Test: `theLastCopyOfAGameIsFound`; self-test "S-049 removing a game whose original is gone moves RenChan's copy to the Trash" and "S-049 an update moves the last copy of the old version to the Trash".
Rule: a copy is only disposable while the thing it was made from exists; check the original at the moment of deleting, not when the copy was made.

## 2026-12-21 Persistent data was changed even when its backup failed

Symptom: Unlock All, Mark All Seen, Add All and persistent changes say "RenChan backs up the saves first", but when that backup failed (a full disk, a folder that can't be written), the change went ahead with no way back and no message.
Cause: three copies of "back up before editing"; the one these actions used ignored the error with `try?`. The backup before the first modded launch was also marked as done when it failed.
Fix: one `backUpBeforeEditing` that throws, used by every action that writes to saves; the backup before mods is tried again at the next launch when it fails.
Test: self-test "S-040 persistent data isn't changed when its backup fails".
Rule: a safety step that a sentence on screen promises must stop the action when it fails; never `try?` it.

## 2026-12-21 Removing or updating a big game froze RenChan

Symptom: the window stopped answering for a moment after Remove from Library or Update on a game with many files (Cosy Cafe has 44,000 in RenChan's folder; deleting that many takes about 2 seconds).
Cause: `remove` and `applyUpdate` deleted whole game folders on the main thread.
Fix: `Discard.setAside` renames the folder out of the way at once and it is deleted in the background; one cut short by a quit is finished at the next launch.
Test: `aDiscardedFolderIsGoneAtOnceAndFoundAgainAfterAQuit`; self-test "removed games are deleted in the background, leaving nothing behind".
Rule: deleting is disk work proportional to the person's data too: rename first, then delete off the main thread.

## 2026-12-10 A restore that fails leaves the saves empty

Symptom: when restoring a save backup failed partway (a save in the backup that couldn't be read), the game's saves in `~/Library/RenPy` and in the working copy's `game/saves` were gone or half copied; only the "Before restore" backup still held them, and the working copy's saves had no backup at all.
Cause: `SaveBackups.restore` removed each saves folder and then copied the backup into its place, so a copy that failed after the removal left nothing whole behind.
Fix: `SaveBackups.restore` copies the backup beside each saves folder (".<name>.restoring") and swaps it in with `FileManager.replaceItemAt`, keeping the old saves aside until the swap is done. Checked in `SaveBackupTests.aRestoreThatFailsKeepsTheCurrentSaves`.
Rule: replace a folder that holds people's data by building the new one beside it and swapping it in one step (`replaceItemAt`), never by removing the old one first.

## 2026-11-27 Persistent Data failed on Eternum, and missed what games check in if statements

Symptom: Saves › Persistent Data on Eternum showed "Exception: Character expects its what argument to be a string". In every game, values the code only checks in an `if` statement (`if persistent.endings_count >= 4:`) or in screen code held in plain lists were never found, so they weren't listed as "Not set by the game yet".
Cause: the save tool runs in the game's store, where the game's names hide Python's: Eternum defines a character called `id`, so `id(o)` called it; and the store's `list` and `dict` are Ren'Py's revertable kinds, so `isinstance(o, list)` was false for the plain lists inside compiled statements and the walk never opened them. The walk also kept only ids of objects it had seen, so a freed temporary's id could hide a later object.
Fix: the tool takes the functions it uses from Python's builtins at its start, the walk checks against the builtin list, tuple, set and dict, keeps each object it has seen, and reads the code in a fixed order.
Test: live "theGamesOwnUnlocksAreFoundAndFilled" (an unset counter checked only in an if statement, fails on the old code); Eternum (8.6.1, a temp clone) reads 10 values and 435 scenes.
Rule: Python that RenChan runs inside a game shares the game's store: take builtins from the builtins module, never by bare name, and check types against the builtin ones.

## 2026-11-25 Dropping several zips asked about the last one only; an older scan replaced a newer one

Symptom: dropping three zips on the library asked "Unpack …?" for the last one; the other two were never added and nothing said so. Choosing Look in Another Folder… while the default Find Games scan ran could show the default scan's games under the chosen folder's name.
Cause: `confirmZip` held one zip and the drop loop overwrote it, and `addZip` read its size after the question had cleared it. A scan's result landed in whatever sheet was open, checking only that one was.
Fix: `zipQueue` holds the other zips and `zipAnswered` asks about the next; Unpack passes its own request to `addZip`. `FindGamesState.scan` tags each scan and a result lands only in the sheet of the scan that made it.
Test: self-test "dropping two zips asks about each in turn" and "an older Find Games scan never replaces a newer one's results" (both fail on the old code).
Rule: a question or a result that arrives one at a time but can be asked for many times needs a queue or a tag: a single optional slot silently keeps only the last one.

## 2026-11-25 Add Found Games and F95Checker import froze RenChan

Symptom: adding a few hundred found games, or importing a big F95Checker library, showed the spinning cursor until every game was read.
Cause: `addFoundGames` called `addFolder` for each game, and `importF95Checker` located every entry and read its versions, all on the main thread.
Fix: `AppModel.inspect` reads a game (location, Ren'Py and own version, saves folder) off the main actor; `addFoundGames` and `importF95Checker` run it in a detached task and only add the results on the main thread.
Test: self-test "Add Games closes the sheet and reads the games off the main thread".
Rule: anything that reads the disk once per item of a list the person controls runs off the main thread, even when one item is quick.

## 2026-11-25 New Version Out for the version already installed, and itch.io file names not read

Symptom: a game at 1.0 showed "New 1.0.0" (and posted a notification) when its page listed 1.0.0, and "v0.9 Final" counted as newer than 0.9. On itch.io, uploads named `Game_v0.9_pc.zip` or `Game-0.9.zip` gave no version at all.
Cause: `VersionOrder.compare` counted any extra part as newer, so a trailing ".0" or a word like "Final" made a version "newer". `VersionOrder.find` needed a non-word character before the number (an underscore is a word character) and nothing like ".zip" after it.
Fix: `compare` ignores build words (Final, Public, PC…) and trailing zeros; `find` drops an archive extension and reads underscores as spaces first, as `GameVersion.detect` already did.
Test: `theSameVersionWrittenTwoWaysIsNotNews`, `versionsInDownloadFileNamesAreRead` (both fail on the old code).
Rule: compare versions people type only after reducing both sides to what they mean (no build words, no trailing zeros), and clean a file name the same way everywhere it's read for a version.

## 2026-11-25 Play started while an update was put in or the save tool wrote

Symptom: pressing Play while a zipped update unpacked started the game on its old files, which the update then deleted under it. Pressing Play while Unlock All or a save change was being written let the game save over those changes.
Cause: `play` refused only a game already playing or being copied. The update checked `playing` once when it asked, not after its long unpack, and nothing recorded that the save tool was running.
Fix: `updatingGames` holds a game for the whole of `applyUpdate`, which also refuses if the game started meanwhile; `saveToolRuns` counts save-tool runs queued or running. `play` says why it waits in a notice.
Test: self-test "Play waits while an update is being put in" and "Play waits while the save tool writes to the saves" (both fail without the guards).
Rule: every long action that changes an item's files marks the item busy for its whole length, and every other action on that item checks the mark; a check made before an `await` says nothing about after it.

## 2026-11-25 Two save edits at once sent one's changes to both saves

Symptom: starting a second change in the Saves window (another save, or Persistent data) while the first was still being written could write the second change into both saves, and the first change into neither. Reports could show the other run's variables.
Cause: every save-tool run used the same files in the game's folder, `save-changes.json` and `save-tool.json`. The second write replaced the changes file before the first Ren'Py read it, and both runs wrote into the same copy of the game at the same time.
Fix: `runSaveTool` runs for one game take turns (`saveToolTurns`), and each run gets its own changes and report file (`changesFile`, `save-tool-<id>.json`), deleted once read.
Test: self-test "S-036 two edits at once each change their own save" (fails on the old code: both saves got `{"met_aoi":true}`) and "the save tool leaves no change or report files behind".
Rule: a file that hands work to another process gets a name of its own per request, and work on one shared resource (here a game's copy) runs one at a time; a fixed file name is a global variable shared by every caller.

## 2026-11-25 A save moved to the Trash came back in the game

Symptom: after Move to Trash in the Saves window, the save showed up again in the game's Load screen, and back in the Saves window after the next play.
Cause: Ren'Py keeps each save twice, in ~/Library/RenPy and in the game's own `game/saves` (here RenChan's copy of the game), and syncs the newest back. RenChan only trashed the first one. It also used `FileManager.trashItem` directly, so test runs reached the real Trash.
Fix: `trashSave(_:of:modded:)` trashes the save through `Store.trash` and deletes its twin in the matching copy (plain or modded).
Test: self-test "a save moved to the Trash doesn't come back from the game's own copy" (fails on the old code).
Rule: before deleting something, find every place the program that owns it keeps a copy; restore already wrote to both of Ren'Py's homes, so delete must too.

## 2026-11-25 Picking a filter while the game ran did nothing on Ren'Py 7.4.6 to 8.1

Symptom: on games that run on Ren'Py 7.4.6–7.6 or 8.0–8.1, choosing a filter in the inspector during play changed nothing, while the inspector said "Changes show in the game within a second". A game started with a filter couldn't switch to another one either; RenChan reported "'renpy.gl2.gl2draw.GL2Draw' object has no attribute 'shader_cache'".
Cause: two things. On this "camera" tier the loader went into the copy only when a filter was set at launch, so a game started without one had nothing reading the state file. And the loader checked a new filter with `renpy.display.draw.shader_cache`, which is public only from 8.2 and 7.7; before that it's a private Cython attribute, so every live switch failed the check and kept the old filter.
Fix: `FilterLoader.install` puts the loader in on every tier that can draw a filter. On the camera tier it leaves the game's own camera alone until a filter is picked, which a periodic callback notices within half a second. The check finds Ren'Py's `ShaderCache` once among Python's objects when the attribute is private.
Test: Live `aFilterPickedDuringPlayShowsOnOlderRenPy` on real 7.6.3 and 8.1.3 (fails on the old code); `theLoaderUsesLayerTransformsOrCamera` and `theFilterCanChangeWhileTheGamePlays` updated for the new rule; `aFilterChangesWhatTheGameShows` still passes on 7.8.7 and 8.6.1.
Rule: test a feature on every runtime tier it claims to support, not only the newest; an engine's internals (here a private attribute) differ between versions, so reach them with a fallback and a test per version.

## 2026-11-25 Play did nothing while another Ren'Py was downloading

Symptom: while Ren'Py 8.6.1 downloaded for one game, Play on a second game (Game › Play, Command-Return, or opening it from the Finder) did nothing, and the second game didn't start after the download either. No message said why.
Cause: `startDownload` returned at once when a download was under way, and the download remembered one game to play after it (`DownloadState.then`), so any other Play was dropped.
Fix: `waitingToPlay` keeps every game that pressed Play, in order. `downloadEnded` starts each game whose runtime is now in, then downloads the next missing runtime; a failure drops only the games that needed that version, and Cancel drops them all. The download sheet names the games that start afterwards.
Test: self-test "S-003 Play during a download waits its turn instead of being dropped", "when the download ends, every game whose Ren'Py is in starts" (both fail on the old code) and "a failed download drops its waiting games and says so"; snapshot `runtime-download`.
Rule: a request that arrives while the app is busy is queued or refused out loud, never ignored; one "then do this" slot is a queue of length one that drops the rest.

## 2026-11-25 A full copy froze RenChan, and a copy cut short was played as if complete

Symptom: Play on a game from another disk, after "Copy and Play", showed the spinning cursor for as long as the copy took (minutes for a 15 GB game). Force-quitting then left a working copy that every later Play reused, and the game crashed on its missing files.
Cause: `launch` ran `WorkingCopy.prepare` on the main thread, and `play` measured the game's size there too. FileKit's `FileClone.copy` writes straight into the target, `game/` first, and only cleans up when it throws; `prepare` took any copy with a `game/` folder as finished.
Fix: `WorkingCopy.prepare` makes the copy in a hidden `.<name>.partial` folder and renames it only when complete, throws away a leftover one, and can be stopped between files. The app makes the copy in a detached task with progress under the cover, Cancel Copy (and Command-Period) stops it, and the size for the question is measured off the main thread.
Test: `aCopyCutShortIsNeverTakenForAFinishedOne`; self-test "Play makes the working copy in the background, without blocking"; snapshot `library-copying`.
Rule: build anything that takes more than an instant to make under a temporary name and rename it into place when done, so its final name means "complete"; and never do disk work proportional to the person's data on the main thread.

## 2026-11-25 Stopping a game showed an error and counted as a failed run

Symptom: Game › Stop opened the error sheet ("quit with an error (exit 15)") with the run's output, and the compatibility report listed the run as failed on that runtime.
Cause: Stop ends Ren'Py with SIGTERM, and `LaunchResult.failed` counted any non-zero exit as an error; `finished` had no way to know the signal came from the person.
Fix: `stop` records the game in `stopRequested`; `finished` passes `stopped` to `LaunchResult.read`, and a stopped run fails only when the game wrote a traceback. It logs "Stopped <game>" and counts as worked.
Test: `aStoppedGameRecordsTheSignalAsBefore` (stopped is not failed, a traceback still is); self-test "S-004 Stop ends the game without an error sheet" (fails on the old code).
Rule: when the app ends a process itself, remember that it asked before reading the exit status; a signal the app sent is never the program's error.

## 2026-11-25 Removing or updating a game lost the saves made with mods and the mods' state

Symptom: after Remove from Library, every save made with mods on was gone for good, though the dialog said "your saves stay where they are". After Update Game, a mod's `renchan.state` (settings, trackers) started empty.
Cause: RenChan kept "Modded Saves", "Walkthroughs" and the mod API's `renchan_state` inside folders it treats as its own and disposable: Remove deletes the game's whole folder, and an update deletes the modded copy that held `renchan_state`.
Fix: `remove` moves what holds the person's files (`RemovedGame.keepAside`) to the Trash before deleting the rest, and keeps the game when that fails; `ModAPI.install(copy:state:)` keeps mod state in the game's "Mod State" folder, outside the copy, and moves old state there once. Test runs trash into the test's data folder (`Store.trash`).
Test: `removingAGameKeepsAsideOnlyFoldersWithFiles`, `modStateLivesOutsideTheCopyAndOldStateMovesThere`; self-test "removing a game puts its modded saves in the Trash" and "a mod's saved state outlives an update".
Rule: never keep what a person made inside a folder the app deletes and rebuilds; before deleting a folder, list what in it can't be made again and put that somewhere the person can get it back.

## 2026-11-25 A backup of the modded saves was restored over the game's own saves

Symptom: restoring a "Before editing a save" backup taken in the Modded Saves view replaced the regular saves with the modded ones. With every mod off, editing a save in the Modded view changed the regular save of the same slot, after backing up the modded folder.
Cause: a game's saves have two homes (~/Library/RenPy and RenChan's Modded Saves), but a backup didn't record which one it came from, so restore always wrote to the regular one; and the save tool only pointed Ren'Py at the modded saves when `prepareMods` set it up, which it skips when no mod is on.
Fix: `SaveBackup.modded` is written in backup.json (old backups read as regular saves), restore and its own safety backup use that home, before-play backups compare and prune each home apart, and `runSaveTool` always sets `RENPY_PATH_TO_SAVES` for modded saves. The Backups sheet marks modded backups with a puzzle piece.
Test: `aBackupOfModdedSavesSaysSoAndOldBackupsDont`, `aNewerModdedBackupDoesntSkipTheBackupBeforePlay`; self-test "a backup of the modded saves restores into the modded saves" and "with every mod off, a Modded save is read from the modded saves" (both fail on the old code).
Rule: when the same kind of data lives in two places, every copy of it records where it came from, and every action that reads or writes it names the place instead of falling back to the usual one.

## 2026-11-24 A damaged save could close RenChan

The save reader cut each file name out of a save's zip directory without checking that the name ended inside the file, and it force-unwrapped the input of an empty deflated entry. A save cut short (Ren'Py still writing it, a full disk) could end the app as soon as the Saves window opened, since the window reads every save. The reader now rejects a name past the end of the file and returns nothing for an empty entry.
Test: `damagedSavesAreRejectedNotCrashed`.
Rule: a parser of files on disk checks every length it reads before it uses it; a file can always be cut short.

## 2026-11-23 Eden's gallery lists couldn't be changed

Eden keeps its gallery in persistent lists, `renders` (45) and `scenes` (15), of dictionaries such as `{'id': 'PizzaBoxRender', 'unlocked': False, 'name': 'Hawaiian Dream'}`. The editor showed each list as one read-only value ("RevertableList (45)"), so nothing could be unlocked. The save tool now opens lists and dictionaries of plain values into paths like `renders[0].unlocked`, notes the item's name, and writes a change into the same object.
Test: `persistentDataIsReadChangedAndUnlocked` (Live) changes values inside a list of dictionaries and a dictionary on 7.8.7 and 8.6.1.
Rule: the state a person wants to change is often nested; an editor of game data should reach plain values wherever they sit, not only at the top.

## 2026-11-23 Unlock All did nothing in Cosy Cafe's gallery

Unlock All worked for Eternum, but Cosy Cafe's gallery stayed locked even though RenChan marked 20,262 images as seen. Cosy Cafe doesn't use Ren'Py's Gallery: it checks its own persistent values, such as `akari_img_main32_50_unlocked` and `gallery_lucy1`, which is why turning one on by hand worked. The persistent page now finds a game's own unlock values (on/off values named with "unlock" or "gallery") and turns them all on with one button; a search can turn on any other set.
Test: `aGamesOwnUnlockFlagsAreFound`; the self-test reads the fixture's unlock values.
Rule: an "unlock everything" feature has to meet games where they keep their state; check a few real games before assuming they all use the engine's built-in mechanism.

## 2026-11-23 Switching to CRT, Sharpen or FSR while playing said the filter didn't compile

In Eternum, a change of filter during play worked for Grayscale but CRT, Sharpen and FSR Upscale showed "The game kept the last filter: this one didn't compile. Input of fragment shader 'v_tex_coord' not written by vertex shader". The loader checked a new filter by compiling its shader alone, but Ren'Py always draws it together with `renpy.texture`, whose vertex shader writes `v_tex_coord`. Every filter that reads nearby pixels failed that check, even though it would have drawn fine. The loader now compiles `(name, "renpy.texture")`, the same set Ren'Py draws.
Test: `aFilterChangesWhatTheGameShows` (Live) now also switches to CRT during play; `theLoaderUsesLayerTransformsOrCamera` checks the pair.
Rule: a check before use must test exactly what will be used (here, the same shader set Ren'Py draws), or it rejects good input and lets bad input through.

## 2026-11-22 A download that isn't a zip showed unzip's raw error

Dropping `cosy-cafe-mac.zip` showed several lines of zipinfo output. The file was 118 bytes of XML: itch.io's download links expire after 60 seconds, and Safari saved the "Request has expired" error page under the zip's name. RenChan now checks the zip signature (PK) before asking to unpack, and says the file isn't a zip, its size, and to download again.
Test: `aDownloadThatIsntAZipIsRefusedPlainly` in LocatorTests.
Rule: check what a file is by its first bytes before handing it to a tool, and turn a tool's raw error into what happened and what to do.

## 2026-11-22 Snapshots crashed in a layout loop after the owner tiled the window
- Symptom: `tools/snap.sh` ended with exit 133 (SIGTRAP in -[NSWindow _postWindowNeedsUpdateConstraints]) on every page, even on code that had passed minutes before. The app itself ran fine.
- Cause: snapshot mode reads the owner's real `NSWindow Frame main`, which carried macOS tiling state; a tiled window restored into the snapshot run's appearance switches loops AppKit's constraint passes. Snapshot runs also rewrote the owner's saved frame.
- Fix: `snap.sh` exports the app's defaults, removes the frame for the run, and imports them back afterwards.
- Rule: a test or snapshot run must not read or write the owner's UI state either: set aside and restore the app's defaults around it, like the store and HOME.
