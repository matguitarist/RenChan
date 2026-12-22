import AppKit
import Foundation
import RenChanKit

/// A new version picked for a game, waiting for the person to confirm (S-013).
struct UpdateRequest: Identifiable, Equatable {
    var id: Game.ID { game }
    var game: Game.ID
    var url: URL
    var isZip: Bool
    /// The zip's unpacked size.
    var size: Int64?
}

/// Updating a game to a new version: same game, new files (S-013).
extension AppModel {
    func chooseUpdate(_ id: Game.ID) {
        guard let game = game(id) else { return }
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = true
        panel.treatsFilePackagesAsDirectories = false
        panel.allowedContentTypes = [.folder, .applicationBundle, .zip]
        panel.directoryURL = game.sourceURL.deletingLastPathComponent()
        panel.message = String(localized: "Choose the new version of \(game.title): a folder, a Mac .app, or a zip.")
        panel.prompt = String(localized: "Update")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        prepareUpdate(id, from: url)
    }

    /// Checks the new version, then asks before changing anything.
    func prepareUpdate(_ id: Game.ID, from url: URL) {
        guard let game = game(id) else { return }
        guard !playing.contains(id) else {
            notice = String(localized: "Quit \(game.title) before updating it.")
            return
        }
        if let other = games.first(where: { $0.sourcePath == url.path }) {
            notice = other.id == id ? String(localized: "\(game.title) already plays this version.")
                                    : String(localized: "This version is already in the library as \(other.title).")
            return
        }
        let isZip = url.pathExtension.lowercased() == "zip"
        do {
            if isZip { try ZipImport.check(url) } else { _ = try GameLocator.locate(url) }
        } catch {
            notice = error.message
            log.post(.warning, "Refused \(url.path) as a new version of \(game.title): \(error)", source: "Library")
            return
        }
        confirmUpdate = UpdateRequest(game: id, url: url, isZip: isZip, size: isZip ? ZipImport.size(of: url) : nil)
    }

    /// Points the game at the new version and drops the old working copy; the next Play makes a fresh one.
    @discardableResult
    func applyUpdate(_ request: UpdateRequest) async -> Bool {
        confirmUpdate = nil
        guard let old = game(request.game) else { return false }
        guard !playing.contains(old.id), copying[old.id] == nil else {
            notice = String(localized: "Quit \(old.title) before updating it.")
            return false
        }
        updatingGames.insert(old.id)
        defer { updatingGames.remove(old.id) }
        let folder = Store.gameFolder(old.id)
        var unpacked: URL?
        let found: (base: URL, kind: SourceKind)
        do {
            if request.isZip {
                let target = folder.appending(path: "source-\(UUID().uuidString.prefix(8))", directoryHint: .isDirectory)
                unpacking = ZipRequest(url: request.url, size: request.size)
                defer { unpacking = nil }
                try await ZipImport.unpack(request.url, into: target)
                unpacked = target
                found = (try GameLocator.locate(target).base, .zip)
            } else {
                found = try GameLocator.locate(request.url)
            }
        } catch {
            if let unpacked { try? FileManager.default.removeItem(at: unpacked) }
            notice = error.message
            log.post(.warning, "Couldn't update \(old.title) from \(request.url.path): \(error)", source: "Library")
            return false
        }
        // Mod state from before 0.9.2 lives in the modded copy: it moves out first, where ModAPI.install looks for it.
        let oldState = ModAPI.stateFolder(Store.moddedCopy(old.id))
        if FileManager.default.fileExists(atPath: oldState.path), !FileManager.default.fileExists(atPath: Store.modState(old.id).path) {
            try? FileManager.default.moveItem(at: oldState, to: Store.modState(old.id))
        }
        // S-049: when the old original is gone, RenChan's copy is the last one of that version: to the Trash, not deleted.
        do {
            if let kept = try RemovedGame.keepAside(lastCopies(old), title: old.title, in: folder) {
                try Store.trash(kept)
                log.post(.info, "Moved the last copy of the old \(old.title) to the Trash", source: "Library")
            }
        } catch {
            if let unpacked { discard(unpacked) }
            log.post(.error, "Couldn't move the old \(old.title) to the Trash: \(error.localizedDescription)", source: "Library")
            notice = String(localized: "RenChan couldn't move the files of \(old.title) to the Trash, so it kept the game: \(error.localizedDescription)")
            return false
        }
        let detected = VersionDetector.detect(base: found.base)
        update(old.id) {
            GameUpdate.apply(to: &$0, title: GameLocator.title(base: found.base, source: request.url), sourcePath: request.url.path,
                             kind: found.kind, basePath: found.base.path, detected: detected,
                             saveDirectory: GameLocator.saveDirectory(base: found.base))
            // S-033: the new version's own number; the badge goes once it's the one on the page.
            $0.gameVersion = GameVersion.detect(base: found.base, source: request.url) ?? $0.gameVersion
            // S-044: the new files' scripts are read again.
            $0.scriptsChecked = nil
        }
        checkScripts()
        // The working copies are clones of the old files; an unpacked old zip is RenChan's own and goes too.
        discard(Store.workingCopy(old.id))
        discard(Store.moddedCopy(old.id))
        if old.kind == .zip, let oldFolder = Originals.topFolder(of: old.baseURL, in: folder), oldFolder != unpacked?.lastPathComponent {
            discard(folder.appending(path: oldFolder, directoryHint: .isDirectory))
        }
        coverChanged(old.id)
        refreshOriginals()
        let version = detected.version.map { "Ren'Py \($0)" } ?? "an unknown Ren'Py"
        log.post(.info, "Updated \(old.title) to \(request.url.lastPathComponent) (\(version)); kept its playtime, labels, notes and backups", source: "Library")
        return true
    }
}
