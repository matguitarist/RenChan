import AppKit
import RenChanKit
import SwiftUI

/// A game whose original files RenChan can't find, and whether its own working copy still plays (S-049).
struct MissingOriginal: Equatable {
    var place: OriginalPlace
    var hasCopy: Bool
}

/// Games whose original was moved, deleted or is on a disk that isn't connected (S-049).
extension AppModel {
    /// Looks for every game's original, off the main thread: a sleeping disk takes seconds to answer.
    func refreshOriginals() {
        // With mods on, the plain copy counts too: the modded one is made from it.
        let all = games.map { ($0.id, $0.baseURL, [playCopy($0), Store.workingCopy($0.id)]) }
        originalsTask?.cancel()
        originalsTask = Task {
            let missing = await Task.detached(priority: .utility) {
                var missing: [Game.ID: MissingOriginal] = [:]
                for (id, base, copies) in all {
                    let place = Originals.place(of: base)
                    if place != .found { missing[id] = MissingOriginal(place: place, hasCopy: copies.contains(where: Originals.hasGame)) }
                }
                return missing
            }.value
            if !Task.isCancelled, missing != missingOriginals { missingOriginals = missing }
        }
    }

    /// What a game is read and copied from: its original, else RenChan's working copy; nil when neither is left.
    func gameFiles(_ game: Game) -> URL? {
        Originals.files(base: game.baseURL, workingCopy: Store.workingCopy(game.id))
    }

    /// What a copy made from `files` leaves out: the saves Ren'Py keeps in a working copy are play without mods.
    func leftOut(of files: URL, for game: Game) -> [String] {
        files == Store.workingCopy(game.id) ? ["game/saves"] : []
    }

    /// RenChan's folders that are the last copy of the game: they go to the Trash, never deleted for good.
    func lastCopies(_ game: Game) -> [URL] {
        Originals.lastCopies(source: game.sourceURL, base: game.baseURL, folder: Store.gameFolder(game.id),
                             workingCopy: Store.workingCopy(game.id), moddedCopy: Store.moddedCopy(game.id))
    }

    /// Why a game with no files left can't play, and what to do.
    func filesMissingMessage(_ game: Game) -> String {
        if case .diskAway(let disk) = Originals.place(of: game.baseURL) {
            return String(localized: "\(game.title) is on the disk “\(disk)”, which isn't connected. Connect it, then play.")
        }
        return String(localized: "RenChan can't find the files of \(game.title): they were moved or deleted. Choose Locate… under Files to show where they are now.")
    }

    /// Deletes one of RenChan's own folders: gone from its place at once, then deleted in the background.
    func discard(_ folder: URL) {
        guard let aside = Discard.setAside(folder, in: Store.gamesFolder) else { return }
        Task.detached(priority: .utility) { try? FileManager.default.removeItem(at: aside) }
    }

    /// Finishes deletions a quit cut short.
    func clearDiscarded() {
        let folder = Store.gamesFolder
        Task.detached(priority: .background) {
            for aside in Discard.leftovers(in: folder) { try? FileManager.default.removeItem(at: aside) }
        }
    }

    func locateOriginalWithPanel(_ id: Game.ID) {
        guard let game = game(id) else { return }
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = true
        panel.treatsFilePackagesAsDirectories = false
        panel.allowedContentTypes = [.folder, .applicationBundle]
        panel.message = String(localized: "Choose where \(game.title) is now: its folder or Mac .app.")
        panel.prompt = String(localized: "Locate")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        Task { await locateOriginal(id, at: url) }
    }

    /// Points a game at where its original is now; its working copy, mods and saves stay as they are.
    /// Files of another version are an update, which asks first.
    func locateOriginal(_ id: Game.ID, at url: URL) async {
        if let other = games.first(where: { $0.id != id && $0.sourcePath == url.path }) {
            notice = String(localized: "This version is already in the library as \(other.title).")
            return
        }
        let result = await Task.detached(priority: .userInitiated) { () -> Result<InspectedGame, LocateError> in
            do throws(LocateError) { return .success(try Self.inspect(url)) } catch { return .failure(error) }
        }.value
        guard let game = game(id) else { return }
        switch result {
        case .failure(let error):
            notice = error.message
            log.post(.warning, "\(url.path) isn't \(game.title): \(error)", source: "Library")
        case .success(let found):
            guard Self.isSameGame(found, as: game) else {
                prepareUpdate(id, from: url)
                return
            }
            update(id) {
                $0.sourcePath = found.source.path
                $0.basePath = found.base.path
                $0.kind = found.kind
            }
            log.post(.info, "Found \(game.title) at \(url.path)", source: "Library")
            coverChanged(id)
            checkScripts()
            refreshOriginals()
        }
    }

    /// The same version of the same game, as far as its files say; what they don't say doesn't count against it.
    private static func isSameGame(_ found: InspectedGame, as game: Game) -> Bool {
        func agree(_ a: String?, _ b: String?) -> Bool { a == nil || b == nil || a == b }
        return agree(found.gameVersion, game.gameVersion) && agree(found.saveDirectory, game.saveDirectory)
            && agree(found.detected.version?.description, game.version?.description)
    }
}

/// The inspector's Location row: Show in Finder, or what happened to the original and Locate….
struct LocationRows: View {
    @Environment(AppModel.self) private var model
    let game: Game

    var body: some View {
        if let missing = model.missingOriginals[game.id] {
            LabeledContent("Location") {
                Button("Locate…") { model.locateOriginalWithPanel(game.id) }
                    .help("Show RenChan where the game is now; its saves, mods and playtime stay")
            }
            Label { Text(message(missing)) } icon: {
                Image(systemName: missing.hasCopy ? "info.circle" : "exclamationmark.triangle")
            }
            .font(.callout)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .id("location")
        } else {
            LabeledContent("Location") {
                Button("Show in Finder") { model.showInFinder(game.id) }
            }
        }
    }

    private func message(_ missing: MissingOriginal) -> String {
        let name = game.sourceURL.lastPathComponent
        switch (missing.place, missing.hasCopy) {
        case (.diskAway(let disk), true):
            return String(localized: "“\(name)” is on the disk “\(disk)”, which isn't connected. RenChan plays its own copy.")
        case (.diskAway(let disk), false):
            return String(localized: "“\(name)” is on the disk “\(disk)”, which isn't connected.")
        case (_, true):
            return String(localized: "“\(name)” was moved or deleted. RenChan plays its own copy.")
        case (_, false):
            return String(localized: "“\(name)” was moved or deleted. Locate it to play.")
        }
    }
}
