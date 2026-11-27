import Foundation

/// A Ren'Py archive (.rpa, RPA-2.0 or RPA-3.0): the files it holds and where their bytes are, read
/// without Ren'Py. Its index is a zlib-compressed Python pickle of {name: [(offset, length[, prefix])]};
/// RPA-3.0 XORs offsets and lengths with the key in its first line.
public struct RPAArchive: Sendable {
    public struct Entry: Sendable, Equatable {
        public var offset: UInt64
        public var length: UInt64
        /// Bytes the index keeps itself, which come before the ones read from the file.
        public var prefix: Data
    }

    public let url: URL
    /// File names inside, such as "gui/main_menu.png", with their parts in order.
    public let index: [String: [Entry]]

    /// Nil for a file that isn't an archive RenChan can read.
    public init?(_ url: URL) {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        guard let head = try? handle.read(upToCount: 64),
              let line = String(data: head.prefix(while: { $0 != 0x0A }), encoding: .ascii) else { return nil }
        let parts = line.split(separator: " ")
        guard parts.count >= 2, parts[0] == "RPA-3.0" || parts[0] == "RPA-2.0", let offset = UInt64(parts[1], radix: 16) else { return nil }
        let key = parts[0] == "RPA-3.0" && parts.count >= 3 ? UInt64(parts[2], radix: 16) ?? 0 : 0
        guard (try? handle.seek(toOffset: offset)) != nil, let compressed = try? handle.readToEnd(),
              let raw = Zlib.inflate(compressed), let root = try? Pickle.load(raw), case .dict(let dict) = root else { return nil }
        var index: [String: [Entry]] = [:]
        for (name, value) in dict.pairs {
            guard let name = name.text, case .list(let list) = value else { continue }
            var entries: [Entry] = []
            for item in list.items {
                guard case .tuple(let fields) = item, fields.count >= 2, let o = fields[0].int, let l = fields[1].int else { continue }
                let prefix = fields.count > 2 ? fields[2].data ?? Data() : Data()
                entries.append(Entry(offset: UInt64(truncatingIfNeeded: o) ^ key, length: UInt64(truncatingIfNeeded: l) ^ key, prefix: prefix))
            }
            if !entries.isEmpty { index[name] = entries }
        }
        self.url = url
        self.index = index
    }

