import AppKit
import PictureKitUI
import ProcessKit
import RenChanKit
import SwiftUI

/// Which saves a Saves window shows: the game's own, or the ones made with mods on (S-035).
struct SavesRef: Codable, Hashable {
    var game: Game.ID
    var modded = false
    /// Opens on the persistent data (S-040), for snapshots.
    var persistent: Bool?
}

/// Saves: browse a game's saves and change a save's variables (S-035, S-036).
extension AppModel {
    func savesFolder(_ game: Game, modded: Bool) -> URL? {
        guard let directory = game.saveDirectory else { return nil }
        let root = modded ? Store.moddedSaves(game.id) : Store.saveRoot
        return root.appending(path: directory, directoryHint: .isDirectory)
    }

    /// One folder listing, not a read of every save: the toolbar asks on every redraw.
    func hasModdedSaves(_ game: Game) -> Bool {
        guard let folder = savesFolder(game, modded: true), FileManager.default.fileExists(atPath: folder.path) else { return false }
        return SaveFolder.count(folder) > 0
    }

    func showSaves(_ id: Game.ID) { savesToOpen = SavesRef(game: id) }

    /// Moves a save to the Trash. Ren'Py also keeps a copy in the game's own game/saves (here, RenChan's copy of
    /// the game) and brings back whichever it finds, so that copy goes too.
    func trashSave(_ save: SaveFile, of game: Game, modded: Bool) {
        do {
            try Store.trash(save.url)
            let copy = modded ? Store.moddedCopy(game.id) : Store.workingCopy(game.id)
            let twin = copy.appending(path: "game/saves/\(save.url.lastPathComponent)")
            if FileManager.default.fileExists(atPath: twin.path) { try FileManager.default.removeItem(at: twin) }
            log.post(.info, "Moved the save \(save.slot) to the Trash", source: "Saves")
        } catch {
            notice = String(localized: "RenChan couldn't move the save to the Trash: \(error.localizedDescription)")
        }
    }

    /// Runs RenChan's save tool with the game's own Ren'Py, without a window. Runs for one game take turns,
    /// each with its own report and log, so two of them never read each other's changes or write into one copy at once.
    func runSaveTool(_ game: Game, modded: Bool, _ arguments: (URL) -> [String]) async throws -> SaveTool.Report {
        saveToolRuns[game.id, default: 0] += 1
        defer {
            saveToolRuns[game.id, default: 1] -= 1
            if saveToolRuns[game.id] == 0 { saveToolRuns[game.id] = nil }
        }
        let previous = saveToolTurns[game.id]
        let (turn, done) = AsyncStream<Void>.makeStream()
        let mine = Task { for await _ in turn {} }
        saveToolTurns[game.id] = mine
        defer {
            done.finish()
            if saveToolTurns[game.id] == mine { saveToolTurns[game.id] = nil }
        }
        await previous?.value
        guard !playing.contains(game.id) else { throw SaveToolError(String(localized: "Quit \(game.title) first: it would write over the save.")) }
        guard let runtime = installedRuntime(for: game) else {
            throw SaveToolError(String(localized: "Play \(game.title) once first, so RenChan has its Ren'Py \(runtimeVersion(for: game))."))
        }
        let copy = modded ? Store.moddedCopy(game.id) : Store.workingCopy(game.id)
        if !Originals.hasGame(copy) {
            guard let files = gameFiles(game) else { throw SaveToolError(filesMissingMessage(game)) }
            try WorkingCopy.prepare(base: files, copy: copy, allowFullCopy: false, leavingOut: leftOut(of: files, for: game))
        }
        var environment = modded ? try prepareMods(game, copy: copy) : [:]
        // With every mod off, prepareMods says nothing about the saves; the modded saves are still the ones to read and write.
        if modded { environment.merge(ModInstaller.environment(modded: true, saves: Store.moddedSaves(game.id))) { _, new in new } }
        try SaveTool.install(copy: copy)
        if Store.isOverridden { environment["HOME"] = Store.renpyHome.path }
        let run = UUID().uuidString.prefix(8)
        let report = Store.gameFolder(game.id).appending(path: "save-tool-\(run).json")
        defer { try? FileManager.default.removeItem(at: report) }
        let plan = LaunchPlan(runtime: runtime, copy: copy, outputFile: Store.gameFolder(game.id).appending(path: "save-tool.log"),
                              environment: environment, arguments: arguments(report))
        // Awaited, not run: closing the window mustn't stop Ren'Py halfway through writing a save.
        let output = try await plan.start().wait()
        guard let result = try? SaveTool.readReport(report) else {
            let tail = LaunchResult.read(copy: copy, outputFile: plan.outputFile, exitCode: LaunchPlan.exitCode(of: output), started: .distantPast).outputTail
            log.post(.error, "The save tool failed for \(game.title): \(tail.suffix(400))", source: "Saves")
            throw SaveToolError(String(localized: "Ren'Py couldn't read this save. The Log has what it said."))
        }
        if let error = result.error { throw SaveToolError(error) }
        return result
    }

