import Foundation

/// Where the person is with a game (S-011). Playing a game moves it from notStarted to playing.
public enum PlayStatus: String, Codable, CaseIterable, Sendable {
    case notStarted, playing, finished
}

/// The library filter: status, a lowest rating, and labels a game must all have (S-011).
public struct LibraryFilter: Equatable, Sendable {
    public var status: PlayStatus?
    /// 1 to 5: games rated this or more.
    public var minimumRating: Int?
    public var labels: Set<String> = []
    /// Games by this developer (S-043).
    public var developer: String?
    /// Games with every one of these tags from their page (S-043).
    public var tags: Set<String> = []

    public init(status: PlayStatus? = nil, minimumRating: Int? = nil, labels: Set<String> = [], developer: String? = nil, tags: Set<String> = []) {
        self.status = status
        self.minimumRating = minimumRating
        self.labels = labels
        self.developer = developer
        self.tags = tags
    }

    public var isActive: Bool { status != nil || minimumRating != nil || !labels.isEmpty || developer != nil || !tags.isEmpty }

    public func matches(_ game: Game) -> Bool {
        if let status, game.status != status { return false }
        if let minimumRating, (game.rating ?? 0) < minimumRating { return false }
        if let developer, game.developer?.caseInsensitiveCompare(developer) != .orderedSame { return false }
        let gameTags = Set(game.tags.map { $0.lowercased() })
        guard tags.allSatisfy({ gameTags.contains($0.lowercased()) }) else { return false }
        let has = Set(game.labels.map { $0.lowercased() })
        return labels.allSatisfy { has.contains($0.lowercased()) }
    }
}

public enum Labels {
    /// Adds a label: trimmed, once whatever its case, in A to Z order.
    public static func add(_ label: String, to labels: [String]) -> [String] {
        let clean = label.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, !labels.contains(where: { $0.caseInsensitiveCompare(clean) == .orderedSame }) else { return labels }
        return (labels + [clean]).sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    /// Every developer in the library, A to Z, once.
    public static func developers(in games: [Game]) -> [String] {
        unique(games.compactMap(\.developer))
    }

    /// The tags most games share, most common first then A to Z, at most `limit`.
    public static func commonTags(in games: [Game], limit: Int = 20) -> [String] {
        var counts: [String: (name: String, count: Int)] = [:]
        for tag in games.flatMap(\.tags) {
            let clean = tag.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !clean.isEmpty else { continue }
            let key = clean.lowercased()
            counts[key] = (counts[key]?.name ?? clean, (counts[key]?.count ?? 0) + 1)
        }
        return counts.values.sorted { $0.count != $1.count ? $0.count > $1.count : $0.name.localizedStandardCompare($1.name) == .orderedAscending }
            .prefix(limit).map(\.name)
    }

    static func unique(_ names: [String]) -> [String] {
        var seen = Set<String>()
        return names.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && seen.insert($0.lowercased()).inserted }
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    /// Every label in the library, A to Z, once.
    public static func all(in games: [Game]) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for label in games.lazy.flatMap(\.labels) {
            let clean = label.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !clean.isEmpty, seen.insert(clean.folding(options: .caseInsensitive, locale: nil)).inserted else { continue }
            result.append(clean)
        }
        return result.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }
}

extension Game {
    /// A run started: record it, and a game not started is now being played.
    public mutating func markPlayed(at date: Date) {
        lastPlayed = date
        if status == .notStarted { status = .playing }
    }
}
