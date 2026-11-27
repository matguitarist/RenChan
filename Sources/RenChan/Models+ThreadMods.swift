import AppKit
import Foundation
import RenChanKit

/// Walkthrough mods from a game's F95zone thread (S-047): only the thread the person linked, never a search.
extension AppModel {
    /// Reads the game's linked thread for the walkthrough mods its first post links to.
    func checkThreadMods(_ id: Game.ID) async {
        guard let thread = game(id)?.f95Thread, !checkingThreadMods.contains(id) else { return }
        checkingThreadMods.insert(id)
        defer { checkingThreadMods.remove(id) }
        do {
            let found = try await GameSources.info(for: thread, userAgent: Self.userAgent).info
            update(id) { $0.threadMods = ThreadModsCheck(page: thread.absoluteString, mods: found.mods) }
            log.post(.info, "Found \(found.mods.count) walkthrough mods in \(game(id)?.title ?? "")'s F95zone thread", source: "Mods")
        } catch GameSources.Failure.loginWall {
            if f95Account != nil { f95Expired = true }
            update(id) { $0.threadMods = ThreadModsCheck(page: thread.absoluteString, mods: [], loginWall: true) }
            log.post(.info, "\(game(id)?.title ?? "")'s F95zone thread needs a login; RenChan can't read its mods", source: "Mods")
        } catch {
            notice = Self.detailsMessage(error)
        }
    }

    /// Once per linked thread, when the game's Mods are shown; never in a test run.
    func checkThreadModsIfNew(_ id: Game.ID) {
        guard !Store.isOverridden, let game = game(id), let thread = game.f95Thread,
              game.threadMods?.page != thread.absoluteString else { return }
        Task { await checkThreadMods(id) }
    }

    func openThreadLink(_ link: String) {
        if let url = URL(string: link) { NSWorkspace.shared.open(url) }
    }
}
