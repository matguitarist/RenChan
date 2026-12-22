import AppKit
import AppTestKit
import Foundation
import ProcessKit
import RenChanKit

/// The self-test's checks from M3 on, split out of SelfTest.swift. Each takes what the earlier checks made.
extension SelfTest {
    /// S-028 to S-030. Returns the shelf folder outside RenChan's data, where later checks put games.
    static func discoverChecks(_ model: AppModel, root: URL) async -> URL {
        // S-028 Discover: a game added after opening its download page gets that VNDB entry, and only that game
        let starlit = VNDBInfo(id: "v90001", title: "Starlit Harbor")
        model.cameFromDiscover = (starlit, .now)
        let other = model.addFolder(Fixtures.game("Moon_Garden-1.0-pc", in: root, files: [:]))
        check("S-028 a game with another title isn't linked", other.map { model.game($0.id)?.vndb == nil } == true)
        let downloaded = model.addFolder(Fixtures.game("Starlit_Harbor-1.2-pc", in: root, files: [:]))
        check("S-028 the game added after Discover is linked to its VNDB entry",
              downloaded.map { model.game($0.id)?.vndb?.id == "v90001" } == true && model.cameFromDiscover == nil)
        check("S-028 Discover sees it in the library", model.libraryGame(vndb: "v90001")?.title == "Starlit Harbor")
        model.releases["v90001"] = [VNDBRelease(id: "r1", title: "Starlit Harbor", official: true,
                                                links: [VNDBRelease.Link(label: "Itch.io", url: URL(string: "https://example.itch.io/a")!)]),
                                    VNDBRelease(id: "r2", title: "Fan", official: false,
                                                links: [VNDBRelease.Link(label: "Fan site", url: URL(string: "https://example.org/fan")!)])]
        check("S-029 Get It lists the official download pages only", model.downloadLinks("v90001").map(\.label) == ["Itch.io"])

        // S-030 Find games on this Mac: only games not in the library, never RenChan's own copies
        // Outside RenChan's data folder, which the scan skips.
        let shelf = Store.url.deletingLastPathComponent().appending(path: "RenChan-self-shelf", directoryHint: .isDirectory)
        try? FileManager.default.removeItem(at: shelf)
        Fixtures.game("Lantern_Night-1.0-pc", in: shelf, files: ["renpy/__init__.py": ""])
        Fixtures.game("Old Letters.app/Contents/Resources/autorun", in: shelf, files: [:])
        // A second scan started before the first ends shows only its own results.
        let empty = shelf.appending(path: "empty", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: empty, withIntermediateDirectories: true)
        model.findGames(in: [shelf, Store.dataFolder])
        model.findGames(in: [empty])
        for _ in 0..<50 where model.findGames?.scanning == true { try? await Task.sleep(for: .milliseconds(100)) }
        try? await Task.sleep(for: .milliseconds(800))
        check("an older Find Games scan never replaces a newer one's results",
              model.findGames?.found.isEmpty == true && model.findGames?.places.first?.hasSuffix("empty") == true, "\(model.findGames?.found.map(\.title) ?? [])")
        try? FileManager.default.removeItem(at: empty)
        model.findGames(in: [shelf, Store.dataFolder])
        for _ in 0..<50 where model.findGames?.scanning == true { try? await Task.sleep(for: .milliseconds(100)) }
        check("S-030 finds a game folder and a Mac build on this Mac",
              model.findGames?.found.map(\.title).sorted() == ["Lantern Night", "Old Letters"], "\(model.findGames?.found.map(\.title) ?? [])")
        let before030 = model.games.count
        let lantern = Set(model.findGames?.found.filter { $0.title == "Lantern Night" }.map(\.url) ?? [])
        model.findGames?.chosen = lantern
        let adding = Task { await model.addFoundGames() }
        for _ in 0..<50 where model.findGames != nil { await Task.yield() }
        check("Add Games closes the sheet and reads the games off the main thread", model.findGames == nil && model.games.count == before030)
        await adding.value
        check("S-030 Add Games adds only the chosen ones", model.games.count == before030 + 1 && model.findGames == nil)
        return shelf
    }

