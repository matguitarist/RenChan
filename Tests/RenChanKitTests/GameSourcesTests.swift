import Foundation
import CoreGraphics
import ImageIO
import Testing
import SteamKit
@testable import RenChanKit

/// Details from the game itself and from itch.io, Steam and F95zone (S-043).
struct GameItselfTests {
    /// zlib as Python writes it: a header, raw DEFLATE, an Adler-32.
    static func zlib(_ data: Data) throws -> Data {
        let raw = try (data as NSData).compressed(using: .zlib) as Data
        var a: UInt32 = 1, b: UInt32 = 0
        for byte in data { a = (a + UInt32(byte)) % 65521; b = (b + a) % 65521 }
        let adler = (b << 16) | a
        return Data([0x78, 0x9C]) + raw + Data([UInt8(adler >> 24), UInt8(adler >> 16 & 0xFF), UInt8(adler >> 8 & 0xFF), UInt8(adler & 0xFF)])
    }

    /// A pickle (protocol 2) of {name: [(offset ^ key, length ^ key, b"")]}.
    static func index(_ files: [(String, Int, Int)], key: Int) -> Data {
        var p = Data([0x80, 0x02, 0x7D, 0x28])
        func int(_ v: Int) {
            p.append(0x8A); p.append(8)
            withUnsafeBytes(of: Int64(v).littleEndian) { p.append(contentsOf: $0) }
        }
        for (name, offset, length) in files {
            let utf8 = Data(name.utf8)
            p.append(0x58); withUnsafeBytes(of: UInt32(utf8.count).littleEndian) { p.append(contentsOf: $0) }; p.append(utf8)
            p.append(0x5D)
            int(offset ^ key); int(length ^ key); p.append(contentsOf: [0x43, 0x00])
            p.append(0x87); p.append(0x61)
        }
        p.append(contentsOf: [0x75, 0x2E])
        return p
    }

    /// game/archive.rpa holding the given files, as Ren'Py's RPA-3.0.
    static func makeArchive(in base: URL, files: [(String, Data)]) throws {
        let key = 0x42424242
        var body = Data()
        var entries: [(String, Int, Int)] = []
        let headerSize = 34
        for (name, data) in files {
            entries.append((name, headerSize + body.count, data.count))
            body.append(data)
        }
        let compressed = try zlib(index(entries, key: key))
        let offset = headerSize + body.count
        func hex(_ v: Int, _ width: Int) -> String { let s = String(v, radix: 16); return String(repeating: "0", count: width - s.count) + s }
        let header = "RPA-3.0 \(hex(offset, 16)) \(hex(key, 8))\n"
        try FileManager.default.createDirectory(at: base.appending(path: "game"), withIntermediateDirectories: true)
        try (Data(header.utf8) + body + compressed).write(to: base.appending(path: "game/archive.rpa"))
    }

    static func rpyc(_ script: String) throws -> Data {
        let payload = try zlib(Data(script.utf8))
        var d = Data("RENPY RPC2".utf8)
        func word(_ v: Int) { withUnsafeBytes(of: UInt32(v).littleEndian) { d.append(contentsOf: $0) } }
        word(1); word(10 + 24); word(payload.count)
        word(0); word(0); word(0)
        return d + payload
    }

    static func detailedPicture() throws -> Data {
        // A checkerboard has detail; a flat fill doesn't.
        let size = 64
        var pixels = [UInt8](repeating: 0, count: size * size)
        for y in 0..<size { for x in 0..<size { pixels[y * size + x] = (x / 4 + y / 4) % 2 == 0 ? 20 : 230 } }
        let provider = CGDataProvider(data: Data(pixels) as CFData)!
        let image = CGImage(width: size, height: size, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: size,
                            space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGBitmapInfo(rawValue: 0), provider: provider,
                            decode: nil, shouldInterpolate: false, intent: .defaultIntent)!
        let out = NSMutableData()
        let dest = CGImageDestinationCreateWithData(out, "public.png" as CFString, 1, nil)!
        CGImageDestinationAddImage(dest, image, nil)
        CGImageDestinationFinalize(dest)
        return out as Data
    }

