import Foundation

/// Where a game's original files are now: people move, delete and unplug them after adding a game (S-049).
public enum OriginalPlace: Hashable, Sendable {
    case found
    /// Moved or deleted.
    case missing
    /// On a disk that isn't connected, by its name.
    case diskAway(String)
}

public enum Originals {
    /// True when `base` still holds a game.
    public static func hasGame(_ base: URL) -> Bool {
        FileManager.default.fileExists(atPath: base.appending(path: "game").path)
    }

    /// Where the game folder `base` is. `volumes` is /Volumes, or a pretend one in tests.
    public static func place(of base: URL, volumes: URL = URL(fileURLWithPath: "/Volumes", isDirectory: true)) -> OriginalPlace {
        if hasGame(base) { return .found }
        let root = volumes.pathComponents, parts = base.pathComponents
        guard parts.count > root.count, Array(parts.prefix(root.count)) == root else { return .missing }
        let disk = parts[root.count]
        return FileManager.default.fileExists(atPath: volumes.appending(path: disk).path) ? .missing : .diskAway(disk)
    }

    /// What RenChan can read the game from: the original, else its own plain working copy; nil when neither is left.
    public static func files(base: URL, workingCopy: URL) -> URL? {
        [base, workingCopy].first(where: hasGame)
    }

    /// The folders in RenChan's `folder` for this game that hold the last copy of it RenChan knows of: none while
    /// the original is there, else the unpacked zip, else a working copy. Deleting these for good would lose the game.
    public static func lastCopies(source: URL, base: URL, folder: URL, workingCopy: URL, moddedCopy: URL) -> [URL] {
        if let unpacked = topFolder(of: base, in: folder) {
            if FileManager.default.fileExists(atPath: source.path) { return [] }
            if hasGame(base) { return [folder.appending(path: unpacked, directoryHint: .isDirectory)] }
        } else if hasGame(base) {
            return []
        }
        return [workingCopy, moddedCopy].first(where: hasGame).map { [$0] } ?? []
    }

    /// "source" for …/Games/<id>/source/Game-1.0/: the folder right under the game's own folder; nil outside it.
    /// Links are resolved first: /tmp and /private/tmp are one folder.
    public static func topFolder(of url: URL, in folder: URL) -> String? {
        let resolved = url.resolvingSymlinksInPath().path
        let root = folder.resolvingSymlinksInPath().path
        let prefix = root.hasSuffix("/") ? root : root + "/"
        guard resolved.hasPrefix(prefix) else { return nil }
        return resolved.dropFirst(prefix.count).split(separator: "/").first.map(String.init)
    }
}

/// Deletes big folders without waiting for them: a game can hold tens of thousands of files.
public enum Discard {
    static let prefix = ".discarded-"

    /// Renames `folder` into `parent` (same disk), so it is gone from its place at once. Returns what is left to
    /// delete, or nil when there was no such folder. When it can't be renamed, it is deleted here instead.
    public static func setAside(_ folder: URL, in parent: URL) -> URL? {
        guard FileManager.default.fileExists(atPath: folder.path) else { return nil }
        let aside = parent.appending(path: prefix + UUID().uuidString, directoryHint: .isDirectory)
        do {
            try FileManager.default.moveItem(at: folder, to: aside)
            return aside
        } catch {
            try? FileManager.default.removeItem(at: folder)
            return nil
        }
    }

    /// Folders set aside whose deletion was cut short (RenChan quit meanwhile).
    public static func leftovers(in parent: URL) -> [URL] {
        ((try? FileManager.default.contentsOfDirectory(at: parent, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.lastPathComponent.hasPrefix(prefix) }
    }
}