    /// Saves made with mods on stay theirs: a backup of them restores into them, and the save tool
    /// reads them even with every mod off.
    static func moddedSavesChecks(_ model: AppModel, first: Game) async {
        guard let game = model.game(first.id), let modded = model.savesFolder(game, modded: true),
              let plain = model.saveFolder(game) else {
            check("modded saves have a folder", false)
            return
        }
        // A save only the game's own saves have: a restore into the wrong folder would take it away.
        let plainOnly = plain.appending(path: "7-7-LT1.save")
        try? FileManager.default.createDirectory(at: plain, withIntermediateDirectories: true)
        try? "plain".write(to: plainOnly, atomically: true, encoding: .utf8)
        let backup = try? SaveBackups.backUp(saves: modded, into: Store.backupsFolder(game.id), reason: .beforeEdit, modded: true)
        try? "later".write(to: modded.appending(path: "9-9-LT1.save"), atomically: true, encoding: .utf8)
        if let backup { model.restore(backup, for: game.id) }
        check("a backup of the modded saves restores into the modded saves, not over the game's own",
              backup?.modded == true && !FileManager.default.fileExists(atPath: modded.appending(path: "9-9-LT1.save").path)
              && FileManager.default.fileExists(atPath: plainOnly.path) && model.backups(game.id).first?.modded == true)
        try? FileManager.default.removeItem(at: plainOnly)
        // Every mod off: the save tool still reads the modded saves.
        let mods = game.mods
        model.update(game.id) { $0.mods = $0.mods.map { var use = $0; use.enabled = false; return use } }
        Fixtures.save("2-1", name: "With mods", minutesAgo: 1, color: .systemPurple, in: modded)
        if let off = model.game(game.id), let save = SaveList.list(in: modded).first {
            _ = try? await model.readVariables(save, of: off, modded: true)
            let root = (try? String(contentsOf: Store.moddedCopy(game.id).appending(path: "renchan_last_saves_root"), encoding: .utf8)) ?? ""
            check("with every mod off, a Modded save is read from the modded saves", root == Store.moddedSaves(game.id).path, root)
        } else {
            check("with every mod off, a Modded save is read from the modded saves", false, "no modded save")
        }
        model.update(game.id) { $0.mods = mods }
    }

    /// S-003: Play during another runtime's download waits its turn instead of being dropped.
    /// The downloads are pretend: the runtimes are put in place, then the end of a download is called as renpy.org's would.
    static func downloadQueueChecks(_ model: AppModel, root: URL) async {
        func game(_ name: String, runtime: String) -> Game.ID? {
            let folder = Fixtures.game("\(name)-1.0-pc", in: root, files: ["renpy/__init__.py": "version_tuple = (8, 1, 3, vc_version)\n"])
            guard let added = model.addFolder(folder) else { return nil }
            model.update(added.id) { $0.runtimeOverride = runtime }
            return added.id
        }
        guard let first = game("Queue_One", runtime: "8.1.3"), let second = game("Queue_Two", runtime: "7.4.11"),
              let third = game("Queue_Three", runtime: "6.99.14.3") else {
            check("S-003 games for the download queue are added", false)
            return
        }
        // A download of another version is under way.
        model.download = DownloadState(version: "8.1.3")
        model.play(first)
        model.play(second)
        check("S-003 Play during a download waits its turn instead of being dropped",
              model.waitingToPlay == [first, second] && model.download?.version == "8.1.3")
        Fixtures.runtime("8.1.3", folder: "py3-mac-universal", in: Store.runtimesFolder)
        Fixtures.runtime("7.4.11", folder: "py2-mac-universal", in: Store.runtimesFolder)
        model.downloadEnded("8.1.3", error: nil)
        check("S-003 when the download ends, every game whose Ren'Py is in starts",
              model.waitingToPlay.isEmpty && model.download == nil
              && [first, second].allSatisfy { model.copying[$0] != nil || model.playing.contains($0) })
        for id in [first, second] { await waitUntilStopped(model, id) }
        // A failed download drops only the games that needed it, and says why.
        model.download = DownloadState(version: "6.99.14.3")
        model.play(third)
        model.notice = nil
        model.downloadEnded("6.99.14.3", error: RuntimeDownload.Failure.http(404))
        check("S-003 a failed download drops its waiting games and says so", model.waitingToPlay.isEmpty && model.notice != nil && !model.playing.contains(third))
        model.notice = nil
        for id in [first, second, third] { model.remove(id) }
        for version in ["8.1.3", "7.4.11"] { try? FileManager.default.removeItem(at: Store.runtimesFolder.appending(path: version)) }
        model.runtimes = model.runtimeStore.installed()
    }

