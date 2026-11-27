import Foundation

/// What a game's scripts say about it, read from its files with no Ren'Py: its loose .rpy and .rpyc files
/// and the compiled scripts in its archives. Translations (game/tl) are skipped.
public enum GameScripts {
    /// The name of the game's own walkthrough switch (S-044), such as Desirium's `default walkthrough = False`:
    /// an on/off value named like walkthrough, walkthrough_on or show_walkthrough_enabled. Nil when it has none.
    public static func walkthroughSwitch(base: URL) -> String? {
        var found: String?
        eachScript(base: base) { script in
            found = walkthroughSwitch(inScript: script)
            return found == nil
        }
        return found
    }

    /// The same names DevToolsLoader turns on while the game runs.
    static let switchName = #"(?:[A-Za-z0-9]+_)*(?:walk_?through|walkthru)(?:_(?:on|enabled|mode|active))?"#

    /// In a script's source, `default walkthrough = False` or `walkthrough_on = True` in a python block; in a compiled
    /// one, a Default statement's varname next to its False or True expression, or a python block's source.
    public static func walkthroughSwitch(inScript data: Data) -> String? {
        let text = String(data: data, encoding: .isoLatin1) ?? ""
        guard text.range(of: "walkth", options: .caseInsensitive) != nil else { return nil }
        let source = #"(?m)^[ \t]*(?:default[ \t]+|define[ \t]+)?(?:store\.|persistent\.)?("# + switchName + #")[ \t]*=[ \t]*(?:True|False)\b"#
        let compiled = #"varname[\s\S]{1,8}?[^A-Za-z0-9_]("# + switchName + #")[\s\S]{0,160}?PyExpr[\s\S]{1,12}?(?:(?:\x05|\x05\x00\x00\x00)False|(?:\x04|\x04\x00\x00\x00)True)"#
        let range = NSRange(text.startIndex..., in: text)
        if let regex = try? NSRegularExpression(pattern: source, options: .caseInsensitive),
           let match = regex.firstMatch(in: text, range: range), let name = Range(match.range(at: 1), in: text) {
            return String(text[name])
        }
        guard let regex = try? NSRegularExpression(pattern: compiled, options: .caseInsensitive) else { return nil }
        // A pickled name has its length just before it (one byte, or four in Ren'Py 7's form), since the opcode
        // after it can be a letter.
        let scalars = Array(text.unicodeScalars)
        for match in regex.matches(in: text, range: range) {
            let at = match.range(at: 1)
            guard at.location >= 4 else { continue }
            let before = (1...4).map { Int(scalars[at.location - $0].value) }
            if before[0] == at.length || (before[0] == 0 && before[1] == 0 && before[2] == 0 && before[3] == at.length),
               let name = Range(at, in: text) {
                return String(text[name])
            }
        }
        return nil
    }

    /// Each script's text: a loose .rpy (or its .rpyc when the source isn't shipped), then the archives' scripts,
    /// compiled ones unpacked, one at a time so large scripts aren't all held at once. `body` returns false to stop.
    static func eachScript(base: URL, _ body: (Data) -> Bool) {
        let game = base.appending(path: "game", directoryHint: .isDirectory)
        let files = FileManager.default
        if let walker = files.enumerator(at: game, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) {
            for case let url as URL in walker {
                if ["tl", "cache", "saves"].contains(url.lastPathComponent) { walker.skipDescendants(); continue }
                let ext = url.pathExtension
                guard ext == "rpy" || (ext == "rpyc" && !files.fileExists(atPath: url.deletingPathExtension().appendingPathExtension("rpy").path)),
                      let data = try? Data(contentsOf: url),
                      let script = ext == "rpyc" ? GameItself.scriptBytes(data) : data else { continue }
                if !body(script) { return }
            }
        }
        for archive in RPAArchive.all(base: base) {
            let names = archive.index.keys.filter { name in
                !name.hasPrefix("tl/") && (name.hasSuffix(".rpy") || (name.hasSuffix(".rpyc") && archive.index[String(name.dropLast())] == nil))
            }
            for name in names.sorted() {
                guard let data = archive.read(name), let script = name.hasSuffix(".rpyc") ? GameItself.scriptBytes(data) : data else { continue }
                if !body(script) { return }
            }
        }
    }
}
