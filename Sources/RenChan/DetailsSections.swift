import AppKit
import AppShellUpdates
import RenChanKit
import SwiftUI

/// The inspector's Details section: what VNDB, itch.io, Steam or F95zone says about the game, or a way to find it (S-010, S-043).
struct VNDBSection: View {
    @Environment(AppModel.self) private var model
    let game: Game
    @State private var expanded = false

    var body: some View {
        Section("Details") {
            if let info = game.vndb {
                if let developer = info.developer {
                    LabeledContent("Developer", value: developer)
                }
                if let released = info.released {
                    LabeledContent("Released") {
                        if let date = info.releaseDate {
                            Text(date, format: .dateTime.day().month(.wide).year())
                        } else {
                            Text(verbatim: released)
                        }
                    }
                }
                if let text = info.description, !text.isEmpty {
                    VStack(alignment: .leading, spacing: Space.xs) {
                        Text(verbatim: text)
                            .lineLimit(expanded ? nil : 4)
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                        Button(expanded ? "Less" : "More") { expanded.toggle() }
                            .buttonStyle(.link)
                    }
                }
                HStack {
                    Link("Open on VNDB", destination: info.pageURL)
                    Spacer()
                    Menu("More Actions", systemImage: "ellipsis") {
                        Button("Refresh from VNDB") { model.refreshFromVNDB(game.id) }
                        Button("Find Details…") { model.findOnVNDB(game.id) }
                        Divider()
                        Button("Unlink from VNDB") { model.unlinkVNDB(game.id) }
                    }
                    .labelStyle(.iconOnly)
                    .menuIndicator(.hidden)
                    .fixedSize()
                    .help("Refresh or unlink the VNDB details")
                }
            } else if let info = game.info {
                OtherDetails(game: game, info: info, expanded: $expanded)
            } else {
                VStack(alignment: .leading, spacing: Space.sm) {
                    Text("Get the cover, developer and description from VNDB, itch.io, Steam or an F95zone thread you link.")
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Button("Find Details…") { model.findOnVNDB(game.id) }
                        .help("Search VNDB, itch.io or Steam for this game, or paste a link (Shift-Command-D)")
                }
            }
        }
        .onChange(of: game.id) { expanded = false }
    }
}

/// Details from itch.io, Steam or an F95zone thread, for a game VNDB doesn't know (S-043).
private struct OtherDetails: View {
    @Environment(AppModel.self) private var model
    let game: Game
    let info: GameInfo
    @Binding var expanded: Bool

