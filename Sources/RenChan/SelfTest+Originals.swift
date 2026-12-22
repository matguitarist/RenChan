import AppKit
import AppTestKit
import RenChanKit

/// S-049: games whose original was moved, deleted or unplugged after they were added.
extension SelfTest {
    static func originalsChecks(_ model: AppModel) async {
        let shelf = Store.url.deletingLastPathComponent().appending(path: "RenChan-self-shelf/originals", directoryHint: .isDirectory)
        let fm = FileManager.default
        let trash = Store.dataFolder.appending(path: "Trash", directoryHint: .isDirectory)
        func trashed(_ path: String) -> Bool { fm.fileExists(atPath: trash.appending(path: path).path) }
        func settled() async { await model.originalsTask?.value }

        let files = ["renpy/vc_version.py": "version = '8.6.1.26111705'\n", "game/options.rpy": Fixtures.options(name: "Garden", saves: "garden-1")]
        let original = Fixtures.game("Garden-1.0-pc", in: shelf, files: files)
        guard let id = model.addFolder(original)?.id else { check("S-049 the test game is added", false); return }
        await settled()
        check("S-049 a game with its original in place isn't reported", model.missingOriginals[id] == nil)
        model.play(id)
        await waitUntilStopped(model, id)

        // Moved away: the game still plays, plain and with a mod, from RenChan's own copy.
        let moved = shelf.appending(path: "Moved/Garden-1.0-pc", directoryHint: .isDirectory)
        try? fm.createDirectory(at: moved.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? fm.moveItem(at: original, to: moved)
        model.refreshOriginals()
        await settled()
        check("S-049 a moved original is reported, with RenChan's copy still there",
              model.missingOriginals[id] == MissingOriginal(place: .missing, hasCopy: true), "\(String(describing: model.missingOriginals[id]))")
        try? fm.createDirectory(at: Store.workingCopy(id).appending(path: "game/saves"), withIntermediateDirectories: true)
        try? "plain".write(to: Store.workingCopy(id).appending(path: "game/saves/8-8-LT1.save"), atomically: true, encoding: .utf8)
        let mod = shelf.appending(path: "garden_mod.rpy")
        try? "label garden_mod:\n    return\n".write(to: mod, atomically: true, encoding: .utf8)
        await model.addMod(mod, to: id)
        model.notice = nil
        model.play(id)
        await waitUntilStopped(model, id)
        check("S-049 mods still work without the original: the modded copy is made from RenChan's own, without its saves",
              model.notice == nil && fm.fileExists(atPath: Store.moddedCopy(id).appending(path: "game/garden_mod.rpy").path)
              && !fm.fileExists(atPath: Store.moddedCopy(id).appending(path: "game/saves/8-8-LT1.save").path), model.notice ?? "")
        if let use = model.game(id)?.mods.first { model.removeMod(use.mod, from: id) }

        // Locate: the same version is pointed at, another version is an update that asks.
        let playtime = model.game(id)?.playtime
        await model.locateOriginal(id, at: moved)
        await settled()
        check("S-049 Locate points the game at its new place and keeps its copy and playtime",
              model.game(id)?.sourcePath == moved.path && model.missingOriginals[id] == nil && model.confirmUpdate == nil
              && Originals.hasGame(Store.workingCopy(id)) && model.game(id)?.playtime == playtime)
        let newer = Fixtures.game("Garden-2.0-pc", in: shelf, files: files)
        await model.locateOriginal(id, at: newer)
        check("S-049 locating another version asks to update instead", model.confirmUpdate?.url == newer && model.game(id)?.sourcePath == moved.path)

        // Updating or removing with no original left: the last copy goes to the Trash.
        try? fm.removeItem(at: moved)
        if let request = model.confirmUpdate { await model.applyUpdate(request) }
        check("S-049 an update moves the last copy of the old version to the Trash", trashed("Garden/play/game/script.rpy")
              && model.game(id)?.sourcePath == newer.path)
        try? fm.removeItem(at: trash.appending(path: "Garden"))
        model.play(id)
        await waitUntilStopped(model, id)
        try? fm.removeItem(at: newer)
        model.remove(id)
        check("S-049 removing a game whose original is gone moves RenChan's copy to the Trash",
              trashed("Garden/play/game/script.rpy") && model.game(id) == nil && !fm.fileExists(atPath: Store.gameFolder(id).path))

        // With the original in place, the copy is deleted as before; with nothing left, Play says why.
        let kept = Fixtures.game("Orchard-1.0-pc", in: shelf, files: ["renpy/__init__.py": ""])
        if let id = model.addFolder(kept)?.id {
            model.play(id)
            await waitUntilStopped(model, id)
            model.remove(id)
            check("S-049 removing a game whose original is there leaves the Trash alone", !trashed("Orchard") && Originals.hasGame(kept))
        }
        if let id = model.addFolder(kept)?.id {
            try? fm.removeItem(at: kept)
            model.notice = nil
            model.play(id)
            check("S-049 Play with no files left says so and starts nothing",
                  model.notice?.contains("Orchard") == true && model.copying[id] == nil && !model.playing.contains(id), model.notice ?? "no notice")
            model.notice = nil
            model.remove(id)
        }
        for _ in 0..<50 where !Discard.leftovers(in: Store.gamesFolder).isEmpty { try? await Task.sleep(for: .milliseconds(50)) }
        check("removed games are deleted in the background, leaving nothing behind", Discard.leftovers(in: Store.gamesFolder).isEmpty)
        try? fm.removeItem(at: shelf)
    }
}