    /// The archives at the top of a game's game/ folder, in Ren'Py's order (by name).
    public static func all(base: URL) -> [RPAArchive] {
        let game = base.appending(path: "game", directoryHint: .isDirectory)
        let files = (try? FileManager.default.contentsOfDirectory(at: game, includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.pathExtension.lowercased() == "rpa" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
            .compactMap(RPAArchive.init)
    }

    /// One file's bytes; nil when it isn't in the archive or can't be read. Files over 64 MB aren't read.
    public func read(_ name: String) -> Data? {
        guard let entries = index[name], entries.reduce(0, { $0 + $1.length }) < 64 << 20,
              let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        var data = Data()
        for entry in entries {
            data.append(entry.prefix)
            guard (try? handle.seek(toOffset: entry.offset)) != nil, let part = try? handle.read(upToCount: Int(entry.length)),
                  part.count == Int(entry.length) else { return nil }
            data.append(part)
        }
        return data
    }
}

/// zlib (a two-byte header, raw DEFLATE, a four-byte checksum): Apple's .zlib reads the raw DEFLATE.
enum Zlib {
    static func inflate(_ data: Data) -> Data? {
        guard data.count > 6 else { return nil }
        return try? (Data(data.dropFirst(2)) as NSData).decompressed(using: .zlib) as Data
    }
}

/// Just enough of Python's pickle to read an archive index: dicts, lists, tuples, ints, strings and bytes,
/// from protocols 2 to 5. Anything else stops the read.
enum Pickle {
    final class ListBox { var items: [Value] = [] }
    final class DictBox { var pairs: [(Value, Value)] = [] }

    enum Value {
        case int(Int64), text(String), bytes(Data), list(ListBox), dict(DictBox), tuple([Value]), none, bool(Bool), mark

        var int: Int64? { if case .int(let v) = self { v } else { nil } }
        var text: String? {
            switch self {
            case .text(let s): s
            case .bytes(let d): String(data: d, encoding: .utf8) ?? String(data: d, encoding: .isoLatin1)
            default: nil
            }
        }
        /// A prefix: Python 3 bytes, or a Python 2 str read as Latin-1, as Ren'Py does.
        var data: Data? {
            switch self {
            case .bytes(let d): d
            case .text(let s): s.data(using: .isoLatin1)
            default: nil
            }
        }
    }

    struct Failure: Error {}

    static func load(_ data: Data) throws -> Value {
        let bytes = [UInt8](data)
        var at = 0
        var stack: [Value] = []
        var memo: [Int: Value] = [:]

        func take(_ n: Int) throws -> ArraySlice<UInt8> {
            guard n >= 0, at + n <= bytes.count else { throw Failure() }
            defer { at += n }
            return bytes[at..<at + n]
        }
        func uint(_ n: Int) throws -> Int {
            var v = 0
            for (i, b) in try take(n).enumerated() { v |= Int(b) << (8 * i) }
            return v
        }
        func pop() throws -> Value { guard let v = stack.popLast() else { throw Failure() }; return v }
        func popToMark() throws -> [Value] {
            guard let i = stack.lastIndex(where: { if case .mark = $0 { true } else { false } }) else { throw Failure() }
            let items = Array(stack[(i + 1)...])
            stack.removeSubrange(i...)
            return items
        }
        func text(_ n: Int) throws -> Value { .text(String(decoding: try take(n), as: UTF8.self)) }
        func long(_ n: Int) throws -> Value {
            let raw = try take(n)
            guard n <= 8 else { throw Failure() }
            var v: Int64 = 0
            for (i, b) in raw.enumerated() { v |= Int64(b) << (8 * Int64(i)) }
            if n > 0, n < 8, raw.last! & 0x80 != 0 { v -= Int64(1) << (8 * Int64(n)) }
            return .int(v)
        }

        while at < bytes.count {
            let op = bytes[at]
            at += 1
            switch op {
            case 0x80: at += 1                                  // PROTO
            case 0x95: at += 8                                  // FRAME
            case 0x2E: return try pop()                         // STOP
            case 0x28: stack.append(.mark)                      // MARK
            case 0x7D: stack.append(.dict(DictBox()))           // EMPTY_DICT
            case 0x5D: stack.append(.list(ListBox()))           // EMPTY_LIST
            case 0x29: stack.append(.tuple([]))                 // EMPTY_TUPLE
            case 0x4E: stack.append(.none)                      // NONE
            case 0x88: stack.append(.bool(true))
            case 0x89: stack.append(.bool(false))
            case 0x4B: stack.append(.int(Int64(try uint(1))))   // BININT1
            case 0x4D: stack.append(.int(Int64(try uint(2))))   // BININT2
            case 0x4A: stack.append(.int(Int64(Int32(truncatingIfNeeded: try uint(4)))))  // BININT
            case 0x8A: stack.append(try long(try uint(1)))      // LONG1
            case 0x8B: stack.append(try long(try uint(4)))      // LONG4
            case 0x58: stack.append(try text(try uint(4)))      // BINUNICODE
            case 0x8C: stack.append(try text(try uint(1)))      // SHORT_BINUNICODE
            case 0x8D: stack.append(try text(try uint(8)))      // BINUNICODE8
            case 0x55: stack.append(.bytes(Data(try take(try uint(1)))))  // SHORT_BINSTRING (Python 2)
            case 0x54: stack.append(.bytes(Data(try take(try uint(4)))))  // BINSTRING (Python 2)
            case 0x43: stack.append(.bytes(Data(try take(try uint(1)))))  // SHORT_BINBYTES
            case 0x42: stack.append(.bytes(Data(try take(try uint(4)))))  // BINBYTES
            case 0x8E: stack.append(.bytes(Data(try take(try uint(8)))))  // BINBYTES8
            case 0x74: stack.append(.tuple(try popToMark()))    // TUPLE
            case 0x85: stack.append(.tuple([try pop()]))        // TUPLE1
            case 0x86: let b = try pop(), a = try pop(); stack.append(.tuple([a, b]))
            case 0x87: let c = try pop(), b = try pop(), a = try pop(); stack.append(.tuple([a, b, c]))
            case 0x61:                                          // APPEND
                let v = try pop()
                guard case .list(let box) = stack.last else { throw Failure() }
                box.items.append(v)
            case 0x65:                                          // APPENDS
                let items = try popToMark()
                guard case .list(let box) = stack.last else { throw Failure() }
                box.items.append(contentsOf: items)
            case 0x73:                                          // SETITEM
                let v = try pop(), k = try pop()
                guard case .dict(let box) = stack.last else { throw Failure() }
                box.pairs.append((k, v))
            case 0x75:                                          // SETITEMS
                let items = try popToMark()
                guard items.count % 2 == 0, case .dict(let box) = stack.last else { throw Failure() }
                for i in stride(from: 0, to: items.count, by: 2) { box.pairs.append((items[i], items[i + 1])) }
            case 0x71: memo[try uint(1)] = stack.last           // BINPUT
            case 0x72: memo[try uint(4)] = stack.last           // LONG_BINPUT
            case 0x94: memo[memo.count] = stack.last            // MEMOIZE
            case 0x68: guard let v = memo[try uint(1)] else { throw Failure() }; stack.append(v)   // BINGET
            case 0x6A: guard let v = memo[try uint(4)] else { throw Failure() }; stack.append(v)   // LONG_BINGET
            default: throw Failure()
            }
        }
        throw Failure()
    }
}
