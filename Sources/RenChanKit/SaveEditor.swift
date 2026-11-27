import Foundation

/// A variable in a save, as RenChan's save tool reports it (S-036).
public struct SaveVariable: Codable, Hashable, Sendable, Identifiable {
    public enum Kind: String, Codable, Sendable { case bool, int, float, string, none, other }
    public var id: String { name }
    public var name: String
    public var kind: Kind
    /// The value: true/false, a number, the text, or a short description for other kinds.
    public var value: String
    /// For a value inside a list or dictionary, the name of the item it belongs to, such as "Hawaiian Dream".
    public var note: String?
    /// A persistent value the game's code sets but hasn't yet, such as the switch for a gallery not reached:
    /// the value shown is off or 0, and changing it sets it for the first time.
    public var unset: Bool?
    /// For a counter such as Echoes of Allure's highest_chapter_completed, the highest number the game's code
    /// compares it with or sets it to (S-045): the chapter count, which opens every chapter.
    public var suggested: Int?

    public init(name: String, kind: Kind, value: String, note: String? = nil, unset: Bool? = nil, suggested: Int? = nil) {
        self.name = name
        self.kind = kind
        self.value = value
        self.note = note
        self.unset = unset
        self.suggested = suggested
    }

    /// The suggested number, when the counter is below it.
    public var suggestion: Int? {
        guard kind == .int, let suggested, let current = Int(value), current < suggested else { return nil }
        return suggested
    }

    public var editable: Bool { [.bool, .int, .float, .string].contains(kind) }

    /// Words in the names of values games use to remember what the player unlocked, saw or finished.
    public static let unlockWords = ["unlock", "gallery", "seen", "ending", "achiev", "replay", "complete", "cleared"]

    /// On/off values a game keeps for its own gallery or unlocks, such as "lucy_img_main8_201_unlocked" or
    /// "gallery_lucy1": games with their own gallery check these, not Ren'Py's list of seen images (S-040).
    public var isUnlockFlag: Bool {
        guard kind == .bool else { return false }
        let name = name.lowercased()
        return Self.unlockWords.contains { name.contains($0) }
    }

    /// What Unlock Everything sets (S-046): every unlock switch that's off turned on, and every counter below its
    /// suggestion set to it, such as Echoes of Allure's last chapter.
    public static func unlockChanges(_ variables: [SaveVariable]) -> [String: Any] {
        var changes: [String: Any] = [:]
        for variable in variables {
            if variable.isUnlockFlag && variable.value == "false" { changes[variable.name] = true }
            if let suggestion = variable.suggestion { changes[variable.name] = suggestion }
        }
        return changes
    }

    /// The JSON value to send back for the text typed, or nil when it doesn't fit the kind.
    public func encode(_ text: String) -> Any? {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        switch kind {
        case .bool: return ["true": true, "false": false][trimmed.lowercased()]
        case .int: return Int(trimmed)
        case .float: return Double(trimmed.replacingOccurrences(of: ",", with: "."))
        case .string: return text
        case .none, .other: return nil
        }
    }
}

/// A list or set in the persistent data that the game adds names to as the player unlocks them, such as
/// Desirium's unlocked_girls or Echoes of Allure's scene replays, with how many names its own code would add.
public struct UnlockList: Codable, Hashable, Sendable, Identifiable {
    public var id: String { name }
    public var name: String
    /// Names in the list now.
    public var count: Int
    /// Names the game's code adds to it that aren't in it yet.
    public var missing: Int

    public init(name: String, count: Int, missing: Int) {
        self.name = name
        self.count = count
        self.missing = missing
    }
}

/// RenChan's save tool: a Ren'Py command, renchan_saves, in RenChan's copy of the game (S-036).
/// It runs the game's own Ren'Py without a window, so the save is read with the game's real classes and
/// written back signed with this Mac's keys, like Ren'Py's own saves. Only plain values change.
public enum SaveTool {
    public static let fileName = "zz_renchan_saves.rpy"

    public static func install(copy: URL) throws {
        try CopyScript.place(source, named: fileName, in: copy)
    }

    /// renchan_saves dump SLOT OUT.json, or renchan_saves set SLOT CHANGES.json OUT.json
    public static func dumpArguments(slot: String, output: URL) -> [String] { ["renchan_saves", "dump", slot, output.path] }
    public static func setArguments(slot: String, changes: URL, output: URL) -> [String] { ["renchan_saves", "set", slot, changes.path, output.path] }
    /// The same changes in several saves at once, such as every save of the game.
    public static func setArguments(slots: [String], changes: URL, output: URL) -> [String] { setArguments(slot: slots.joined(separator: ","), changes: changes, output: output) }
    /// Persistent data, shared by every save (S-040): its fields, changes to them, and every image marked as seen.
    public static func persistentDumpArguments(output: URL) -> [String] { ["renchan_saves", "pdump", "-", output.path] }
    public static func persistentSetArguments(changes: URL, output: URL) -> [String] { ["renchan_saves", "pset", "-", changes.path, output.path] }
    public static func unlockImagesArguments(output: URL) -> [String] { ["renchan_saves", "unlock", "-", output.path] }
    /// Lists every picture of the game and where its bytes are, for RenChan's gallery (S-042).
    public static func picturesArguments(output: URL) -> [String] { ["renchan_saves", "pictures", "-", output.path] }
    /// Adds every name the game's own code unlocks to its unlock lists (S-040).
    public static func fillListsArguments(output: URL) -> [String] { ["renchan_saves", "fill", "-", output.path] }
    /// Unlock Everything (S-046): the changes (unlock switches, counters), then the unlock lists, every scene and
    /// every image, written once.
    public static func unlockEverythingArguments(changes: URL, output: URL) -> [String] { ["renchan_saves", "all", "-", changes.path, output.path] }
    /// Marks every label of the game as seen, which unlocks Ren'Py replays (S-040).
    public static func unlockReplaysArguments(output: URL) -> [String] { ["renchan_saves", "replays", "-", output.path] }

    public struct Report: Decodable, Sendable {
        public var variables: [SaveVariable]?
        public var changed: [String]?
        public var refused: [String]?
        /// How many saves a change was written into.
        public var saves: Int?
        /// Images newly marked as seen by unlock, scenes by replays, names added by fill.
        public var unlocked: Int?
        /// Images the game defines, for unlock.
        public var images: Int?
        /// The game's own labels (scenes), and how many were played, for replays.
        public var labels: Int?
        public var seenLabels: Int?
        /// Every picture of the game, for pictures.
        public var pictures: [GamePicture]?
        /// The game's own unlock lists, for pdump.
        public var lists: [UnlockList]?
        /// Scenes marked as seen and names added to unlock lists, for all.
        public var scenes: Int?
        public var names: Int?
        public var error: String?
    }

    public static func readReport(_ url: URL) throws -> Report {
        try JSONDecoder().decode(Report.self, from: Data(contentsOf: url))
    }

    public static func writeChanges(_ changes: [String: Any], to url: URL) throws {
        try JSONSerialization.data(withJSONObject: changes, options: [.sortedKeys]).write(to: url)
    }
}
