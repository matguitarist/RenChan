import Foundation
import RenChanKit

/// What RenChan reads from each game's scripts, once per version of its files (S-044).
extension AppModel {
    /// Reads the scripts of every game not read since it was added or updated, one game at a time, off the main thread.
    func checkScripts() {
        guard scriptsTask == nil, games.contains(where: { $0.scriptsChecked != $0.scriptsStamp }) else { return }
        scriptsTask = Task {
            while !Task.isCancelled, let id = games.first(where: { $0.scriptsChecked != $0.scriptsStamp })?.id {
                await checkScripts(id)
            }
            scriptsTask = nil
        }
    }

    func checkScripts(_ id: Game.ID) async {
        guard let game = game(id) else { return }
        let base = gameFiles(game) ?? game.baseURL, stamp = game.scriptsStamp
        let found = await Task.detached(priority: .utility) { GameScripts.walkthroughSwitch(base: base) }.value
        if found != game.walkthroughSwitch, let found {
            log.post(.info, "\(game.title) has its own walkthrough switch, \(found)", source: "Library")
        }
        update(id) {
            $0.walkthroughSwitch = found
            $0.scriptsChecked = stamp
        }
    }
}
