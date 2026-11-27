import Foundation

/// A mod a game's F95zone thread links to, such as a walkthrough mod (S-047). RenChan only offers it: the
/// download sites behind the links need a browser, so the person downloads it there and drops it on Mods.
public struct ThreadMod: Codable, Hashable, Sendable, Identifiable {
    public var id: String { url }
    public var name: String
    public var url: String

    public init(name: String, url: String) {
        self.name = name
        self.url = url
    }

    /// Where the link goes, such as "mega.nz", or "F95zone" for a mod's own thread. F95zone masks download
    /// links as f95zone.to/masked/<host>/…, so the host after "masked" is the one shown.
    public var host: String {
        guard let link = URL(string: url), let host = link.host()?.lowercased() else { return url }
        let parts = link.pathComponents.filter { $0 != "/" }
        if host.hasSuffix("f95zone.to") {
            if parts.first == "masked", parts.count > 1 { return parts[1] }
            return "F95zone"
        }
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }
}

/// The thread RenChan last read for mods, and what it found.
public struct ThreadModsCheck: Codable, Hashable, Sendable {
    public var page: String
    public var mods: [ThreadMod]
    public var checked: Date
    /// F95zone showed its login page instead of the thread.
    public var loginWall: Bool

    public init(page: String, mods: [ThreadMod], checked: Date = .now, loginWall: Bool = false) {
        self.page = page
        self.mods = mods
        self.checked = checked
        self.loginWall = loginWall
    }
}

extension F95Thread {
    /// The walkthrough mods a thread's first post links to: links on a line that names a walkthrough mod
    /// ("Walkthrough Mod: MEGA - PIXELDRAIN", "Universal Walkthrough Mod by X"), or on the lines under such a
    /// heading or spoiler. A walkthrough alone (a PDF guide) and other mods aren't offered.
    public static func walkthroughMods(inPost post: String) -> [ThreadMod] {
        var html = post.replacingOccurrences(of: #"<br\s*/?>"#, with: "\n", options: [.regularExpression, .caseInsensitive])
        html = html.replacingOccurrences(of: #"</(p|div|li|h\d)>|<span class="bbCodeSpoiler-button-title">"#, with: "\n$0", options: [.regularExpression, .caseInsensitive])
        html = html.replacingOccurrences(of: #"</span>"#, with: "</span>\n", options: [.regularExpression, .caseInsensitive])
        var found: [ThreadMod] = []
        var heading: String?
        for line in html.components(separatedBy: "\n") {
            let text = HTMLText.plain(line)
            let links = HTMLText.links(in: line).filter { isModLink($0.url) }
            if text.isEmpty && links.isEmpty { continue }
            let named = namesWalkthroughMod(text)
            if links.isEmpty {
                // A heading such as "Walkthrough Mod:" covers the links under it, until another line of text.
                heading = named ? label(text) : nil
                continue
            }
            guard named || heading != nil else { continue }
            let lineLabel = named ? label(text.components(separatedBy: ":").first ?? text) : heading!
            for link in links where !found.contains(where: { $0.url == link.url }) {
                let name = isGeneric(link.text) || !namesWalkthroughMod(link.text) && named ? lineLabel : link.text
                found.append(ThreadMod(name: name, url: link.url))
            }
        }
        return found
    }

    static func namesWalkthroughMod(_ text: String) -> Bool {
        let lower = text.lowercased()
        let walkthrough = lower.contains("walkthrough") || lower.contains("walk-through") || lower.contains("walkthru")
        return walkthrough && lower.range(of: #"\bmods?\b"#, options: .regularExpression) != nil
    }

    /// "Walkthrough Mod by X:" → "Walkthrough Mod by X".
    static func label(_ text: String) -> String {
        let trimmed = text.trimmingCharacters(in: CharacterSet(charactersIn: " :-–—•\n\t"))
        return String(trimmed.prefix(80))
    }

    /// Download-site names and words that say nothing about the mod.
    static func isGeneric(_ text: String) -> Bool {
        let lower = text.lowercased().trimmingCharacters(in: .whitespaces)
        let words = ["mega", "pixeldrain", "gofile", "mediafire", "workupload", "anonfiles", "google drive", "gdrive", "drive",
                     "download", "link", "here", "mirror", "win", "pc", "mac", "android", "zip", "buzzheavier", "catbox", "f95zone"]
        return lower.isEmpty || words.contains(lower) || lower.hasPrefix("http")
    }

    /// Links to files or other threads, not to members, tags, pictures or the forum itself.
    static func isModLink(_ url: String) -> Bool {
        guard let link = URL(string: url), let scheme = link.scheme, scheme.hasPrefix("http"), let host = link.host()?.lowercased() else { return false }
        if host.hasSuffix("f95zone.to") {
            let path = link.path.lowercased()
            return path.hasPrefix("/masked/") || path.hasPrefix("/threads/")
        }
        return !host.hasPrefix("attachments.")
    }
}

extension HTMLText {
    /// Each <a href> in the HTML, with its text.
    static func links(in html: String) -> [(url: String, text: String)] {
        guard let regex = try? NSRegularExpression(pattern: #"<a\s[^>]*href="([^"]+)"[^>]*>([\s\S]*?)</a>"#, options: .caseInsensitive) else { return [] }
        return regex.matches(in: html, range: NSRange(html.startIndex..., in: html)).compactMap { match in
            guard let url = Range(match.range(at: 1), in: html), let text = Range(match.range(at: 2), in: html) else { return nil }
            return (entities(String(html[url])), plain(String(html[text])))
        }
    }
}