    /// S-035 Browse saves, S-036 change a save's variables, S-042 the gallery.
    static func savesChecks(_ model: AppModel, first: Game) async {
        // S-035 Browse saves, S-036 change a save's variables (the pretend runtime stands in for Ren'Py)
        if let folder = model.savesFolder(model.game(first.id)!, modded: false) {
            Fixtures.save("1-2", name: "At the bridge", minutesAgo: 5, color: .systemPink, in: folder)
            Fixtures.save("quick-1", name: "", minutesAgo: 60, color: .systemBlue, in: folder)
            let listed = SaveList.list(in: folder)
            check("S-035 saves are listed newest first with their name and picture",
                  listed.first?.slot == "1-2" && listed.first?.name == "At the bridge" && listed.first?.screenshot() != nil
                  && listed.contains { $0.place == String(localized: "Quick \("1")") }, "\(listed.map(\.slot))")
            if let game = model.game(first.id) {
                for root in [game.baseURL, Store.workingCopy(game.id)] {
                    for (index, path) in ["images/cg/a.png", "images/cg/b.png", "images/bg/c.png", "images/bg/d.png",
                                          "images/e.png", "images/f.png", "images/g.png", "gui/button/idle.png"].enumerated() {
                        Fixtures.picture(index.isMultiple(of: 2) ? .systemPink : .systemTeal, to: root.appending(path: "game/\(path)"), size: NSSize(width: 32, height: 16))
                    }
                }
                let pictures = (try? await model.readPictures(of: game)) ?? []
                check("the gallery lists the game's pictures and hides interface ones by default",
                      pictures.count == 8 && pictures.filter { !$0.isInterface }.count == 7, "\(pictures.map(\.path))")
                let kept = await model.cachedPictures(of: game)
                check("the gallery keeps its list and reads a picture's bytes",
                      kept?.count == 8 && pictures.first.flatMap { $0.thumbnail(maxPixels: 64) } != nil)
            }
            if let game = model.game(first.id), listed.count > 1 {
                let all = try? await model.writeVariables(["met_aoi": false], in: listed, of: game, modded: false)
                let sent = (try? String(contentsOf: Store.workingCopy(first.id).appending(path: "renchan_last_changes.json"), encoding: .utf8)) ?? ""
                let slots = (try? String(contentsOf: Store.workingCopy(first.id).appending(path: "renchan_last_slots"), encoding: .utf8)) ?? ""
                check("Save to All Saves sends one change for every save", all != nil && sent == #"{"met_aoi":false}"#
                      && Set(slots.split(separator: ",").map(String.init)) == Set(listed.map(\.slot)), "\(sent) \(slots)")
                model.togglePin("affection_mei", in: first.id)
                check("a pinned variable is kept with the game", model.game(first.id)?.pinnedVariables == ["affection_mei"])
                model.togglePin("affection_mei", in: first.id)
            }
            if let save = listed.first, let game = model.game(first.id) {
                let variables = (try? await model.readVariables(save, of: game, modded: false)) ?? []
                check("S-036 a save's variables are read with the game's Ren'Py",
                      variables.map(\.name) == ["affection_mei", "bag", "chapter", "hero", "met_aoi"] && variables[1].editable == false)
                let backupsBefore = model.backups(first.id).filter { $0.reason == .beforeEdit }.count
                let changed = (try? await model.writeVariables(["affection_mei": 30], in: save, of: game, modded: false)) ?? []
                let sent = (try? String(contentsOf: Store.workingCopy(first.id).appending(path: "renchan_last_changes.json"), encoding: .utf8)) ?? ""
                check("S-036 a change is backed up first, then written", changed == ["affection_mei"] && sent == #"{"affection_mei":30}"#
                      && model.backups(first.id).filter { $0.reason == .beforeEdit }.count == backupsBefore + 1, sent)
            }
            if let game = model.game(first.id), listed.count > 1 {
                // Two edits started together: each change reaches its own save, never the other's.
                let runs = Store.workingCopy(first.id).appending(path: "renchan_runs.log")
                try? FileManager.default.removeItem(at: runs)
                async let a = try? model.writeVariables(["chapter": 7], in: listed[0], of: game, modded: false)
                async let b = try? model.writeVariables(["met_aoi": true], in: listed[1], of: game, modded: false)
                for _ in 0..<100 where model.saveToolRuns[first.id] == nil { await Task.yield() }
                model.play(first.id)
                check("Play waits while the save tool writes to the saves", !model.playing.contains(first.id) && model.copying[first.id] == nil
                      && model.notice != nil && model.saveToolRuns[first.id] != nil)
                model.notice = nil
                _ = await (a, b)
                let lines = Set(((try? String(contentsOf: runs, encoding: .utf8)) ?? "").split(separator: "\n").map(String.init))
                check("S-036 two edits at once each change their own save",
                      lines == ["\(listed[0].slot) {\"chapter\":7}", "\(listed[1].slot) {\"met_aoi\":true}"], "\(lines)")
                let leftovers = ((try? FileManager.default.contentsOfDirectory(atPath: Store.gameFolder(first.id).path)) ?? [])
                    .filter { $0.hasPrefix("save-changes") || $0.hasPrefix("save-tool-") }
                check("the save tool leaves no change or report files behind", leftovers.isEmpty, "\(leftovers)")
            }
            if let game = model.game(first.id), let folder = model.savesFolder(game, modded: false) {
                // Ren'Py keeps a second copy of each save in the game's game/saves and brings back whichever it finds.
                Fixtures.save("9-9", name: "Doomed", minutesAgo: 1, color: .systemGray, in: folder)
                let twinFolder = Store.workingCopy(first.id).appending(path: "game/saves")
                Fixtures.save("9-9", name: "Doomed", minutesAgo: 1, color: .systemGray, in: twinFolder)
                if let doomed = SaveList.list(in: folder).first(where: { $0.slot == "9-9" }) {
                    model.trashSave(doomed, of: game, modded: false)
                }
                check("a save moved to the Trash doesn't come back from the game's own copy",
                      !SaveList.list(in: folder).contains { $0.slot == "9-9" } && !SaveList.list(in: twinFolder).contains { $0.slot == "9-9" })
            }
        } else {
            check("S-035 the game knows its saves folder", false)
        }
    }

