import Foundation
import Testing
@testable import RenChanKit

@Test func aMissingOriginalSaysWhetherItsDiskIsAway() throws {
    let root = Fixture.folder()
    defer { try? FileManager.default.removeItem(at: root) }
    let volumes = root.appending(path: "Volumes", directoryHint: .isDirectory)
    let base = Fixture.game(at: volumes.appending(path: "Games/Eden", directoryHint: .isDirectory))
    #expect(Originals.place(of: base, volumes: volumes) == .found)
    try FileManager.default.removeItem(at: base)
    #expect(Originals.place(of: base, volumes: volumes) == .missing)
    try FileManager.default.removeItem(at: volumes.appending(path: "Games"))
    #expect(Originals.place(of: base, volumes: volumes) == .diskAway("Games"))
    #expect(Originals.place(of: root.appending(path: "Elsewhere"), volumes: volumes) == .missing)
}

/// Remove and Update delete RenChan's folders for a game; they must know when one is the last copy left.
@Test func theLastCopyOfAGameIsFound() throws {
    let root = Fixture.folder()
    defer { try? FileManager.default.removeItem(at: root) }
    let folder = root.appending(path: "Games/1", directoryHint: .isDirectory)
    let play = Fixture.game(at: folder.appending(path: "play", directoryHint: .isDirectory))
    let modded = Fixture.game(at: folder.appending(path: "play-modded", directoryHint: .isDirectory))
    func last(_ source: URL, _ base: URL) -> [String] {
        Originals.lastCopies(source: source, base: base, folder: folder, workingCopy: play, moddedCopy: modded).map(\.lastPathComponent)
    }
    // A folder the person added: nothing while it's there, the plain copy once it's gone, the modded one after that.
    let added = Fixture.game(at: root.appending(path: "Eden", directoryHint: .isDirectory))
    #expect(last(added, added).isEmpty)
    #expect(Originals.files(base: added, workingCopy: play) == added)
    try FileManager.default.removeItem(at: added)
    #expect(last(added, added) == ["play"])
    #expect(Originals.files(base: added, workingCopy: play) == play)
    // A zip: its unpacked folder is the last copy only once the zip is gone.
    let zip = root.appending(path: "Game.zip")
    try Data("PK".utf8).write(to: zip)
    let unpacked = Fixture.game(at: folder.appending(path: "source/Game-1.0", directoryHint: .isDirectory))
    #expect(last(zip, unpacked).isEmpty)
    try FileManager.default.removeItem(at: zip)
    #expect(last(zip, unpacked) == ["source"])
    try FileManager.default.removeItem(at: play)
    #expect(last(added, added) == ["play-modded"])
    #expect(Originals.files(base: added, workingCopy: play) == nil)
}

@Test func aCopyMadeFromTheWorkingCopyLeavesItsSavesOut() throws {
    let root = Fixture.folder()
    defer { try? FileManager.default.removeItem(at: root) }
    let play = Fixture.game(at: root.appending(path: "play", directoryHint: .isDirectory), files: ["game/saves/1-1-LT1.save": "a"])
    let modded = root.appending(path: "play-modded", directoryHint: .isDirectory)
    try WorkingCopy.prepare(base: play, copy: modded, allowFullCopy: true, leavingOut: ["game/saves"])
    #expect(Originals.hasGame(modded) && !FileManager.default.fileExists(atPath: modded.appending(path: "game/saves").path))
    #expect(FileManager.default.fileExists(atPath: play.appending(path: "game/saves/1-1-LT1.save").path))
}

@Test func aDiscardedFolderIsGoneAtOnceAndFoundAgainAfterAQuit() throws {
    let root = Fixture.folder()
    defer { try? FileManager.default.removeItem(at: root) }
    let game = Fixture.game(at: root.appending(path: "one", directoryHint: .isDirectory))
    let aside = try #require(Discard.setAside(game, in: root))
    #expect(!FileManager.default.fileExists(atPath: game.path))
    #expect(Discard.leftovers(in: root).map(\.lastPathComponent) == [aside.lastPathComponent])
    #expect(Discard.setAside(game, in: root) == nil)
}
