import Foundation
import PictureKitUI
import RenChanKit

/// Where the Find Details sheet looks (S-043). F95zone is never searched: only a thread the person links.
enum DetailsSource: String, CaseIterable, Identifiable {
    case vndb, itch, steam
    var id: String { rawValue }
    var name: String {
        switch self {
        case .vndb: "VNDB"
        case .itch: "itch.io"
        case .steam: "Steam"
        }
    }
}

/// Details from the game itself, itch.io, Steam and linked F95zone threads (S-043).
extension AppModel {
    static var userAgent: String {
        let app = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
        return "RenChan/\(app) (macOS; +https://github.com/matguitarist/RenChan)"
    }

    // MARK: Tidy and look up

    /// Once per game: its own name for a title RenChan made from its folder, its own picture for a cover,
    /// then details from its watched page, VNDB, itch.io or Steam when one matches its title exactly.
    func lookUpNewDetails(online: Bool = !Store.isOverridden) {
        guard lookupTask == nil, games.contains(where: { $0.infoChecked == nil }) else { return }
        lookupTask = Task {
            // Games added meanwhile join the queue.
            var first = true
            while !Task.isCancelled, let id = games.first(where: { $0.infoChecked == nil })?.id {
                await tidy(id)
                if online {
                    if !first { try? await Task.sleep(for: .seconds(2)) }
                    await lookUp(id)
                }
                update(id) { $0.infoChecked = .now }
                first = false
            }
            lookupTask = nil
        }
    }

    /// The title and cover from the game's files, read off the main thread.
    func tidy(_ id: Game.ID) async {
        guard let game = game(id) else { return }
        let base = game.baseURL, source = game.sourceURL
        let oldTitle = GameLocator.folderTitle(base: base, source: source)
        let wantsCover = !game.customCover && game.vndb == nil && game.info?.imageURL == nil && Covers.find(base: Store.coverBase(id)) == nil
        let found = await Task.detached(priority: .utility) { () -> (title: String, cover: Data?) in
            (GameLocator.title(base: base, source: source), wantsCover ? GameItself.coverPicture(base: base) : nil)
        }.value
        // The title is read again: the person may have renamed the game while its files were read.
        if let current = self.game(id)?.title, current == oldTitle, found.title != current {
            log.post(.info, "Renamed “\(current)” to “\(found.title)”, the game's own name", source: "Library")
            update(id) { $0.title = found.title }
        }
        if let cover = found.cover {
            let coverBase = Store.coverBase(id)
            let stored = await Task.detached(priority: .utility) { (try? Covers.store(cover, at: coverBase)) != nil }.value
            if stored { coverChanged(id) }
        }
    }

    /// Details for a game with none: its watched page first, then an exact title match on VNDB, itch.io, Steam.
    func lookUp(_ id: Game.ID) async {
        guard let game = game(id), game.vndb == nil, game.info == nil else { return }
        if let page = game.watch?.url, game.watch?.site != .other,
           let found = try? await GameSources.info(for: page, userAgent: Self.userAgent) {
            apply(found.info, changelog: found.changelog, to: id)
            return
        }
        let title = game.title
        if let match = try? await VNDB.search(title).first(where: { TitleMatch.same(title, [$0.title, $0.originalTitle].compactMap { $0 }) }) {
            link(id, to: match)
            return
        }
        if let match = try? await GameSources.searchItch(title, userAgent: Self.userAgent).first(where: { TitleMatch.same(title, [$0.title]) }),
           let page = match.pageURL, let found = try? await GameSources.info(for: page, userAgent: Self.userAgent) {
            apply(found.info, changelog: nil, to: id)
            return
        }
        if let match = try? await GameSources.searchSteam(title, userAgent: Self.userAgent).first(where: { TitleMatch.same(title, [$0.title]) }),
           let page = match.pageURL, let found = try? await GameSources.info(for: page, userAgent: Self.userAgent) {
            apply(found.info, changelog: nil, to: id)
            return
        }
        log.post(.info, "No details found for \(title) on VNDB, itch.io or Steam", source: "Details")
    }

    /// Keeps a page's details and, unless the person chose a cover or VNDB gives one, its picture.
    func apply(_ info: GameInfo, changelog: String?, to id: Game.ID) {
        update(id) { game in
            game.info = info
            // S-047: the walkthrough mods a thread links to come with its details.
            if info.source == .f95zone { game.threadMods = ThreadModsCheck(page: info.page, mods: info.mods) }
            if let changelog, info.source == .f95zone, game.watch?.page == info.page {
                game.watch?.changelog = Changelog(version: info.version, text: changelog, page: info.page)
            }
        }
        log.post(.info, "Linked \(game(id)?.title ?? "") to \(info.source.name) (\(info.title))", source: "Details")
        guard let game = game(id), !game.customCover, game.vndb == nil, let url = info.imageURL.flatMap(URL.init(string:)) else { return }
        Task {
            do {
                try await VNDB.downloadCover(url, to: Store.coverBase(id))
                coverChanged(id)
            } catch {
                log.post(.warning, "Couldn't download the cover for \(info.title): \(error.localizedDescription)", source: "Details")
            }
        }
    }

