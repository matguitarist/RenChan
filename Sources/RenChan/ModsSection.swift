import RenChanKit
import SwiftUI
import UniformTypeIdentifiers

/// The inspector's Mods section (S-017 to S-021).
struct ModsSection: View {
    @Environment(AppModel.self) private var model
    let game: Game
    @State private var naming = false
    @State private var newName = ""

    var body: some View {
        Section("Mods") {
            if game.mods.isEmpty {
                Text("Drop a mod's zip, folder or .rpy file here, such as a walkthrough. Mods go in RenChan's copy, never in the game.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            ForEach(game.mods) { use in
                if let mod = model.mod(use.mod) {
                    row(mod, use)
                }
            }
            .onMove { model.moveMods(in: game.id, from: $0, to: $1) }
            ForEach(model.modConflicts(game), id: \.self) { conflict in
                Label(conflict.message, systemImage: "exclamationmark.triangle")
                    .font(.caption).foregroundStyle(.orange)
            }
            if game.hasModsOn {
                Text(game.backedUpBeforeMods ? "Modded play keeps its own saves; yours were backed up before the first modded launch."
                                             : "Modded play keeps its own saves; yours are backed up before the first modded launch.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            if let thread = game.f95Thread { ThreadModsRows(game: game, thread: thread) }
            HStack {
                Button("Add Mod…") { model.addModWithPanel(to: game.id) }
                    .help("Add a mod or walkthrough to this game: a zip, a folder, or .rpy, .rpyc or .rpa files")
                Button("New Mod…") { newName = ""; naming = true }
                    .help("Make your own mod for this game from RenChan's template and open it in your editor")
                let others = model.otherMods(game)
                if !others.isEmpty {
                    Menu("Add from Library") {
                        ForEach(others) { mod in Button(mod.name) { model.attachMod(mod.id, to: game.id) } }
                    }
                    .fixedSize()
                    .help("Add a mod you already added to another game, such as Universal Ren'Py Mod")
                }
            }
        }
        .dropDestination(for: URL.self) { urls, _ in
            Task { for url in urls { await model.addMod(url, to: game.id) } }
            return !urls.isEmpty
        }
        .alert("New Mod", isPresented: $naming) {
            TextField("Name", text: $newName)
            Button("Create") { model.createMod(named: newName, for: game.id) }
                .disabled(newName.trimmingCharacters(in: .whitespaces).isEmpty)
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("RenChan makes a mod with a starter script that uses its mod API, turns it on for this game, and opens it in your editor. Changes go in at each launch.")
        }
    }

    private func row(_ mod: Mod, _ use: ModUse) -> some View {
        let index = game.mods.firstIndex(of: use) ?? 0
        return Toggle(isOn: Binding(get: { use.enabled }, set: { model.setMod(mod.id, enabled: $0, in: game.id) })) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: mod.name)
                Text(model.modDetails(mod)).font(.caption).foregroundStyle(.secondary)
            }
        }
        .contextMenu {
            Button("Move Up") { model.moveMod(mod.id, by: -1, in: game.id) }.disabled(index == 0)
            Button("Move Down") { model.moveMod(mod.id, by: 1, in: game.id) }.disabled(index == game.mods.count - 1)
            Button("Show in Finder") { model.showModInFinder(mod.id) }
            Divider()
            Button("Remove from This Game") { model.removeMod(mod.id, from: game.id) }
        }
    }
}

/// Walkthrough mods the game's linked F95zone thread offers (S-047). The download sites need a browser, so each
/// opens there; the person drops the download on Mods.
struct ThreadModsRows: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow
    let game: Game
    let thread: URL

    var body: some View {
        let check = game.threadMods?.page == thread.absoluteString ? game.threadMods : nil
        let checking = model.checkingThreadMods.contains(game.id)
        ForEach(check?.mods ?? []) { mod in
            LabeledContent {
                Button("Open") { model.openThreadLink(mod.url) }
                    .help("Open the download page in your browser. Then drop the mod here.")
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: mod.name)
                    Text("From the F95zone thread · \(mod.host)").font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        if let check, !check.mods.isEmpty {
            Text("Download a walkthrough mod in your browser, then drop it here.")
                .font(.caption).foregroundStyle(.secondary)
        }
        if check?.loginWall == true {
            Group {
                if model.f95Account == nil {
                    Text("The F95zone thread needs a login. Sign in to F95zone so RenChan can read its mods, or open the thread and drop a walkthrough mod you download here.")
                } else {
                    Text("F95zone no longer accepts your sign-in. Sign in again so RenChan can read the thread’s mods.")
                }
            }
            .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        } else if let check, check.mods.isEmpty {
            Text("The F95zone thread names no walkthrough mod.").font(.caption).foregroundStyle(.secondary)
        }
        HStack(spacing: Space.sm) {
            if check?.loginWall == true {
                Button(model.f95Account == nil ? "Sign In to F95zone…" : "Sign In Again…") { openWindow(id: F95SignInWindow.id) }
                Button("Open Thread") { model.openThreadLink(thread.absoluteString) }
            }
            Button(check == nil ? "Look for Walkthrough Mods" : "Look Again") { Task { await model.checkThreadMods(game.id) } }
                .disabled(checking)
                .help("Read the game’s F95zone thread for walkthrough mods. RenChan reads only this thread and never searches the site.")
            if checking { ProgressView().controlSize(.small) }
        }
        .task(id: thread) { model.checkThreadModsIfNew(game.id) }
    }
}
