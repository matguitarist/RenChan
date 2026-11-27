import Foundation
import ImageIO

/// What a game says about itself, with no network: its name and its main menu picture, from its files,
/// its Mac app's Info.plist, or its compiled scripts inside its archives.
public enum GameItself {
    /// config.name, from options.rpy, the Mac app's Info.plist (Ren'Py's Mac builds write it there),
    /// or the compiled scripts (loose or in an archive). Nil when the game doesn't say.
    public static func name(base: URL) -> String? {
        if let options = GameLocator.optionsText(base), let name = GameLocator.define("config.name", in: options) { return name }
        if let name = bundleName(base: base) { return name }
        return compiledName(base: base)
    }

    /// A Mac build's base is Game.app/Contents/Resources/autorun; its Info.plist is two folders up.
    static func bundleName(base: URL) -> String? {
        guard base.lastPathComponent == "autorun" else { return nil }
        let plist = base.deletingLastPathComponent().deletingLastPathComponent().appending(path: "Info.plist")
        guard let data = try? Data(contentsOf: plist),
              let info = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else { return nil }
        for key in ["CFBundleDisplayName", "CFBundleName"] {
            if let name = (info[key] as? String)?.trimmingCharacters(in: .whitespaces), !name.isEmpty, name.lowercased() != "renpy" { return name }
        }
        return nil
    }

    /// config.name in options.rpyc, loose or inside an archive, else in any compiled script at the top of game/.
    static func compiledName(base: URL) -> String? {
        let game = base.appending(path: "game", directoryHint: .isDirectory)
        if let data = try? Data(contentsOf: game.appending(path: "options.rpyc")), let name = configName(inCompiled: data) { return name }
        let archives = RPAArchive.all(base: base)
        for archive in archives {
            if let data = archive.read("options.rpyc"), let name = configName(inCompiled: data) { return name }
        }
        // Some games set it elsewhere, such as in a config.rpyc.
        for archive in archives {
            for name in archive.index.keys.sorted() where name.hasSuffix(".rpyc") && !name.contains("/") {
                if let data = archive.read(name), let found = configName(inCompiled: data) { return found }
            }
        }
        return nil
    }

    /// A compiled script (.rpyc) holds its statements as a compressed pickle: `define config.name = _("Title")`
    /// keeps "store.config", "name" and the expression's text side by side, and a python block keeps its source.
    public static func configName(inCompiled data: Data) -> String? {
        guard let script = scriptBytes(data) else { return nil }
        let text = String(data: script, encoding: .isoLatin1) ?? ""
        let patterns = [
            #"config\.name\s*=\s*(?:_\(\s*)?["']([^"'\n]{1,100})["']"#,
            #"store\.config[\x00-\x20\x80-\xff]{1,6}name[\x00-\x20\x80-\xff][\s\S]{0,40}?\(?["']([^"'\n]{1,100})["']"#,
        ]
        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern),
                  let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
                  let range = Range(match.range(at: 1), in: text) else { continue }
            // The text was read one byte per character; its bytes are UTF-8.
            let bytes = text[range].unicodeScalars.map { UInt8(truncatingIfNeeded: $0.value) }
            let name = String(decoding: bytes, as: UTF8.self).trimmingCharacters(in: .whitespaces)
            if !name.isEmpty { return name }
        }
        return nil
    }

    /// The pickled statements of a .rpyc: "RENPY RPC2" then (slot, start, length) records, slot 1 being the
    /// script; older files are the zlib data alone.
    static func scriptBytes(_ data: Data) -> Data? {
        let bytes = [UInt8](data)
        let magic = Array("RENPY RPC2".utf8)
        guard bytes.starts(with: magic) else { return Zlib.inflate(data) }
        func word(_ at: Int) -> Int? {
            guard at + 4 <= bytes.count else { return nil }
            return Int(bytes[at]) | Int(bytes[at + 1]) << 8 | Int(bytes[at + 2]) << 16 | Int(bytes[at + 3]) << 24
        }
        var at = magic.count
        while let slot = word(at), let start = word(at + 4), let length = word(at + 8), slot != 0 {
            if slot == 1, start + length <= bytes.count { return Zlib.inflate(Data(bytes[start..<start + length])) }
            at += 12
        }
        return nil
    }

    /// The main menu picture inside an archive, for games that ship no loose one: (bytes, its name).
    /// Many games keep the template's flat gui/main_menu.png and draw their menu from another picture, so
    /// a flat one (it packs to under 150 KB at 1080p) is passed over for a bigger menu or title picture.
    public static func archivedCover(base: URL) -> (data: Data, name: String)? {
        var found: [(archive: RPAArchive, name: String, size: UInt64, rank: Int)] = []
        for archive in RPAArchive.all(base: base) {
            for (name, entries) in archive.index {
                guard let rank = coverRank(name) else { continue }
                let size = entries.reduce(0) { $0 + $1.length }
                guard size > 150_000, size < 30 << 20 else { continue }
                found.append((archive, name, size, rank))
            }
        }
        found.sort { ($0.rank, $1.size) < ($1.rank, $0.size) }
        for item in found.prefix(12) {
            if let data = item.archive.read(item.name), hasDetail(data) { return (data, item.name) }
        }
        return nil
    }

    /// The best picture of the game it ships: a loose gui/main_menu with detail, else one from its
    /// archives, else nil (the library then shows a loose main_menu or window icon as before).
    public static func coverPicture(base: URL) -> Data? {
        if let loose = GameLocator.cover(base: base), loose.lastPathComponent.hasPrefix("main_menu"),
           let data = try? Data(contentsOf: loose), hasDetail(data) { return data }
        return archivedCover(base: base)?.data
    }

    /// False for a flat fill or a soft gradient (menu backgrounds a game paints over): the picture, shrunk to
    /// 48 px, has little change from one pixel to the next.
    public static func hasDetail(_ data: Data) -> Bool {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 48,
              ] as CFDictionary) else { return false }
        let width = image.width, height = image.height
        guard width > 4, height > 4 else { return false }
        var pixels = [UInt8](repeating: 0, count: width * height)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8,
                                          bytesPerRow: width, space: CGColorSpaceCreateDeviceGray(),
                                          bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard drawn else { return false }
        var total = 0, count = 0
        for y in 0..<height - 1 {
            for x in 0..<width - 1 {
                let p = Int(pixels[y * width + x])
                total += abs(p - Int(pixels[y * width + x + 1])) + abs(p - Int(pixels[(y + 1) * width + x]))
                count += 2
            }
        }
        return Double(total) / Double(count) > 6
    }

    /// How good a file name is as a cover, lower is better; nil for one that isn't a picture of the menu.
    static func coverRank(_ name: String) -> Int? {
        let lower = name.lowercased()
        guard ["png", "jpg", "jpeg", "webp"].contains((lower as NSString).pathExtension) else { return nil }
        let file = ((lower as NSString).lastPathComponent as NSString).deletingPathExtension
        if ["hover", "idle", "button", "insensitive", "selected", "overlay", "phone", "frame", "textbox", "slider", "bar_", "scrollbar"]
            .contains(where: lower.contains) { return nil }
        if lower.hasPrefix("gui/"), file == "main_menu" { return 0 }
        if file.contains("main_menu") || file.contains("mainmenu") { return 1 }
        let words = Set(file.split(whereSeparator: { !$0.isLetter }).map(String.init))
        if !words.isDisjoint(with: ["cover", "title", "keyart", "menubg", "bgmenu"]) || file.contains("key_art") || file.contains("menu_bg") { return 2 }
        if lower.hasPrefix("gui/"), file == "game_menu" { return 3 }
        return nil
    }
}