    func readVariables(_ save: SaveFile, of game: Game, modded: Bool) async throws -> [SaveVariable] {
        try await runSaveTool(game, modded: modded) { SaveTool.dumpArguments(slot: save.slot, output: $0) }.variables ?? []
    }

    /// Backs up the saves, then writes the changes. Returns what Ren'Py changed.
    func writeVariables(_ changes: [String: Any], in save: SaveFile, of game: Game, modded: Bool) async throws -> [String] {
        try await writeVariables(changes, in: [save], of: game, modded: modded).changed
    }

    /// The same changes in several saves, after one backup: "Save to All Saves". Returns what changed and in how many saves.
    func writeVariables(_ changes: [String: Any], in saves: [SaveFile], of game: Game, modded: Bool) async throws -> (changed: [String], saves: Int) {
        if let folder = savesFolder(game, modded: modded) {
            _ = try SaveBackups.backUp(saves: folder, into: Store.backupsFolder(game.id), reason: .beforeEdit, modded: modded)
            backupRevision += 1
        }
        let changesFile = Self.changesFile(game)
        defer { try? FileManager.default.removeItem(at: changesFile) }
        try SaveTool.writeChanges(changes, to: changesFile)
        let report = try await runSaveTool(game, modded: modded) { SaveTool.setArguments(slots: saves.map(\.slot), changes: changesFile, output: $0) }
        let slots = saves.count == 1 ? "save \(saves[0].slot)" : "\(report.saves ?? 0) of \(saves.count) saves"
        log.post(.info, "Changed \(report.changed?.joined(separator: ", ") ?? "nothing") in \(game.title)'s \(slots)", source: "Saves")
        return (report.changed ?? [], report.saves ?? (report.changed?.isEmpty == false ? 1 : 0))
    }

    /// One file of changes per write: two writes never share one.
    static func changesFile(_ game: Game) -> URL {
        Store.gameFolder(game.id).appending(path: "save-changes-\(UUID().uuidString.prefix(8)).json")
    }

    /// Pins a variable to the top of the Saves window for this game, or unpins it.
    func togglePin(_ name: String, in id: Game.ID) {
        update(id) { game in
            if let index = game.pinnedVariables.firstIndex(of: name) { game.pinnedVariables.remove(at: index) } else { game.pinnedVariables.append(name) }
        }
    }
}

/// Persistent data (S-040): the values every save shares, such as unlocked galleries and endings seen.
extension AppModel {
    func readPersistent(of game: Game, modded: Bool) async throws -> PersistentInfo {
        let report = try await runSaveTool(game, modded: modded) { SaveTool.persistentDumpArguments(output: $0) }
        return PersistentInfo(variables: report.variables ?? [], images: report.images ?? 0,
                              labels: report.labels ?? 0, seenLabels: report.seenLabels ?? 0, lists: report.lists ?? [])
    }

