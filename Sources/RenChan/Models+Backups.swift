import Foundation
import RenChanKit

/// Save backups (S-012): back up, list, restore, move to Trash.
extension AppModel {
    func backups(_ id: Game.ID) -> [SaveBackup] {
        memoized("backups-\(id)", key: backupRevision) { SaveBackups.list(Store.backupsFolder(id)) }
    }

    /// When the person last backed up, for the inspector: dates only, without measuring every backup.
    func lastManualBackup(_ id: Game.ID) -> Date? {
        memoized("last-backup-\(id)", key: backupRevision) {
            SaveBackups.list(Store.backupsFolder(id), measured: false).first { $0.reason == .manual }?.date
        }
    }

    func canBackUp(_ game: Game) -> Bool {
        saveFolder(game).map { FileManager.default.fileExists(atPath: $0.path) } ?? false
    }

    func backUpSaves(_ id: Game.ID) {
        guard let game = game(id), let saves = saveFolder(game) else { return }
        do {
            let backup = try SaveBackups.backUp(saves: saves, into: Store.backupsFolder(id))
            backupRevision += 1
            log.post(.info, "Backed up \(backup.contents) of \(game.title)", source: "Saves")
        } catch {
            log.post(.error, "Couldn't back up the saves of \(game.title): \(error.localizedDescription)", source: "Saves")
            notice = String(localized: "RenChan couldn't back up the saves: \(error.localizedDescription)")
        }
    }

    /// Before RenChan writes to a game's saves or persistent data. A backup that fails stops the change:
    /// every one of these actions promises there is a way back. Nothing to back up yet is fine.
    func backUpBeforeEditing(_ game: Game, modded: Bool) throws {
        guard let folder = savesFolder(game, modded: modded), FileManager.default.fileExists(atPath: folder.path) else { return }
        try SaveBackups.backUp(saves: folder, into: Store.backupsFolder(game.id), reason: .beforeEdit, modded: modded)
        backupRevision += 1
    }

    /// Restores after backing up the current saves. Refused while the game plays: Ren'Py would write over it.
    func restore(_ backup: SaveBackup, for id: Game.ID) {
        confirmRestore = nil
        // A backup of the modded saves goes back to the modded saves, never over the game's own.
        guard let game = game(id), let saves = savesFolder(game, modded: backup.modded), !playing.contains(id) else { return }
        let copy = backup.modded ? Store.moddedCopy(id) : Store.workingCopy(id)
        do {
            try SaveBackups.restore(backup, saves: saves, workingSaves: copy.appending(path: "game/saves", directoryHint: .isDirectory),
                                    root: Store.backupsFolder(id))
            backupRevision += 1
            log.post(.info, "Restored the saves of \(game.title) from \(backup.id); the replaced saves were backed up", source: "Saves")
        } catch {
            log.post(.error, "Couldn't restore the saves of \(game.title): \(error.localizedDescription)", source: "Saves")
            notice = String(localized: "RenChan couldn't restore the saves: \(error.localizedDescription)")
        }
    }

    func trash(_ backup: SaveBackup) {
        do {
            try SaveBackups.trash(backup)
            backupRevision += 1
        } catch {
            notice = error.localizedDescription
        }
    }
}