    /// S-033 new versions on a watched page, S-034 import from F95Checker.
    static func watchAndImportChecks(_ model: AppModel, first: Game, shelf: URL) async {
        // S-033 Know when a new version is out (a page on disk stands in for itch.io)
        let page = shelf.appending(path: "itch-page.html")
        try? #"<div class="upload_name"><strong class="name" title="The Question - [9.9] - PC">The Question - [9.9] - PC</strong></div>"#.write(to: page, atomically: true, encoding: .utf8)
        check("S-033 only itch.io pages and F95zone threads are watched", !model.setWatch("https://example.com/game", for: first.id) && model.notice != nil)
        model.notice = nil
        model.update(first.id) { $0.gameVersion = "6.99"; $0.watch = UpdateWatch(page: page.absoluteString) }
        model.checkNewVersion(first.id)
        for _ in 0..<50 where model.game(first.id)?.watch?.checked == nil { try? await Task.sleep(for: .milliseconds(100)) }
        check("S-033 a newer version on the page shows on the game", model.game(first.id)?.newVersion == "9.9", "\(String(describing: model.game(first.id)?.watch))")
        model.dismissNewVersion(first.id)
        check("S-033 Dismiss hides that version", model.game(first.id)?.newVersion == nil && model.game(first.id)?.watch?.latest == "9.9")
        model.stopWatching(first.id)

        // S-034 Import from F95Checker: games on this Mac are listed with their thread; the database isn't changed
        Fixtures.game("Night_Ferry-0.3-pc", in: shelf, files: ["renpy/__init__.py": ""])
        let db = shelf.appending(path: "db.sqlite3")
        _ = try? Shell.runSync("/usr/bin/sqlite3", [db.path, """
            CREATE TABLE games (id INTEGER PRIMARY KEY, name TEXT, version TEXT, executables TEXT);
            INSERT INTO games VALUES (4242, 'Night Ferry', 'v0.3', '["\(shelf.path)/Night_Ferry-0.3-pc/NightFerry.exe"]');
            INSERT INTO games VALUES (77, 'Far Away', '1.0', '["/Volumes/Nowhere/FarAway/FarAway.exe"]');
            """])
        let dbBefore = try? Data(contentsOf: db)
        await model.importF95Checker(database: db)
        check("S-034 lists F95Checker's games that are on this Mac",
              model.findGames?.found.map(\.title) == ["Night Ferry"] && model.findGames?.notOnThisMac == 1, "\(String(describing: model.findGames))")
        await model.addFoundGames()
        let ferry = model.games.first { $0.sourcePath.hasSuffix("Night_Ferry-0.3-pc") }
        check("S-034 an imported game watches its F95zone thread",
              ferry?.watch?.page == "https://f95zone.to/threads/4242/" && ferry?.gameVersion == "0.3" && (try? Data(contentsOf: db)) == dbBefore)
        model.watchTask?.cancel()
        model.watchTask = nil
    }