    /// Adds every name the game's own code unlocks (scenes, galleries, characters) to its unlock lists.
    /// Returns how many names were added.
    func fillUnlockLists(of game: Game, modded: Bool) async throws -> Int {
        backUpBeforeEditing(game, modded: modded)
        let report = try await runSaveTool(game, modded: modded) { SaveTool.fillListsArguments(output: $0) }
        log.post(.info, "Added \(report.unlocked ?? 0) names to \(game.title)'s unlock lists", source: "Saves")
        return report.unlocked ?? 0
    }

    /// Marks every scene (label) as seen, which unlocks Ren'Py replays. Returns how many were new.
    func unlockReplays(of game: Game, modded: Bool) async throws -> Int {
        backUpBeforeEditing(game, modded: modded)
        let report = try await runSaveTool(game, modded: modded) { SaveTool.unlockReplaysArguments(output: $0) }
        log.post(.info, "Marked \(report.unlocked ?? 0) scenes of \(game.title) as seen", source: "Saves")
        return report.unlocked ?? 0
    }

    func writePersistent(_ changes: [String: Any], of game: Game, modded: Bool) async throws -> [String] {
        backUpBeforeEditing(game, modded: modded)
        let changesFile = Self.changesFile(game)
        defer { try? FileManager.default.removeItem(at: changesFile) }
        try SaveTool.writeChanges(changes, to: changesFile)
        let report = try await runSaveTool(game, modded: modded) { SaveTool.persistentSetArguments(changes: changesFile, output: $0) }
        log.post(.info, "Changed \(report.changed?.joined(separator: ", ") ?? "nothing") in \(game.title)'s persistent data", source: "Saves")
        return report.changed ?? []
    }

    /// Marks every image the game defines as seen, which unlocks them in Ren'Py's gallery. Returns how many were new.
    func unlockImages(of game: Game, modded: Bool) async throws -> Int {
        backUpBeforeEditing(game, modded: modded)
        let report = try await runSaveTool(game, modded: modded) { SaveTool.unlockImagesArguments(output: $0) }
        log.post(.info, "Marked \(report.unlocked ?? 0) images of \(game.title) as seen", source: "Saves")
        return report.unlocked ?? 0
    }

    private func backUpBeforeEditing(_ game: Game, modded: Bool) {
        guard let folder = savesFolder(game, modded: modded), FileManager.default.fileExists(atPath: folder.path) else { return }
        _ = try? SaveBackups.backUp(saves: folder, into: Store.backupsFolder(game.id), reason: .beforeEdit, modded: modded)
        backupRevision += 1
    }
}

/// What the persistent page shows: the values, the images and scenes the game defines, and its own unlock lists.
struct PersistentInfo {
    var variables: [SaveVariable]
    var images: Int
    var labels: Int
    var seenLabels: Int
    var lists: [UnlockList] = []
}

struct SaveToolError: LocalizedError {
    var message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

struct SavesWindow: View {
    @Environment(AppModel.self) private var model
    let ref: SavesRef
    @State private var modded = false
    @State private var saves: [SaveFile] = []
    /// A save's path, or persistentTag for the persistent data.
    @State private var selection: String?
    static let persistentTag = "persistent"
    @State private var confirmTrash: SaveFile?
    /// Read in reload, not in the body.
    @State private var hasModded = false
    /// The latest reload; an older one that ends later is dropped.
    @State private var reloads = 0

