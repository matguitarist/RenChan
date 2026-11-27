import Foundation
import SteamKit

/// Details about a game from a page other than VNDB: its itch.io page, its Steam store page, or an
/// F95zone thread the person linked. VNDB stays first; this fills in games VNDB doesn't know.
public struct GameInfo: Codable, Hashable, Sendable {
    public enum Source: String, Codable, Sendable, CaseIterable {
        case itch, steam, f95zone

        public var name: String {
            switch self {
            case .itch: "itch.io"
            case .steam: "Steam"
            case .f95zone: "F95zone"
            }
        }
    }

    public var source: Source
    public var page: String
    public var title: String
    public var developer: String?
    /// As the page writes it: "16 Jul, 2026", "2024-05-01".
    public var released: String?
    /// Plain text.
    public var description: String?
    public var imageURL: String?
    public var tags: [String]
    public var screenshots: [String]
    /// The newest version the page names (F95zone's title), when it names one.
    public var version: String?
    /// Walkthrough mods an F95zone thread links to (S-047).
    public var mods: [ThreadMod] = []

    public init(source: Source, page: String, title: String, developer: String? = nil, released: String? = nil,
                description: String? = nil, imageURL: String? = nil, tags: [String] = [], screenshots: [String] = [],
                version: String? = nil) {
        self.source = source
        self.page = page
        self.title = title
        self.developer = developer
        self.released = released
        self.description = description
        self.imageURL = imageURL
        self.tags = tags
        self.screenshots = screenshots
        self.version = version
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        source = try c.decode(Source.self, forKey: .source)
        page = try c.decode(String.self, forKey: .page)
        title = try c.decode(String.self, forKey: .title)
        developer = try c.decodeIfPresent(String.self, forKey: .developer)
        released = try c.decodeIfPresent(String.self, forKey: .released)
        description = try c.decodeIfPresent(String.self, forKey: .description)
        imageURL = try c.decodeIfPresent(String.self, forKey: .imageURL)
        tags = try c.decodeIfPresent([String].self, forKey: .tags) ?? []
        screenshots = try c.decodeIfPresent([String].self, forKey: .screenshots) ?? []
        version = try c.decodeIfPresent(String.self, forKey: .version)
        mods = try c.decodeIfPresent([ThreadMod].self, forKey: .mods) ?? []
    }

    public var pageURL: URL? { URL(string: page) }

    /// True when the page's title is the game's: the same words, ignoring versions and punctuation.
    public func plausible(for gameTitle: String) -> Bool { TitleMatch.plausible(gameTitle, [title]) }
}

/// What changed in a version, from the itch.io devlog or the F95zone thread's changelog.
public struct Changelog: Codable, Hashable, Sendable {
    public var version: String?
    public var text: String
    /// The devlog post or thread it came from.
    public var page: String?

    public init(version: String?, text: String, page: String?) {
        self.version = version
        self.text = text
        self.page = page
    }
}

/// Whether two titles name the same game: one's words hold the other's, versions aside.
public enum TitleMatch {
    public static func plausible(_ gameTitle: String, _ candidates: [String]) -> Bool {
        let game = words(gameTitle)
        guard !game.isEmpty else { return false }
        return candidates.map(words).filter { !$0.isEmpty }.contains { game.contains($0) || $0.contains(game) }
    }

    /// Strict, for links RenChan makes on its own: the same words, versions and punctuation aside.
    public static func same(_ gameTitle: String, _ candidates: [String]) -> Bool {
        let game = words(gameTitle)
        return !game.isEmpty && candidates.contains { words($0) == game }
    }

    static func words(_ text: String) -> String {
        text.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber })
            .filter { word in !word.allSatisfy(\.isNumber) && !(word.first == "v" && word.dropFirst().allSatisfy(\.isNumber) && word.count > 1) }
            .joined()
    }
}