    /// S-037 to S-040: open from the Finder, back up before play, language, persistent data.
    static func newChecks(_ model: AppModel, first: Game, shelf: URL) async {
        // S-037 Open from the Finder and the Dock
        let owl = Fixtures.game("Night_Owl-1.0-pc", in: shelf, files: ["renpy/__init__.py": "", "game/options.rpy": Fixtures.options(name: "Night Owl", saves: "night-owl")])
        let countBefore = model.games.count
        model.open([owl])
        check("S-037 a game opened from the Finder is added", model.games.count == countBefore + 1 && model.selectedGame?.title == "Night Owl")
        let script = shelf.appending(path: "extra_scene.rpy")
        try? "label extra_scene:\n    return\n".write(to: script, atomically: true, encoding: .utf8)
        model.selection = first.id
        model.open([script])
        check("S-037 a mod opened from the Finder asks for its game, the selected one first", model.addModsTo?.game == first.id && model.addModsTo?.files == [script])
        await model.addOpenedMods()
        let added = model.game(first.id)?.mods.last.flatMap { model.mod($0.mod) }
        check("S-037 Add puts the mod on that game", model.addModsTo == nil && added?.files == ["extra_scene.rpy"], "\(String(describing: added))")
        if let use = model.game(first.id)?.mods.last { model.removeMod(use.mod, from: first.id) }

        // S-038 Back up saves before each play
        let autoBefore = model.backups(first.id).filter { $0.reason == .beforePlay }.count
        // Something in the saves changes after the last backup, as when the person plays.
        func playOnce() { if let folder = model.saveFolder(first) { FileManager.default.createFile(atPath: folder.appending(path: "1-9-LT1.save").path, contents: Data("\(Date())".utf8)) } }
        playOnce()
        model.play(first.id)
        await waitUntilStopped(model, first.id)
        check("S-038 the saves are backed up before playing", model.backups(first.id).filter { $0.reason == .beforePlay }.count == autoBefore + 1)
        UserDefaults.standard.set(false, forKey: AppModel.backupBeforePlayKey)
        playOnce()
        model.play(first.id)
        await waitUntilStopped(model, first.id)
        UserDefaults.standard.removeObject(forKey: AppModel.backupBeforePlayKey)
        check("S-038 turned off in Settings, no backup is made", model.backups(first.id).filter { $0.reason == .beforePlay }.count == autoBefore + 1)

        // S-039 Pick a game's language
        if let game = model.game(first.id) {
            try? FileManager.default.createDirectory(at: game.baseURL.appending(path: "game/tl/french", directoryHint: .isDirectory), withIntermediateDirectories: true)
            try? "".write(to: game.baseURL.appending(path: "game/tl/french/strings.rpy"), atomically: true, encoding: .utf8)
            model.modsRevision += 1
            check("S-039 the game's translations are listed", model.languages(game) == ["french"], "\(model.languages(game))")
            model.update(first.id) { $0.language = "french" }
            model.play(first.id)
            await waitUntilStopped(model, first.id)
            let file = Store.workingCopy(first.id).appending(path: "game/\(LanguageLoader.fileName)")
            let text = (try? String(contentsOf: file, encoding: .utf8)) ?? ""
            check("S-039 the language file lands in the copy", text.contains(#"config.language = u"french""#), text)
            model.update(first.id) { $0.language = nil }
            model.play(first.id)
            await waitUntilStopped(model, first.id)
            check("S-039 Game's Choice takes it out", !FileManager.default.fileExists(atPath: file.path))
        }

        // S-040 Change persistent data (the pretend runtime stands in for Ren'Py)
        if let game = model.game(first.id) {
            var read: PersistentInfo?
            var failure = ""
            do { read = try await model.readPersistent(of: game, modded: false) } catch { failure = error.localizedDescription }
            check("S-040 persistent values are read with the game's Ren'Py",
                  read?.variables.map(\.name) == ["endings_seen", "gallery_lucy1", "lucy_img_201_unlocked", "renders[0].unlocked", "true_ending", "gallery_mei2"] && read?.images == 42
                  && read?.labels == 120 && read?.seenLabels == 30, "\(String(describing: read)) \(failure)")
            check("S-045 a counter offers the highest number the game's code checks it against",
                  read?.variables.first?.suggestion == 3 && read?.variables.first(where: { $0.name == "gallery_lucy1" })?.suggestion == nil)
            check("S-040 a gallery switch the game hasn't set yet is listed as off, with the game's unlock lists",
                  read?.variables.last?.unset == true && read?.variables.last?.isUnlockFlag == true
                  && read?.lists == [UnlockList(name: "unlocked_replays", count: 2, missing: 5)], "\(String(describing: read))")
            let editsBefore = model.backups(first.id).filter { $0.reason == .beforeEdit }.count
            let unlocked = try? await model.unlockImages(of: game, modded: false)
            check("S-040 Unlock All Images backs up the saves, then marks the images as seen",
                  unlocked == 40 && model.backups(first.id).filter { $0.reason == .beforeEdit }.count == editsBefore + 1
                  && FileManager.default.fileExists(atPath: Store.workingCopy(first.id).appending(path: "renchan_unlocked").path))
            let replays = try? await model.unlockReplays(of: game, modded: false)
            check("S-040 Mark All Seen marks every scene as seen", replays == 90)
            let editsBeforeFill = model.backups(first.id).filter { $0.reason == .beforeEdit }.count
            let filled = try? await model.fillUnlockLists(of: game, modded: false)
            check("S-040 Add All backs up the saves, then fills the game's unlock lists",
                  filled == 5 && model.backups(first.id).filter { $0.reason == .beforeEdit }.count == editsBeforeFill + 1)
            // S-046 Unlock Everything: one backup, then the switches, counters, lists, scenes and images in one go.
            let everything = SaveVariable.unlockChanges(read?.variables ?? [])
            let editsBeforeAll = model.backups(first.id).filter { $0.reason == .beforeEdit }.count
            let all = try? await model.unlockEverything(everything, of: game, modded: false)
            let sentAll = (try? String(contentsOf: Store.workingCopy(first.id).appending(path: "renchan_last_changes.json"), encoding: .utf8)) ?? ""
            check("S-046 Unlock Everything backs up once, then sends the off switches and the counter's suggestion",
                  model.backups(first.id).filter { $0.reason == .beforeEdit }.count == editsBeforeAll + 1
                  && sentAll == #"{"endings_seen":3,"gallery_lucy1":true,"gallery_mei2":true,"renders[0].unlocked":true,"true_ending":true}"#, sentAll)
            check("S-046 Unlock Everything reports the images, scenes, list names and values it unlocked",
                  all?.images == 40 && all?.scenes == 90 && all?.names == 5 && all?.values == 1)
            check("S-046 the question names what will be unlocked",
                  ["42", "90", "5"].allSatisfy(UnlockEverythingRow.summary(images: 42, scenes: 90, names: 5, values: 0).contains)                  && UnlockEverythingRow.summary(images: 0, scenes: 0, names: 0, values: 0).isEmpty)
            // A backup that can't be made stops the change.
            let backupsFolder = Store.backupsFolder(first.id)
            try? FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: backupsFolder.path)
            var refused = false
            do { _ = try await model.writePersistent(["true_ending": false], of: game, modded: false) } catch { refused = true }
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: backupsFolder.path)
            let unsent = (try? String(contentsOf: Store.workingCopy(first.id).appending(path: "renchan_last_changes.json"), encoding: .utf8)) ?? ""
            check("S-040 persistent data isn't changed when its backup fails", refused && unsent == sentAll, unsent)
            _ = try? await model.writePersistent(["true_ending": true], of: game, modded: false)
            let sent = (try? String(contentsOf: Store.workingCopy(first.id).appending(path: "renchan_last_changes.json"), encoding: .utf8)) ?? ""
            check("S-040 a persistent change is sent to Ren'Py", sent == #"{"true_ending":true}"#, sent)
        }

        // S-043 Details from the game itself, itch.io, Steam and F95zone (offline: no page is read in a self-test)
        let echo = Fixtures.game("echo_garden-0.4.1-pc", in: shelf, files: ["renpy/__init__.py": ""])
        if let added = model.addFolder(echo) {
            check("S-043 a game without its own name gets its folder's name tidied", added.title == "Echo Garden", added.title)
            model.update(added.id) { $0.title = "echo garden 0.4.1" }
            await model.tidy(added.id)
            check("S-043 a title RenChan made from the folder before is tidied once", model.game(added.id)?.title == "Echo Garden", model.game(added.id)?.title ?? "")
            model.update(added.id) { $0.title = "My Garden" }
            await model.tidy(added.id)
            check("S-043 a title the person typed stays", model.game(added.id)?.title == "My Garden")
            model.apply(GameInfo(source: .itch, page: "https://moss.itch.io/echo-garden", title: "Echo Garden", developer: "Moss Studio",
                                 description: "A garden that answers.", tags: ["Visual Novel", "Mystery"]), changelog: nil, to: added.id)
            check("S-043 a page's developer and tags are kept", model.game(added.id)?.developer == "Moss Studio" && model.game(added.id)?.tags == ["Visual Novel", "Mystery"])
            model.filter = LibraryFilter(developer: "moss studio")
            check("S-043 the library filters by developer", model.shownGames.map(\.id) == [added.id])
            model.filter = LibraryFilter(tags: ["mystery"])
            check("S-043 the library filters by tag", model.shownGames.contains { $0.id == added.id } && !model.shownGames.contains { $0.id == first.id })
            model.filter = LibraryFilter()
            model.search = "moss"
            check("S-043 the library search finds a developer", model.shownGames.map(\.id) == [added.id])
            model.search = ""
            model.vndbSearch = VNDBSearch(game: added.id, query: "Echo Garden", searched: true)
            model.vndbSearch?.link = "https://example.com/echo-garden"
            model.useLink()
            check("S-043 a link to another site is refused with a message", model.vndbSearch?.error != nil && model.vndbSearch?.linking == false)
            model.vndbSearch = nil
            model.removeDetails(added.id)
            check("S-043 Remove These Details forgets the page", model.game(added.id)?.info == nil)
            model.remove(added.id)
        }

        // S-048 F95zone sign-in: kept in the (test run's in-memory) Keychain, sent only to f95zone.to
        do {
            let saved = model.f95Account
            let f95 = URL(string: "https://f95zone.to/threads/1/")!, other = URL(string: "https://itch.io/")!
            model.signInToF95(F95Account(user: "Reader", cookies: [.init(name: "xf_user", value: "1,abc", domain: "f95zone.to", expires: .now.addingTimeInterval(3600))]))
            let sent = F95Account.cookieStorage.cookies(for: f95)?.map(\.name) ?? []
            check("S-048 signing in keeps the sign-in and sends it only to F95zone",
                  (try? F95Account.load(from: AppModel.f95Keychain))?.user == "Reader" && sent.contains("xf_user")
                  && (HTTPCookieStorage.shared.cookies(for: other) ?? []).allSatisfy { $0.name != "xf_user" }
                  && F95Account.session(for: other, default: .shared) === URLSession.shared && F95Account.session(for: f95, default: .shared) === F95Account.session)
            model.signOutOfF95()
            check("S-048 signing out forgets it", model.f95Account == nil && (try? F95Account.load(from: AppModel.f95Keychain)) == nil
                  && (F95Account.cookieStorage.cookies(for: f95) ?? []).isEmpty)
            if let saved { model.signInToF95(saved) }
        }

        // S-047 Walkthrough mods from the linked F95zone thread (offline: the thread's details are given)
        if let game = model.game(first.id) {
            let savedInfo = game.info, savedWatch = game.watch, savedMods = game.threadMods
            var info = GameInfo(source: .f95zone, page: "https://f95zone.to/threads/the-question.123/", title: "The Question")
            info.mods = [ThreadMod(name: "Walkthrough Mod", url: "https://f95zone.to/masked/mega.nz/2/abc")]
            model.update(first.id) { $0.watch = nil }
            model.apply(info, changelog: nil, to: first.id)
            let after = model.game(first.id)
            check("S-047 a linked thread's walkthrough mods are kept with the game and offered for its thread",
                  after?.f95Thread?.absoluteString == info.page && after?.threadMods?.page == info.page
                  && after?.threadMods?.mods.map(\.host) == ["mega.nz"])
            model.checkThreadModsIfNew(first.id)
            check("S-047 a test run never reads F95zone", !model.checkingThreadMods.contains(first.id))
            model.update(first.id) { $0.info = savedInfo; $0.watch = savedWatch; $0.threadMods = savedMods }
        }

        // S-044 Game's Walkthrough only for games that ship one
        let hinted = Fixtures.game("Hinted", in: shelf, files: ["renpy/__init__.py": "", "game/options.rpy": "default walkthrough_on = False\n"])
        if let added = model.addFolder(hinted), let plain = model.game(first.id) {
            await model.checkScripts(added.id)
            await model.checkScripts(plain.id)
            check("S-044 a game whose scripts define a walkthrough switch shows Game's Walkthrough",
                  model.game(added.id)?.walkthroughSwitch == "walkthrough_on" && model.game(added.id)?.scriptsChecked == model.game(added.id)?.scriptsStamp)
            check("S-044 a game without one doesn't", model.game(plain.id)?.walkthroughSwitch == nil)
            model.remove(added.id)
        }
    }
}
