import Foundation
import Testing
@testable import RenChanKit

@Test func theLibrarySortsBothWaysWithTiesByTitle() {
    func game(_ title: String, rating: Int? = nil, played: TimeInterval? = nil) -> Game {
        var game = Game(title: title, sourcePath: "/\(title)", kind: .folder, basePath: "/\(title)", lastPlayed: played.map(Date.init(timeIntervalSince1970:)))
        game.rating = rating
        return game
    }
    let games = [game("Cranes", played: 20), game("Bridge", rating: 5, played: 10), game("Alps"), game("Dunes", rating: 2)]
    #expect(LibrarySort.title.sorted(games, ascending: false).map(\.title) == ["Dunes", "Cranes", "Bridge", "Alps"])
    #expect(LibrarySort.rating.sorted(games, ascending: false).map(\.title) == ["Bridge", "Dunes", "Alps", "Cranes"])
    #expect(LibrarySort.rating.sorted(games, ascending: true).map(\.title) == ["Alps", "Cranes", "Dunes", "Bridge"])
    #expect(LibrarySort.lastPlayed.sorted(games, ascending: false).map(\.title) == ["Cranes", "Bridge", "Alps", "Dunes"])
    #expect(RecentGames.list(games).map(\.title) == ["Cranes", "Bridge"])
    #expect(RecentGames.list(games, limit: 1).map(\.title) == ["Cranes"])
}