    @Test func aGameWithEverythingInAnArchiveStillGivesItsNameAndCover() throws {
        let base = URL(fileURLWithPath: NSTemporaryDirectory()).appending(path: "renchan-rpa-\(UUID().uuidString)/echoes of allure 10.0.3")
        defer { try? FileManager.default.removeItem(at: base.deletingLastPathComponent()) }
        var picture = try Self.detailedPicture()
        // Big enough to count as a picture (flat template ones pack small).
        picture.append(Data(repeating: 0, count: 200_000))
        try Self.makeArchive(in: base, files: [
            ("options.rpyc", try Self.rpyc(#"...store.config\x00name\x00_("Echoes of Allure")..."#.replacingOccurrences(of: #"\x00"#, with: "\u{0}"))),
            ("gui/main_menu.png", picture),
        ])
        let archive = try #require(RPAArchive.all(base: base).first)
        #expect(archive.index.keys.sorted() == ["gui/main_menu.png", "options.rpyc"])
        #expect(archive.read("gui/main_menu.png") == picture)
        #expect(GameItself.name(base: base) == "Echoes of Allure")
        #expect(GameLocator.title(base: base, source: base) == "Echoes of Allure")
        #expect(GameItself.coverPicture(base: base) == picture)
    }

    @Test func aFlatOrMissingPictureIsNoCover() throws {
        let base = URL(fileURLWithPath: NSTemporaryDirectory()).appending(path: "renchan-rpa-\(UUID().uuidString)/Game")
        defer { try? FileManager.default.removeItem(at: base.deletingLastPathComponent()) }
        let flat = NSMutableData()
        let ctx = CGContext(data: nil, width: 64, height: 64, bitsPerComponent: 8, bytesPerRow: 64, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0)!
        ctx.setFillColor(gray: 0.3, alpha: 1); ctx.fill(CGRect(x: 0, y: 0, width: 64, height: 64))
        let dest = CGImageDestinationCreateWithData(flat, "public.png" as CFString, 1, nil)!
        CGImageDestinationAddImage(dest, ctx.makeImage()!, nil); CGImageDestinationFinalize(dest)
        #expect(!GameItself.hasDetail(flat as Data))
        #expect(GameItself.hasDetail(try Self.detailedPicture()))
        try Self.makeArchive(in: base, files: [("gui/main_menu.png", (flat as Data) + Data(repeating: 0, count: 200_000))])
        #expect(GameItself.coverPicture(base: base) == nil)
    }

    @Test func aMacAppSaysItsNameInItsInfoPlist() throws {
        let app = URL(fileURLWithPath: NSTemporaryDirectory()).appending(path: "renchan-app-\(UUID().uuidString)/CityDevilRestart-0.4.0-mac.app")
        defer { try? FileManager.default.removeItem(at: app.deletingLastPathComponent()) }
        let base = app.appending(path: "Contents/Resources/autorun")
        try FileManager.default.createDirectory(at: base.appending(path: "game"), withIntermediateDirectories: true)
        try PropertyListSerialization.data(fromPropertyList: ["CFBundleName": "City Devil: Restart"], format: .xml, options: 0)
            .write(to: app.appending(path: "Contents/Info.plist"))
        #expect(GameLocator.title(base: base, source: app) == "City Devil: Restart")
    }

    @Test func folderNamesAreTidied() {
        #expect(GameTitle.tidy("echoes of allure 10.0.3") == "Echoes of Allure")
        #expect(GameTitle.tidy("CityDevilRestart 0.4.0") == "City Devil Restart")
        #expect(GameTitle.tidy("DESIRIUM 0.12.5a") == "DESIRIUM")
        #expect(GameTitle.tidy("my_game-v1.2-pc") == "My Game")
        #expect(GameTitle.tidy("Eternum [v0.9.5]") == "Eternum")
        #expect(GameTitle.tidy("The Question") == "The Question")
        #expect(GameTitle.tidy("McKay") == "McKay")
        #expect(GameTitle.tidy("Season 2") == "Season 2")
    }
}

struct GameSourcesTests {
    static let itchPage = """
    <html><head><meta content="https://img.itch.zone/aW1n/original/k8jo6n.jpg" property="og:image"/>
    <meta content="Cosy Cafe by Cosy Creator" name="twitter:title"/></head><body>
    <h1 itemprop="name" class="game_title">Cosy Cafe</h1>
    <div class="formatted_description user_formatted"><h2>Hey there, welcome to my page!</h2>
    <p><strong>I&#x27;m Cosy Creator, and I&#x27;m working on Cosy Cafe!</strong></p><ul><li>30 hours</li><li>466 videos</li></ul></div>
    <div class="more_information_toggle"><div class="toggle_row"></div></div>
    <div class="info_panel_wrapper"><div class="game_info_panel_widget base_widget"><table><tbody>
    <tr><td>Status</td><td><a href="https://itch.io/games/in-development">In development</a></td></tr>
    <tr><td>Author</td><td><a href="https://cosy-creator.itch.io">Cosy Creator</a></td></tr>
    <tr><td>Genre</td><td><a href="https://itch.io/games/genre-visual-novel">Visual Novel</a></td></tr>
    <tr><td>Tags</td><td><a href="https://itch.io/games/tag-3d">3D</a>, <a href="https://itch.io/games/tag-romance">Romance</a>, <a href="https://itch.io/games/tag-visual-novel">visual novel</a></td></tr>
    </tbody></table></div></div>
    <div class="screenshot_list"><a data-image_lightbox="true" href="https://img.itch.zone/aW1h/original/xpaVMz.jpg" target="_blank"><img class="screenshot" src="x"/></a><a data-image_lightbox="true" href="https://img.itch.zone/aW1i/original/bZ%2FuB0.jpg"><img/></a></div>
    <section class="game_devlog"><ul>
    <li><a href="https://cosy-creator.itch.io/cosy-cafe/devlog/1551595/014-public-release" class="title">0.14 Public Release</a></li>
    <li><a href="https://cosy-creator.itch.io/cosy-cafe/devlog/1127337/013-public-release" class="title">0.13 Public Release</a></li>
    </ul></section></body></html>
    """

    @Test func anItchPageGivesTitleDeveloperTagsDescriptionAndPictures() throws {
        let info = try #require(ItchPage.parse(Self.itchPage, page: URL(string: "https://cosy-creator.itch.io/cosy-cafe/devlog")!))
        #expect(info.source == .itch)
        #expect(info.page == "https://cosy-creator.itch.io/cosy-cafe")
        #expect(info.title == "Cosy Cafe")
        #expect(info.developer == "Cosy Creator")
        #expect(info.tags == ["Visual Novel", "3D", "Romance"])
        #expect(info.description?.hasPrefix("Hey there, welcome to my page!\n\nI’m Cosy Creator".replacingOccurrences(of: "’", with: "'")) == true)
        #expect(info.description?.contains("• 30 hours") == true)
        #expect(info.imageURL == "https://img.itch.zone/aW1n/original/k8jo6n.jpg")
        #expect(info.screenshots.count == 2)
        #expect(info.plausible(for: "cosy cafe 0.14"))
    }

    @Test func theDevlogPostForAVersionIsItsChangelog() {
        let posts = ItchPage.devlog(Self.itchPage, page: URL(string: "https://cosy-creator.itch.io/cosy-cafe")!)
        #expect(posts.map(\.title) == ["0.14 Public Release", "0.13 Public Release"])
        #expect(ItchPage.post(for: "0.13", in: posts)?.title == "0.13 Public Release")
        #expect(ItchPage.post(for: "0.15", in: posts)?.title == "0.14 Public Release")
        let body = ItchPage.postBody(#"<section class="object_text_widget_widget base_widget user_formatted post_body" id="x"><p>Hey guys!</p><p>Version 0.14 is out&nbsp;now.</p></section>"#)
        #expect(body == "Hey guys!\n\nVersion 0.14 is out now.")
    }

    @Test func itchSearchResultsAreRead() {
        let html = """
        <div data-game_id="1" class="game_cell has_cover lazy_images" dir="auto"><div class="game_thumb"><a href="https://misha.itch.io/echoes-of-twilight" class="thumb_link game_link"><img data-lazy_src="https://img.itch.zone/a/315x250/i.png"/></a></div><div class="game_cell_data"><div class="game_title"><a href="https://misha.itch.io/echoes-of-twilight" class="title game_link" data-action="game_grid">Echoes of Twilight</a></div><div title="t" class="game_text">Oh, the servers shut down!</div><div class="game_author"><a href="https://misha.itch.io">Misha</a></div><div class="game_genre">Puzzle</div></div></div>
        <div data-game_id="2" class="game_cell has_cover lazy_images" dir="auto"><div class="game_title"><a href="https://a.itch.io/b" class="title game_link">Delirium&#039;s End</a></div></div>
        """
        let results = ItchPage.searchResults(html)
        #expect(results.map(\.title) == ["Echoes of Twilight", "Delirium's End"])
        #expect(results.first?.developer == "Misha")
        #expect(results.first?.imageURL == "https://img.itch.zone/a/315x250/i.png")
        #expect(results.first?.tags == ["Puzzle"])
    }

    @Test func steamSearchAndDetailsAreRead() throws {
        let search = #"{"total":1,"items":[{"type":"app","name":"Eternum EX","id":597900,"tiny_image":"https:\/\/shared.akamai.steamstatic.com\/capsule.jpg"}]}"#
        let found = SteamSearch.results(Data(search.utf8))
        #expect(found.first?.title == "Eternum EX")
        #expect(found.first?.page == "https://store.steampowered.com/app/597900/")
        #expect(SteamSearch.appID(URL(string: "https://store.steampowered.com/app/597900/Eternum_EX/")!) == "597900")
        #expect(SteamSearch.appID(URL(string: "https://itch.io/x")!) == nil)
        var details = SteamStore.Details()
        details.name = "Eternum EX"
        details.developers = ["Caribdis"]
        details.genres = ["Adventure"]
        details.shortDescription = "A <b>game</b> &amp; more"
        details.releaseText = "1 Jan, 2027"
        let info = SteamSearch.info(appID: "597900", details: details, assets: SteamStore.Assets(cover: URL(string: "https://x/cover.jpg")))
        #expect(info.developer == "Caribdis")
        #expect(info.description == "A game & more")
        #expect(info.imageURL == "https://x/cover.jpg")
        #expect(info.tags == ["Adventure"])
    }

    static let thread = """
    <html><head><title>Echoes of Allure [v10.0.3] [Allure Studio] | F95zone</title>
    <meta property="og:image" content="https://f95zone.to/assets/images/logo.png" /></head><body>
    <a href="/tags/romance/" class="tagItem" dir="auto">romance</a><a href="/tags/male-protagonist/" class="tagItem" dir="auto">male protagonist</a>
    <article class="message"><div class="bbWrapper"><img src="https://attachments.f95zone.to/2024/01/1234_cover.png" class="bbImage" /><br />
    <b>Overview:</b><br />You return to a seaside town for a summer.<br /><br />
    <b>Thread Updated</b>: 2026-11-01<br /><b>Release Date</b>: 2026-10-30<br /><b>Developer</b>: Allure Studio <a href="x">Patreon</a><br />
    <div class="bbCodeSpoiler"><button><span class="bbCodeSpoiler-button-title">Changelog</span></button><div class="bbCodeSpoiler-content"><div class="bbCodeBlock bbCodeBlock--spoiler"><div class="bbCodeBlock-content">v10.0.3<br />- New chapter<br />- Fixed the gallery</div></div></div></div>
    <div class="bbCodeSpoiler"><button><span class="bbCodeSpoiler-button-title">Developer Notes</span></button></div>
    </div><div class="js-selectToQuoteEnd"></div></article></body></html>
    """

    @Test func anF95ThreadGivesItsDetailsAndChangelog() throws {
        let (info, changelog) = try #require(F95Thread.parse(Self.thread, page: URL(string: "https://f95zone.to/threads/echoes-of-allure.123/")!))
        #expect(info.source == .f95zone)
        #expect(info.title == "Echoes of Allure")
        #expect(info.version == "10.0.3")
        #expect(info.developer == "Allure Studio")
        #expect(info.released == "2026-10-30")
        #expect(info.description == "You return to a seaside town for a summer.")
        #expect(info.imageURL == "https://attachments.f95zone.to/2024/01/1234_cover.png")
        #expect(info.tags == ["romance", "male protagonist"])
        #expect(changelog == "v10.0.3\n- New chapter\n- Fixed the gallery")
        #expect(F95Thread.parse("<title>Log in | F95zone</title>", page: URL(string: "https://f95zone.to/threads/1/")!) == nil)
    }

    static let modsPost = """
    <b>Developer</b>: Allure Studio <a href="https://www.patreon.com/allure">Patreon</a><br />
    <b>DOWNLOAD</b><br />
    <b>Win/Linux</b>: <a href="https://f95zone.to/masked/mega.nz/2/aaa">MEGA</a> - <a href="https://f95zone.to/masked/pixeldrain.com/2/bbb">PIXELDRAIN</a><br />
    <b>Walkthrough</b>: <a href="https://allure.itch.io/guide.pdf">PDF</a><br />
    <b>Gallery Unlock Mod</b>: <a href="https://f95zone.to/masked/mega.nz/2/ccc">MEGA</a><br />
    <b>Walkthrough Mod</b>: <a href="https://f95zone.to/masked/mega.nz/2/ddd">MEGA</a> - <a href="https://f95zone.to/masked/pixeldrain.com/2/eee">PIXELDRAIN</a><br />
    <a href="https://f95zone.to/threads/echoes-of-allure-walkthrough-mod.4567/">Echoes Walkthrough Mod by Nova</a> by <a href="https://f95zone.to/members/nova.12/">Nova</a><br />
    <div class="bbCodeSpoiler"><button><span class="bbCodeSpoiler-button-title">Walkthrough Mod by Sam</span></button><div class="bbCodeBlock-content">
    <a href="https://gofile.io/d/xyz">GOFILE</a><br /></div></div>
    <b>Extras</b>:<br />
    <a href="https://f95zone.to/masked/mega.nz/2/fff">Soundtrack</a><br />
    """

    @Test func anF95ThreadsWalkthroughModsAreFound() {
        let mods = F95Thread.walkthroughMods(inPost: Self.modsPost)
        #expect(mods.map(\.name) == ["Walkthrough Mod", "Walkthrough Mod", "Echoes Walkthrough Mod by Nova", "Walkthrough Mod by Sam"], "\(mods)")
        #expect(mods.map(\.host) == ["mega.nz", "pixeldrain.com", "F95zone", "gofile.io"])
        #expect(F95Thread.walkthroughMods(inPost: "<b>Walkthrough</b>: <a href=\"https://a.b/guide.pdf\">PDF</a>").isEmpty)
        let old = try? JSONDecoder().decode(GameInfo.self, from: Data(#"{"source":"f95zone","page":"https://f95zone.to/threads/1/","title":"A"}"#.utf8))
        #expect(old?.mods == [])
    }

    @Test func oldLibrariesWithoutDetailsStillRead() throws {
        let json = #"{"source":"itch","page":"https://a.itch.io/b","title":"B"}"#
        let info = try JSONDecoder().decode(GameInfo.self, from: Data(json.utf8))
        #expect(info.tags.isEmpty && info.screenshots.isEmpty)
    }
}