    var body: some View {
        if let game = model.game(ref.game) {
            NavigationSplitView {
                List(selection: $selection) {
                    if game.saveDirectory != nil {
                        Section {
                            PersistentRow().tag(Self.persistentTag)
                        }
                    }
                    Section("Saves") {
                        if saves.isEmpty && game.saveDirectory != nil {
                            Text("Saves made in the game show up here.").foregroundStyle(.secondary)
                        }
                        ForEach(saves) { save in
                            SaveRow(save: save)
                                .tag(save.id)
                                .contextMenu {
                                    Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([save.url]) }
                                    Button("Move to Trash…") { confirmTrash = save }
                                }
                        }
                    }
                }
                .overlay {
                    if game.saveDirectory == nil {
                        ContentUnavailableView("No Saves", systemImage: "tray",
                                               description: Text("Play the game once so RenChan learns where it saves."))
                    }
                }
                .navigationSplitViewColumnWidth(min: 240, ideal: 280)
            } detail: {
                if let save = saves.first(where: { $0.id == selection }) {
                    SaveDetail(game: game, save: save, allSaves: saves, modded: modded) { reload(game) }
                        .id(save.id)
                } else if selection == Self.persistentTag {
                    SaveDetail(game: game, save: nil, allSaves: saves, modded: modded) { reload(game) }
                        .id("\(Self.persistentTag)-\(modded)")
                } else {
                    ContentUnavailableView("Choose a Save", systemImage: "square.stack")
                }
            }
            .navigationTitle(String(localized: "Saves of \(game.title)"))
            .toolbar {
                if hasModded || modded {
                    Picker("Saves", selection: $modded) {
                        Text("Saves").tag(false)
                        Text("Modded Saves").tag(true)
                    }
                    .pickerStyle(.segmented)
                    .help("The game's own saves, or the ones made with mods on")
                }
                Button("Reload", systemImage: "arrow.clockwise") { reload(game) }
                    .help("Read the saves folder again")
            }
            .onAppear {
                modded = ref.modded
                if ref.persistent == true { selection = Self.persistentTag }
                reload(game)
            }
            .onChange(of: modded) { reload(game) }
            .confirmationDialog(String(localized: "Move \(confirmTrash?.place ?? "") to the Trash?"), isPresented: Binding(get: { confirmTrash != nil }, set: { if !$0 { confirmTrash = nil } })) {
                Button("Move to Trash", role: .destructive) {
                    if let save = confirmTrash { model.trashSave(save, of: game, modded: modded); reload(game) }
                }
            } message: {
                Text("You can put it back from the Trash.")
            }
        } else {
            ContentUnavailableView("This game is no longer in the library", systemImage: "questionmark.square.dashed")
        }
    }

    /// Reads every save off the main thread: a folder can hold hundreds.
    private func reload(_ game: Game) {
        reloads += 1
        let token = reloads
        let folder = model.savesFolder(game, modded: modded)
        hasModded = model.hasModdedSaves(game)
        Task {
            let list = await Task.detached(priority: .userInitiated) { folder.map(SaveList.list) ?? [] }.value
            guard token == reloads else { return }
            saves = list
            if selection == Self.persistentTag && game.saveDirectory != nil { return }
            if selection == nil || !saves.contains(where: { $0.id == selection }) { selection = saves.first?.id }
        }
    }
}

/// The first row: the persistent data every save shares (S-040).
private struct PersistentRow: View {
    var body: some View {
        HStack(spacing: Space.md) {
            Image(systemName: "rectangle.stack.badge.person.crop")
                .font(.title3)
                .foregroundStyle(Palette.accent)
                .frame(width: 64, height: 36)
                .background(Color.secondary.opacity(0.15), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text("Persistent Data").lineLimit(1)
                Text("Gallery, endings and more, shared by every save").font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
        }
        .padding(.vertical, 2)
    }
}

private struct SaveRow: View {
    let save: SaveFile

    var body: some View {
        HStack(spacing: Space.md) {
            AsyncPicture(screenshot, contentMode: .fill, maxPixels: 128)
                .frame(width: 64, height: 36)
            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(save.name.isEmpty ? save.place : save.name).lineLimit(1)
                Text(save.name.isEmpty ? save.date.formatted(date: .abbreviated, time: .shortened)
                                       : "\(save.place) · \(save.date.formatted(date: .abbreviated, time: .shortened))")
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
        }
        .padding(.vertical, 2)
    }

    /// The screenshot inside the save, read when the row shows; a save written again is a new picture.
    private var screenshot: PictureSource {
        let save = save
        return .data(id: "\(save.id)@\(save.date.timeIntervalSince1970)") {
            guard let data = save.screenshot() else { throw CocoaError(.fileReadCorruptFile) }
            return data
        }
    }
}