    func refreshDetails(_ id: Game.ID) {
        guard let page = game(id)?.info?.pageURL else { return }
        Task {
            do {
                let found = try await GameSources.info(for: page, userAgent: Self.userAgent)
                apply(found.info, changelog: found.changelog, to: id)
            } catch {
                log.post(.warning, "Couldn't refresh \(page.absoluteString): \(error)", source: "Details")
                notice = Self.detailsMessage(error)
            }
        }
    }

    func removeDetails(_ id: Game.ID) {
        let custom = game(id)?.customCover ?? false
        update(id) { $0.info = nil }
        if !custom { Covers.remove(base: Store.coverBase(id)) }
        coverChanged(id)
        Task { await tidy(id) }
    }

    // MARK: The Find Details sheet

    func runOtherSearch() {
        guard let search = vndbSearch, search.source != .vndb else { return runVNDBSearch() }
        let query = search.query.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return }
        let source = search.source
        vndbSearch?.searching = true
        vndbSearch?.error = nil
        Task {
            do {
                let found = source == .itch ? try await GameSources.searchItch(query, userAgent: Self.userAgent)
                                            : try await GameSources.searchSteam(query, userAgent: Self.userAgent)
                guard vndbSearch?.query.trimmingCharacters(in: .whitespaces) == query, vndbSearch?.source == source else { return }
                vndbSearch?.others = Array(found.prefix(30))
                vndbSearch?.otherSelection = found.first?.page
            } catch {
                log.post(.warning, "\(source.name) search for “\(query)” failed: \(error.localizedDescription)", source: "Details")
                vndbSearch?.others = []
                vndbSearch?.error = String(localized: "\(source.name) can't be reached. Check your connection and try again.")
            }
            vndbSearch?.searching = false
            vndbSearch?.searched = true
        }
    }

    /// Changes where the sheet looks and searches there.
    func searchIn(_ source: DetailsSource) {
        guard vndbSearch?.source != source else { return }
        vndbSearch?.source = source
        vndbSearch?.results = []
        vndbSearch?.others = []
        vndbSearch?.searched = false
        vndbSearch?.error = nil
        source == .vndb ? runVNDBSearch() : runOtherSearch()
    }

    /// "Use This Game" on an itch.io or Steam result: reads its whole page first.
    func useOther(_ info: GameInfo) {
        guard let id = vndbSearch?.game, let page = info.pageURL else { return }
        vndbSearch?.linking = true
        Task {
            do {
                let found = try await GameSources.info(for: page, userAgent: Self.userAgent)
                vndbSearch = nil
                apply(found.info, changelog: found.changelog, to: id)
            } catch {
                vndbSearch?.linking = false
                vndbSearch?.error = Self.detailsMessage(error)
            }
        }
    }

    /// A pasted itch.io, Steam or F95zone link. An F95zone thread is read only because the person linked it.
    func useLink() {
        guard let search = vndbSearch else { return }
        var text = search.link.trimmingCharacters(in: .whitespacesAndNewlines)
        if !text.contains("://") { text = "https://" + text }
        guard let url = URL(string: text), url.host() != nil,
              SteamSearch.appID(url) != nil || UpdateWatch.site(of: url) != .other else {
            vndbSearch?.error = String(localized: "Paste a link to the game's itch.io page, Steam store page or F95zone thread.")
            return
        }
        useOther(GameInfo(source: .itch, page: url.absoluteString, title: ""))
    }

    static func detailsMessage(_ error: any Error) -> String {
        switch error {
        case GameSources.Failure.loginWall: String(localized: "The page needs a login. RenChan can't read it.")
        case GameSources.Failure.status(404): String(localized: "The page is gone.")
        case GameSources.Failure.status(let code): String(localized: "The site answered \(code).")
        case GameSources.Failure.nothingFound: String(localized: "RenChan found no game on this page.")
        case GameSources.Failure.notAPage: String(localized: "Paste a link to the game's itch.io page, Steam store page or F95zone thread.")
        default: String(localized: "The page can't be reached. Check your connection and try again.")
        }
    }

    // MARK: Changelog

    /// After a check finds a version: what changed, from the itch.io devlog or the F95zone thread.
    func fetchChangelog(_ id: Game.ID) async {
        guard let watch = game(id)?.watch, let url = watch.url, let latest = watch.latest,
              watch.changelog?.version != latest || watch.changelog == nil else { return }
        do {
            switch watch.site {
            case .itch:
                if let log = try await GameSources.itchChangelog(page: url, version: latest, userAgent: Self.userAgent) {
                    update(id) { $0.watch?.changelog = Changelog(version: latest, text: log.text, page: log.page) }
                }
            case .f95zone:
                let found = try await GameSources.info(for: url, userAgent: Self.userAgent)
                if let text = found.changelog {
                    update(id) { $0.watch?.changelog = Changelog(version: latest, text: text, page: url.absoluteString) }
                }
            case .other:
                break
            }
        } catch {
            log.post(.warning, "Couldn't read what's new in \(url.absoluteString): \(error)", source: "Updates")
        }
    }
}