    var body: some View {
        if let developer = info.developer {
            LabeledContent("Developer") {
                Button(developer) { model.filter = LibraryFilter(developer: developer) }
                    .buttonStyle(.link)
                    .help("Show only games by \(developer)")
            }
        }
        if let released = info.released {
            LabeledContent("Released", value: released)
        }
        if !info.tags.isEmpty {
            LabeledContent("Tags") {
                Text(verbatim: info.tags.joined(separator: ", "))
                    .multilineTextAlignment(.trailing)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        if let text = info.description, !text.isEmpty {
            VStack(alignment: .leading, spacing: Space.xs) {
                Text(verbatim: text)
                    .lineLimit(expanded ? nil : 4)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                Button(expanded ? "Less" : "More") { expanded.toggle() }
                    .buttonStyle(.link)
            }
        }
        HStack {
            if let url = info.pageURL {
                Link(String(localized: "Open on \(info.source.name)"), destination: url)
            }
            Spacer()
            Menu("More Actions", systemImage: "ellipsis") {
                Button("Refresh from \(info.source.name)") { model.refreshDetails(game.id) }
                Button("Find Details…") { model.findOnVNDB(game.id) }
                Divider()
                Button("Remove These Details") { model.removeDetails(game.id) }
            }
            .labelStyle(.iconOnly)
            .menuIndicator(.hidden)
            .fixedSize()
            .help("Refresh or remove the details")
        }
        .id("details")
    }
}

/// Find Details (S-010, S-043): search VNDB, itch.io or Steam by title, pick a result, Use This Game;
/// or paste a link to the game's itch.io page, Steam page or F95zone thread.
struct VNDBSearchSheet: View {
    @Environment(AppModel.self) private var model
    let initial: VNDBSearch
    private var search: VNDBSearch { model.vndbSearch ?? initial }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.lg) {
            Text("Find Details").font(.title3.weight(.semibold))
            Picker("Search", selection: Binding(get: { search.source }, set: { model.searchIn($0) })) {
                ForEach(DetailsSource.allCases) { Text(verbatim: $0.name).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            TextField("Title", text: Binding(get: { search.query }, set: { model.vndbSearch?.query = $0 }))
                .textFieldStyle(.roundedBorder)
                .onSubmit { model.runOtherSearch() }
            if let error = search.error {
                Label(error, systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            results
                .frame(height: 280)
            HStack(spacing: Space.sm) {
                TextField("Or paste a link to its itch.io, Steam or F95zone page", text: Binding(get: { search.link }, set: { model.vndbSearch?.link = $0 }))
                    .textFieldStyle(.roundedBorder)
                    .onSubmit { model.useLink() }
                Button("Use Link") { model.useLink() }
                    .disabled(search.link.trimmingCharacters(in: .whitespaces).isEmpty || search.linking)
            }
            HStack {
                if search.linking {
                    ProgressView().controlSize(.small)
                    Text("Reading the page…").font(.caption).foregroundStyle(.secondary)
                } else {
                    Text(verbatim: search.source == .vndb ? "vndb.org" : search.source == .itch ? "itch.io" : "store.steampowered.com")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Button("Cancel", role: .cancel) { model.vndbSearch = nil }
                    .keyboardShortcut(.cancelAction)
                Button("Use This Game") { use() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(!hasPick || search.linking)
            }
        }
        .padding(Space.xl)
        .frame(width: 560)
        .noInitialFocus()
    }

    private var pick: VNDBInfo? { search.results.first { $0.id == search.selection } }
    private var otherPick: GameInfo? { search.others.first { $0.page == search.otherSelection } }
    private var hasPick: Bool { search.source == .vndb ? pick != nil : otherPick != nil }

    private func use() {
        if search.source == .vndb { if let pick { model.useVNDB(pick) } } else if let otherPick { model.useOther(otherPick) }
    }

    private var isEmpty: Bool { search.source == .vndb ? search.results.isEmpty : search.others.isEmpty }

    @ViewBuilder
    private var results: some View {
        if search.searching && isEmpty {
            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if search.searched && isEmpty && search.error == nil {
            if search.source == .vndb {
                ContentUnavailableView {
                    Label("No Match on VNDB", systemImage: "magnifyingglass")
                } description: {
                    Text("Search itch.io or Steam, or paste a link to the game's page below.")
                } actions: {
                    Button("Search itch.io") { model.searchIn(.itch) }
                    Button("Search Steam") { model.searchIn(.steam) }
                }
            } else {
                ContentUnavailableView("No Results", systemImage: "magnifyingglass",
                                       description: Text("No games on \(search.source.name) match “\(search.query)”. Try another title, or paste a link below."))
            }
        } else if search.source == .vndb {
            List(search.results, selection: Binding(get: { search.selection }, set: { model.vndbSearch?.selection = $0 })) { info in
                VNDBRow(info: info).tag(info.id)
            }
            .listStyle(.bordered)
            .alternatingRowBackgrounds()
            .contextMenu(forSelectionType: VNDBInfo.ID.self) { _ in } primaryAction: { ids in
                if let id = ids.first, let info = search.results.first(where: { $0.id == id }) { model.useVNDB(info) }
            }
        } else {
            List(search.others, id: \.page, selection: Binding(get: { search.otherSelection }, set: { model.vndbSearch?.otherSelection = $0 })) { info in
                InfoRow(info: info).tag(info.page)
            }
            .listStyle(.bordered)
            .alternatingRowBackgrounds()
            .contextMenu(forSelectionType: String.self) { _ in } primaryAction: { pages in
                if let page = pages.first, let info = search.others.first(where: { $0.page == page }) { model.useOther(info) }
            }
        }
    }
}

private struct InfoRow: View {
    let info: GameInfo

    var body: some View {
        HStack(spacing: Space.md) {
            AsyncImage(url: info.imageURL.flatMap(URL.init(string:))) { image in
                image.resizable().scaledToFill()
            } placeholder: {
                Rectangle().fill(.quaternary)
            }
            .frame(width: 56, height: 40)
            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: info.title).font(.headline).lineLimit(1)
                Text(verbatim: ([info.developer] + info.tags.prefix(2).map(Optional.some)).compactMap { $0 }.joined(separator: " · "))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }
}

private struct VNDBRow: View {
    let info: VNDBInfo

    var body: some View {
        HStack(spacing: Space.md) {
            AsyncImage(url: info.imageURL.flatMap(URL.init(string:))) { image in
                image.resizable().scaledToFill()
            } placeholder: {
                Rectangle().fill(.quaternary)
            }
            .frame(width: 40, height: 56)
            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: info.title).font(.headline).lineLimit(1)
                if let original = info.originalTitle {
                    Text(verbatim: original).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                Text(verbatim: [info.developer, info.released.map { String($0.prefix(4)) }].compactMap { $0 }.joined(separator: " · "))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }
}
