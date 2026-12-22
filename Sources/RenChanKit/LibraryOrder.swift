import Foundation

/// What the library is sorted by (S-006, S-051).
public enum LibrarySort: String, CaseIterable, Identifiable, Sendable {
    case title, added, lastPlayed, playtime, rating
    public var id: String { rawValue }

    /// The order a sort starts in: titles from A, everything else from the newest or highest.
    public var startsAscending: Bool { self == .title }

    /// Games that compare the same (never played, not rated) stay in title order, whichever way the sort goes.
    public func sorted(_ games: [Game], ascending: Bool) -> [Game] {
        games.sorted { a, b in
            switch compare(a, b) {
            case .orderedAscending: ascending
            case .orderedDescending: !ascending
            case .orderedSame: a.title.localizedStandardCompare(b.title) == .orderedAscending
            }
        }
    }

    public func compare(_ a: Game, _ b: Game) -> ComparisonResult {
        switch self {
        case .title: a.title.localizedStandardCompare(b.title)
        case .added: Self.order(a.added, b.added)
        case .lastPlayed: Self.order(a.lastPlayed ?? .distantPast, b.lastPlayed ?? .distantPast)
        case .playtime: Self.order(a.playtime, b.playtime)
        case .rating: Self.order(a.rating ?? 0, b.rating ?? 0)
        }
    }

    private static func order<T: Comparable>(_ a: T, _ b: T) -> ComparisonResult {
        a < b ? .orderedAscending : a > b ? .orderedDescending : .orderedSame
    }
}

/// The games played last, newest first, for Continue and the Dock menu (S-050).
public enum RecentGames {
    public static func list(_ games: [Game], limit: Int = 5) -> [Game] {
        Array(games.filter { $0.lastPlayed != nil }.sorted { $0.lastPlayed! > $1.lastPlayed! }.prefix(limit))
    }
}
