import FileKit
import Foundation
@testable import RenChanKit
import Testing

struct F95AccountTests {
    @Test func theVersionEndpointGivesEachThreadsVersion() {
        let data = Data(#"{"status":"ok","msg":{"2":"v1.2.4","32469":"Final","7":" "}}"#.utf8)
        #expect(F95Versions.versions(from: data) == [2: "1.2.4", 32469: "Final"])
        #expect(F95Versions.versions(from: Data(#"{"status":"error","msg":"Thread not found"}"#.utf8)) == nil)
        #expect(F95Versions.url(threads: [1, 22]).absoluteString == "https://f95zone.to/sam/checker.php?threads=1,22")
    }

    @Test func aSignInKeepsOnlyF95zonesCookiesAsSessionCookies() throws {
        let cookies = [("xf_user", "f95zone.to"), ("xf_session", ".f95zone.to"), ("other", "example.com")].compactMap {
            HTTPCookie(properties: [.name: $0.0, .value: "v", .domain: $0.1, .path: "/", .expires: Date.now.addingTimeInterval(3600)])
        }
        let account = F95Account(user: "Reader", from: cookies)
        #expect(account.cookies.map(\.name) == ["xf_user", "xf_session"])
        let installed = account.httpCookies()
        #expect(installed.count == 2 && installed.allSatisfy { $0.isSessionOnly && $0.isSecure })
        #expect(!account.isExpired())
        var old = account
        old.cookies[0].expires = .now.addingTimeInterval(-1)
        #expect(old.isExpired() && old.httpCookies().map(\.name) == ["xf_session"])
    }

    @Test func theSignInIsKeptInTheKeychainAndTakenOut() throws {
        let keychain = Keychain.inMemory(service: "renchan-tests.f95")
        let account = F95Account(user: "Reader", cookies: [.init(name: "xf_user", value: "1,abc", domain: "f95zone.to")])
        try account.save(to: keychain)
        #expect(try F95Account.load(from: keychain)?.user == "Reader")
        #expect(try F95Account.load(from: keychain)?.cookies == account.cookies)
        try F95Account.remove(from: keychain)
        #expect(try F95Account.load(from: keychain) == nil)
    }
}