/// HTML as plain text: paragraphs and line breaks kept, list items bulleted, tags gone, entities read.
public enum HTMLText {
    public static func plain(_ html: String) -> String {
        var out = html
        out = out.replacingOccurrences(of: #"<(script|style)[\s\S]*?</\1>"#, with: "", options: [.regularExpression, .caseInsensitive])
        out = out.replacingOccurrences(of: #"<br\s*/?>"#, with: "\n", options: [.regularExpression, .caseInsensitive])
        out = out.replacingOccurrences(of: #"<li[^>]*>"#, with: "\n• ", options: [.regularExpression, .caseInsensitive])
        out = out.replacingOccurrences(of: #"</(p|div|h\d|ul|ol|blockquote)>"#, with: "\n\n", options: [.regularExpression, .caseInsensitive])
        out = out.replacingOccurrences(of: #"<[^>]+>"#, with: "", options: .regularExpression)
        out = entities(out)
        out = out.replacingOccurrences(of: #"[ \t\x{00A0}]+"#, with: " ", options: .regularExpression)
        out = out.replacingOccurrences(of: #" *\n *"#, with: "\n", options: .regularExpression)
        out = out.replacingOccurrences(of: #"\n{3,}"#, with: "\n\n", options: .regularExpression)
        return out.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public static func entities(_ text: String) -> String {
        guard text.contains("&") else { return text }
        var out = ""
        var rest = Substring(text)
        let named = ["amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'", "nbsp": "\u{00A0}", "hellip": "…",
                     "mdash": "—", "ndash": "–", "rsquo": "’", "lsquo": "‘", "rdquo": "”", "ldquo": "“"]
        while let amp = rest.firstIndex(of: "&") {
            out += rest[..<amp]
            let after = rest[rest.index(after: amp)...]
            if let semi = after.prefix(10).firstIndex(of: ";") {
                let name = String(after[..<semi])
                var value: String?
                if name.hasPrefix("#x") || name.hasPrefix("#X") { value = UInt32(name.dropFirst(2), radix: 16).flatMap(Unicode.Scalar.init).map(String.init) }
                else if name.hasPrefix("#") { value = UInt32(name.dropFirst()).flatMap(Unicode.Scalar.init).map(String.init) }
                else { value = named[name] }
                if let value {
                    out += value
                    rest = after[after.index(after: semi)...]
                    continue
                }
            }
            out += "&"
            rest = after
        }
        return out + rest
    }

    static func first(_ pattern: String, in text: String, options: NSRegularExpression.Options = [.caseInsensitive]) -> String? {
        all(pattern, in: text, options: options).first
    }

    static func all(_ pattern: String, in text: String, options: NSRegularExpression.Options = [.caseInsensitive]) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: options) else { return [] }
        return regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { Range($0.range(at: 1), in: text).map { String(text[$0]) } }
    }

    static func meta(_ property: String, in html: String) -> String? {
        let p = NSRegularExpression.escapedPattern(for: property)
        return (first(#"<meta[^>]+(?:property|name)="\#(p)"[^>]+content="([^"]*)""#, in: html)
            ?? first(#"<meta[^>]+content="([^"]*)"[^>]+(?:property|name)="\#(p)""#, in: html)).map(entities)
    }
}

// MARK: - itch.io

public enum ItchPage {
    /// One devlog post's link and title, newest first.
    public struct Post: Hashable, Sendable {
        public var url: String
        public var title: String
    }

    /// A game page: title, author, tags and genre, description, cover and screenshots.
    public static func parse(_ html: String, page: URL) -> GameInfo? {
        let twitter = HTMLText.meta("twitter:title", in: html)
        guard let title = HTMLText.first(#"<h1[^>]*class="game_title"[^>]*>([^<]+)<"#, in: html).map(HTMLText.entities)
                ?? twitter.map({ $0.components(separatedBy: " by ").dropLast().joined(separator: " by ") }).flatMap({ $0.isEmpty ? nil : $0 })
                ?? HTMLText.meta("og:title", in: html) else { return nil }
        var developer = row("Author", in: html).first
        if developer == nil, let twitter, let by = twitter.range(of: " by ", options: .backwards) { developer = String(twitter[by.upperBound...]) }
        var tags = row("Genre", in: html)
        for tag in row("Tags", in: html) where !tags.contains(where: { $0.caseInsensitiveCompare(tag) == .orderedSame }) { tags.append(tag) }
        var description: String?
        if let start = html.range(of: #"<div class="formatted_description[^"]*"[^>]*>"#, options: .regularExpression) {
            let rest = html[start.upperBound...]
            let end = rest.range(of: #"<div class="(more_information_toggle|info_panel_wrapper|game_info_panel)"#, options: .regularExpression)?.lowerBound
                ?? rest.index(rest.startIndex, offsetBy: min(20_000, rest.count))
            description = HTMLText.plain(String(rest[..<end])).nilIfEmpty
        }
        var screenshots: [String] = []
        if let list = html.range(of: #"<div class="screenshot_list">"#) {
            let rest = String(html[list.upperBound...].prefix(20_000))
            let block = rest.components(separatedBy: "</div>").first ?? rest
            screenshots = HTMLText.all(#"<a[^>]+href="(https://img\.itch\.zone/[^"]+)""#, in: block).map(HTMLText.entities)
        }
        return GameInfo(source: .itch, page: canonical(page).absoluteString, title: title.trimmingCharacters(in: .whitespaces),
                        developer: developer, description: description, imageURL: HTMLText.meta("og:image", in: html),
                        tags: tags, screenshots: screenshots)
    }

    /// The page without a trailing slash, query or devlog part: https://dev.itch.io/game.
    public static func canonical(_ url: URL) -> URL {
        var parts = URLComponents(url: url, resolvingAgainstBaseURL: false) ?? URLComponents()
        parts.scheme = "https"
        parts.query = nil
        parts.fragment = nil
        let path = url.pathComponents.filter { $0 != "/" }
        parts.path = path.first.map { "/" + $0 } ?? ""
        return parts.url ?? url
    }

    /// The links' words in one row of the "More information" table.
    static func row(_ name: String, in html: String) -> [String] {
        guard let cell = HTMLText.first(#"<tr><td>\#(name)</td><td>([\s\S]*?)</td></tr>"#, in: html) else { return [] }
        return HTMLText.all(#"<a[^>]*>([^<]+)</a>"#, in: cell).map { HTMLText.entities($0).trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    /// itch.io's search page: one result per game cell.
    public static func searchResults(_ html: String) -> [GameInfo] {
        html.components(separatedBy: #"class="game_cell "#).dropFirst().compactMap { cell -> GameInfo? in
            guard let link = HTMLText.first(#"<a href="([^"]+)" class="title game_link""#, in: cell),
                  let url = URL(string: HTMLText.entities(link)),
                  let title = HTMLText.first(#"class="title game_link"[^>]*>([^<]+)<"#, in: cell) else { return nil }
            return GameInfo(source: .itch, page: canonical(url).absoluteString, title: HTMLText.entities(title),
                            developer: HTMLText.first(#"<div class="game_author"><a[^>]*>([^<]+)<"#, in: cell).map(HTMLText.entities),
                            description: HTMLText.first(#"class="game_text"[^>]*>([^<]+)<"#, in: cell).map(HTMLText.entities),
                            imageURL: HTMLText.first(#"data-lazy_src="([^"]+)""#, in: cell),
                            tags: HTMLText.first(#"<div class="game_genre">([^<]+)<"#, in: cell).map { [HTMLText.entities($0)] } ?? [])
        }
    }

    public static func searchURL(_ term: String) -> URL {
        var parts = URLComponents(string: "https://itch.io/search")!
        parts.queryItems = [URLQueryItem(name: "q", value: term)]
        return parts.url!
    }

    /// The devlog posts linked from a game page, newest first.
    public static func devlog(_ html: String, page: URL) -> [Post] {
        let base = NSRegularExpression.escapedPattern(for: canonical(page).absoluteString)
        var seen = Set<String>()
        return HTMLText.all(#"(<a[^>]+href="\#(base)/devlog/\d+/[^"]+"[^>]*>[^<]+)<"#, in: html).compactMap { tag in
            guard let url = HTMLText.first(#"href="([^"]+)""#, in: tag), let title = tag.split(separator: ">").last,
                  seen.insert(url).inserted else { return nil }
            return Post(url: url, title: HTMLText.entities(String(title)).trimmingCharacters(in: .whitespaces))
        }
    }

    /// A devlog post's text.
    public static func postBody(_ html: String) -> String? {
        guard let start = html.range(of: #"<section class="[^"]*post_body[^"]*"[^>]*>"#, options: .regularExpression) else { return nil }
        let rest = html[start.upperBound...]
        let end = rest.range(of: "</section>")?.lowerBound ?? rest.endIndex
        return HTMLText.plain(String(rest[..<end])).nilIfEmpty
    }

    /// The post about a version: one whose title names it ("0.14 Public Release"), else the newest.
    public static func post(for version: String?, in posts: [Post]) -> Post? {
        if let version {
            let match = posts.first { post in
                VersionOrder.find(in: post.title).map { VersionOrder.compare($0, version) == .orderedSame } ?? false
            }
            if let match { return match }
        }
        return posts.first
    }
}

// MARK: - Steam

public enum SteamSearch {
    public static func url(_ term: String) -> URL {
        var parts = URLComponents(string: "https://store.steampowered.com/api/storesearch/")!
        parts.queryItems = [URLQueryItem(name: "term", value: term), URLQueryItem(name: "l", value: "english"), URLQueryItem(name: "cc", value: "US")]
        return parts.url!
    }

    /// The store search's games: their pages, names and small pictures.
    public static func results(_ data: Data) -> [GameInfo] {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let items = root["items"] as? [[String: Any]] else { return [] }
        return items.compactMap { item in
            guard item["type"] as? String ?? "app" == "app", let id = item["id"] as? Int, let name = item["name"] as? String else { return nil }
            return GameInfo(source: .steam, page: page(appID: String(id)), title: name, imageURL: item["tiny_image"] as? String)
        }
    }

    public static func page(appID: String) -> String { "https://store.steampowered.com/app/\(appID)/" }

    /// "https://store.steampowered.com/app/597900/Eternum_EX/" → "597900".
    public static func appID(_ url: URL) -> String? {
        guard let host = url.host()?.lowercased(), host.hasSuffix("steampowered.com") || host.hasSuffix("steamcommunity.com") else { return nil }
        let comps = url.pathComponents
        guard let i = comps.firstIndex(of: "app"), i + 1 < comps.count, Int(comps[i + 1]) != nil else { return nil }
        return comps[i + 1]
    }

    /// The store's details as a GameInfo, with its portrait cover when Steam has one.
    public static func info(appID: String, details: SteamStore.Details, assets: SteamStore.Assets?) -> GameInfo {
        GameInfo(source: .steam, page: page(appID: appID), title: details.name ?? "",
                 developer: details.developers.first, released: details.releaseText,
                 description: details.shortDescription.map(HTMLText.plain),
                 imageURL: (assets?.cover ?? details.headerImage)?.absoluteString,
                 tags: details.genres, screenshots: details.screenshots.map(\.absoluteString))
    }
}

// MARK: - F95zone

/// A thread the person linked. RenChan never searches F95zone; it reads only the page it was given.
public enum F95Thread {
    /// Title, developer and version from the title ("Name [v0.9] [Developer] | F95zone"), the first post's
    /// picture, overview and release date, the thread's tags, and the changelog spoiler.
    public static func parse(_ html: String, page: URL) -> (info: GameInfo, changelog: String?)? {
        guard let raw = HTMLText.first(#"<title[^>]*>([^<]+)</title>"#, in: html).map(HTMLText.entities),
              !raw.lowercased().hasPrefix("log in") else { return nil }
        let head = raw.components(separatedBy: " | ").first ?? raw
        let brackets = HTMLText.all(#"\[([^\]]+)\]"#, in: head).map { $0.trimmingCharacters(in: .whitespaces) }
        var name = head.components(separatedBy: " [").first ?? head
        // Some titles keep the prefixes the thread list shows: "VN - Ren'Py - Name".
        for prefix in ["VN - ", "Ren'Py - ", "Completed - ", "Onhold - ", "Abandoned - "] where name.hasPrefix(prefix) { name.removeFirst(prefix.count) }
        name = name.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return nil }
        let version = brackets.first { $0.first.map { $0.isNumber || $0 == "v" || $0 == "V" } ?? false && $0.contains(where: \.isNumber) }
            .map { $0.hasPrefix("v") || $0.hasPrefix("V") ? String($0.dropFirst()).trimmingCharacters(in: .whitespaces) : $0 }
        let developer = brackets.last.flatMap { $0 == version || brackets.count < 2 && version != nil ? nil : $0 }

        let post = firstPost(html)
        let postText = post.map(HTMLText.plain) ?? ""
        var image = post.flatMap { HTMLText.first(#"<img[^>]+(?:data-src|src)="(https://attachments\.f95zone\.to/[^"]+)""#, in: $0) }
        if image == nil, let og = HTMLText.meta("og:image", in: html), !og.contains("/assets/") { image = og }
        let tags = HTMLText.all(#"<a[^>]+class="tagItem"[^>]*>([^<]+)<"#, in: html).map { HTMLText.entities($0).trimmingCharacters(in: .whitespacesAndNewlines) }
        var info = GameInfo(source: .f95zone, page: page.absoluteString, title: name,
                            developer: developer ?? field("Developer", in: postText),
                            released: field("Release Date", in: postText),
                            description: overview(postText), imageURL: image, tags: tags, version: version)
        info.mods = post.map(walkthroughMods(inPost:)) ?? []
        return (info, post.flatMap(changelog))
    }

    /// The first message's body.
    static func firstPost(_ html: String) -> String? {
        guard let start = html.range(of: #"<div class="bbWrapper">"#) else { return nil }
        let rest = html[start.upperBound...]
        let end = rest.range(of: #"<div class="js-selectToQuote|<aside class="message-signature|</article>"#, options: .regularExpression)?.lowerBound ?? rest.endIndex
        return String(rest[..<end])
    }

    /// "Release Date: 2024-05-01" in the first post.
    static func field(_ name: String, in text: String) -> String? {
        HTMLText.first(#"(?m)^\s*\#(name)\s*:\s*(.+)$"#, in: text)?.trimmingCharacters(in: .whitespaces).nilIfEmpty
    }

    /// The text after "Overview:" up to the first "Thread Updated:"-like field.
    static func overview(_ text: String) -> String? {
        guard let start = text.range(of: #"Overview\s*:?"#, options: [.regularExpression, .caseInsensitive]) else { return nil }
        let rest = text[start.upperBound...]
        let end = rest.range(of: #"(?m)^\s*(Thread Updated|Release Date|Developer|Censored|Version|OS|Language|Genre|Prequel|Sequel|Installation|Changelog)\s*:"#,
                             options: .regularExpression)?.lowerBound ?? rest.endIndex
        return String(rest[..<end]).trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
    }

    /// The text of the spoiler titled "Changelog".
    static func changelog(_ post: String) -> String? {
        guard let title = post.range(of: #"<span class="bbCodeSpoiler-button-title">\s*Change ?log"#, options: [.regularExpression, .caseInsensitive]) else { return nil }
        let rest = post[title.upperBound...]
        guard let content = rest.range(of: #"<div class="bbCodeBlock-content">"#) else { return nil }
        // The spoiler's content ends where the next spoiler starts, or at the end of the post.
        let body = rest[content.upperBound...]
        let end = body.range(of: #"<div class="bbCodeSpoiler"#)?.lowerBound ?? body.endIndex
        return HTMLText.plain(String(body[..<end])).nilIfEmpty
    }
}

// MARK: - Fetching

/// Reads the pages: itch.io, the Steam store, and an F95zone thread the person linked.
public enum GameSources {
    public enum Failure: Error, Equatable { case status(Int), loginWall, nothingFound, notAPage }

    /// The page a link names, read for its details: an itch.io game, a Steam store page, an F95zone thread.
    public static func info(for link: URL, userAgent: String, session: URLSession = .shared) async throws -> (info: GameInfo, changelog: String?) {
        if let appID = SteamSearch.appID(link) { return (try await steam(appID: appID, userAgent: userAgent, session: session), nil) }
        switch UpdateWatch.site(of: link) {
        case .itch:
            let page = ItchPage.canonical(link)
            let html = try await text(page, userAgent: userAgent, session: session)
            guard let info = ItchPage.parse(html, page: page) else { throw Failure.nothingFound }
            return (info, nil)
        case .f95zone:
            guard let thread = UpdateWatch.validate(link.absoluteString) else { throw Failure.notAPage }
            let html = try await text(thread, userAgent: userAgent, session: session)
            guard let found = F95Thread.parse(html, page: thread) else { throw Failure.nothingFound }
            return found
        case .other:
            throw Failure.notAPage
        }
    }

    public static func searchItch(_ term: String, userAgent: String, session: URLSession = .shared) async throws -> [GameInfo] {
        ItchPage.searchResults(try await text(ItchPage.searchURL(term), userAgent: userAgent, session: session))
    }

    public static func searchSteam(_ term: String, userAgent: String, session: URLSession = .shared) async throws -> [GameInfo] {
        SteamSearch.results(try await data(SteamSearch.url(term), userAgent: userAgent, session: session))
    }

    public static func steam(appID: String, userAgent: String, session: URLSession = .shared) async throws -> GameInfo {
        let detailsData = try await data(SteamStore.detailsURL(appID: appID), userAgent: userAgent, session: session)
        guard let details = SteamStore.details(from: detailsData, appID: appID) else { throw Failure.nothingFound }
        let assets = (try? await data(SteamStore.assetsURL(appID: appID), userAgent: userAgent, session: session)).map(SteamStore.assets(from:))
        return SteamSearch.info(appID: appID, details: details, assets: assets)
    }

    /// The devlog post about a version on an itch.io page, as a changelog.
    public static func itchChangelog(page: URL, version: String?, userAgent: String, session: URLSession = .shared) async throws -> Changelog? {
        let html = try await text(ItchPage.canonical(page), userAgent: userAgent, session: session)
        guard let post = ItchPage.post(for: version, in: ItchPage.devlog(html, page: page)), let url = URL(string: post.url) else { return nil }
        let body = ItchPage.postBody(try await text(url, userAgent: userAgent, session: session))
        return body.map { Changelog(version: version ?? VersionOrder.find(in: post.title), text: post.title + "\n\n" + $0, page: post.url) }
    }

    public static func text(_ url: URL, userAgent: String, session: URLSession) async throws -> String {
        let html = String(decoding: try await data(url, userAgent: userAgent, session: session), as: UTF8.self)
        if html.range(of: #"<title[^>]*>\s*Log in"#, options: [.regularExpression, .caseInsensitive]) != nil { throw Failure.loginWall }
        return html
    }

    static func data(_ url: URL, userAgent: String, session: URLSession) async throws -> Data {
        var request = URLRequest(url: url, timeoutInterval: 20)
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        let (data, response) = try await F95Account.session(for: url, default: session).data(for: request)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            // F95zone answers 403 with its login page.
            if http.statusCode == 403, String(decoding: data.prefix(20_000), as: UTF8.self).contains("<title>Log in") { throw Failure.loginWall }
            throw Failure.status(http.statusCode)
        }
        return data
    }
}

extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}
