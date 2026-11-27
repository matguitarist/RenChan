import Foundation
@testable import RenChanKit
import Testing

/// RenChan's own .rpy scripts hold Python in Swift strings, where no Python tool reads it. These tests compile
/// each python block with Python 3, as Ren'Py 8 would, so a slip fails here instead of in a game.
struct RenPyScriptTests {
    /// Each python block of an .rpy source (init … python:, python early:), dedented.
    static func pythonBlocks(_ rpy: String) -> [String] {
        let lines = rpy.components(separatedBy: "\n")
        var blocks: [String] = []
        var index = 0
        let header = try! NSRegularExpression(pattern: #"^(\s*)(init[^:]*\s)?python\b[^:]*:\s*$"#)
        while index < lines.count {
            let line = lines[index]
            guard let match = header.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)),
                  let indentRange = Range(match.range(at: 1), in: line) else { index += 1; continue }
            let indent = line[indentRange].count
            var body: [String] = []
            index += 1
            while index < lines.count {
                let next = lines[index]
                let width = next.prefix { $0 == " " }.count
                if !next.trimmingCharacters(in: .whitespaces).isEmpty && width <= indent { break }
                body.append(next)
                index += 1
            }
            let least = body.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }.map { $0.prefix { $0 == " " }.count }.min() ?? 0
            blocks.append(body.map { String($0.dropFirst(min(least, $0.prefix { $0 == " " }.count))) }.joined(separator: "\n"))
        }
        return blocks
    }

    /// Nil when the Python compiles, else Python's message.
    static func compileError(_ python: String) throws -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/python3")
        process.arguments = ["-I", "-c", "import sys; compile(sys.stdin.read(), 'renchan', 'exec')"]
        let input = Pipe(), output = Pipe()
        process.standardInput = input
        process.standardOutput = output
        process.standardError = output
        try process.run()
        input.fileHandleForWriting.write(Data(python.utf8))
        try input.fileHandleForWriting.close()
        let message = String(decoding: output.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        process.waitUntilExit()
        return process.terminationStatus == 0 ? nil : String(message.suffix(600))
    }

    static let scripts: [(String, String)] = [
        ("save tool", SaveTool.source),
        ("developer tools", DevToolsLoader.source(DevTools(console: true, fastSkip: true, walkthrough: true))),
        ("language", LanguageLoader.source("french")),
        ("mod API", ModAPI.source(stateFolder: URL(fileURLWithPath: "/tmp/renchan-state"))),
        ("filters", FilterLoader.source(tier: .layerTransforms, liveFile: URL(fileURLWithPath: "/tmp/live"), errorFile: URL(fileURLWithPath: "/tmp/error"))),
        ("filters on older Ren'Py", FilterLoader.source(tier: .camera, liveFile: URL(fileURLWithPath: "/tmp/live"), errorFile: URL(fileURLWithPath: "/tmp/error"))),
    ]

    @Test(.enabled(if: FileManager.default.isExecutableFile(atPath: "/usr/bin/python3")))
    func renChansOwnScriptsCompile() throws {
        for (name, source) in Self.scripts {
            for block in Self.pythonBlocks(source) {
                let error = try Self.compileError(block)
                #expect(error == nil, "\(name): \(error ?? "")")
            }
        }
        #expect(Self.pythonBlocks(SaveTool.source).count >= 1)
    }

    @Test(.enabled(if: FileManager.default.isExecutableFile(atPath: "/usr/bin/python3")))
    func aSlipInAScriptIsCaught() throws {
        let broken = "init python:\n    x = max(1, 2)        return x\n"
        #expect(try Self.compileError(Self.pythonBlocks(broken).joined()) != nil)
    }
}