/// Tidies a title made from a folder or file name: "echoes of allure 10.0.3" → "Echoes of Allure",
/// "CityDevilRestart 0.4.0" → "City Devil Restart". A name the game gives itself isn't touched.
public enum GameTitle {
    public static func tidy(_ raw: String) -> String {
        var words = raw.replacingOccurrences(of: "_", with: " ").replacingOccurrences(of: "-", with: " ")
            .replacingOccurrences(of: #"\[[^\]]*\]|\([^)]*\)"#, with: " ", options: .regularExpression)
            .split(separator: " ").map(String.init)
        // Versions and platform words at the end: 0.4.0, v1.2, 0.12.5a, Ch3, pc, mac.
        let drop = try! NSRegularExpression(pattern: #"^(v?\d+(\.\d+)+[a-z]?|v\d+[a-z]?|\d+[a-z]|(ch|ep|chapter|episode)\.?\d+|pc|mac|win|linux|android|final|public|release)$"#,
                                            options: .caseInsensitive)
        while let last = words.last, words.count > 1,
              drop.firstMatch(in: last, range: NSRange(last.startIndex..., in: last)) != nil {
            words.removeLast()
        }
        words = words.flatMap(splitJoined)
        let text = words.joined(separator: " ")
        // All lowercase: capitalize like a title, small words lowercase inside.
        guard text == text.lowercased() else { return text }
        let small: Set<String> = ["a", "an", "and", "as", "at", "but", "by", "for", "in", "of", "on", "or", "the", "to", "with"]
        return words.enumerated().map { i, word in
            i > 0 && small.contains(word) ? word : word.prefix(1).uppercased() + word.dropFirst()
        }.joined(separator: " ")
    }

    /// "CityDevilRestart" → City Devil Restart; "DESIRIUM", "iPhone" and "McKay" stay.
    static func splitJoined(_ word: String) -> [String] {
        let chars = Array(word)
        let uppers = chars.filter(\.isUppercase).count
        guard chars.count >= 6, uppers >= 2, uppers < chars.count - 1, chars.first?.isUppercase == true else { return [word] }
        var parts: [String] = []
        var current = ""
        for (i, c) in chars.enumerated() {
            if c.isUppercase, i > 0, chars[i - 1].isLowercase, current.count >= 2 {
                parts.append(current)
                current = ""
            }
            current.append(c)
        }
        parts.append(current)
        return parts.count > 1 && parts.allSatisfy({ $0.count >= 2 }) ? parts : [word]
    }
}
