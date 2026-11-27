import Foundation
import RenChanKit
import SwiftUI

/// What Unlock Everything did, for the line under the variables.
struct UnlockEverythingResult {
    var images: Int
    var scenes: Int
    var names: Int
    var values: Int
}

/// Unlock Everything (S-046): one backup, then the game's unlock values, its unlock lists, every scene and every image.
extension AppModel {
    func unlockEverything(_ changes: [String: Any], of game: Game, modded: Bool) async throws -> UnlockEverythingResult {
        if let folder = savesFolder(game, modded: modded), FileManager.default.fileExists(atPath: folder.path) {
            _ = try SaveBackups.backUp(saves: folder, into: Store.backupsFolder(game.id), reason: .beforeEdit, modded: modded)
            backupRevision += 1
        }
        let changesFile = Self.changesFile(game)
        defer { try? FileManager.default.removeItem(at: changesFile) }
        try SaveTool.writeChanges(changes, to: changesFile)
        let report = try await runSaveTool(game, modded: modded) { SaveTool.unlockEverythingArguments(changes: changesFile, output: $0) }
        let result = UnlockEverythingResult(images: report.unlocked ?? 0, scenes: report.scenes ?? 0, names: report.names ?? 0, values: report.changed?.count ?? 0)
        log.post(.info, "Unlocked everything in \(game.title): \(result.values) values, \(result.names) list names, \(result.scenes) scenes, \(result.images) images",
                 source: "Saves")
        return result
    }
}

/// The persistent page's "Everything" row and its question.
struct UnlockEverythingRow: View {
    @Environment(AppModel.self) private var model
    let game: Game
    let modded: Bool
    let images: Int
    let scenes: Int
    let names: Int
    let variables: [SaveVariable]
    /// Unsaved changes on the page: Unlock Everything waits for them to be saved or reverted.
    let hasEdits: Bool
    let busy: Bool
    let started: () -> Void
    let finished: (Result<UnlockEverythingResult, Error>) -> Void
    @State private var confirm = false

    private var changes: [String: Any] { SaveVariable.unlockChanges(variables) }
    private var summary: String { Self.summary(images: images, scenes: scenes, names: names, values: changes.count) }

    var body: some View {
        LabeledContent("Everything") {
            Button("Unlock Everything…") { confirm = true }
                .disabled(busy || hasEdits || summary.isEmpty || model.playing.contains(game.id))
                .help(hasEdits ? String(localized: "Save or revert your changes first.")
                               : String(localized: "Back up the saves once, then turn on the unlock values, add the unlock lists’ names, and mark every scene and image as seen"))
        }
        .confirmationDialog(String(localized: "Unlock \(summary)?"), isPresented: $confirm) {
            Button("Unlock Everything") { run() }
        } message: {
            Text("RenChan backs up the saves first, then unlocks each in turn. Text you haven’t read stays unread, so Skip still stops there.")
        }
    }

    private func run() {
        let changes = changes
        started()
        Task {
            do { finished(.success(try await model.unlockEverything(changes, of: game, modded: modded))) } catch { finished(.failure(error)) }
        }
    }

    /// "40 images, 90 scenes, 5 list entries and 12 values", leaving out what there's none of.
    static func summary(images: Int, scenes: Int, names: Int, values: Int) -> String {
        var parts: [String] = []
        if images > 0 { parts.append(images == 1 ? String(localized: "1 image") : String(localized: "\(images) images")) }
        if scenes > 0 { parts.append(scenes == 1 ? String(localized: "1 scene") : String(localized: "\(scenes) scenes")) }
        if names > 0 { parts.append(names == 1 ? String(localized: "1 list entry") : String(localized: "\(names) list entries")) }
        if values > 0 { parts.append(values == 1 ? String(localized: "1 value") : String(localized: "\(values) values")) }
        let formatter = ListFormatter()
        formatter.locale = .app
        return formatter.string(from: parts) ?? parts.joined(separator: ", ")
    }
}
