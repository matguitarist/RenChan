import FileKit
import Foundation

/// F95zone's version endpoint, the one the F95Checker tool uses: the version of any thread, adult ones too,
/// without a sign-in (S-048). F95zone has no other public API.
public enum F95Versions {
    public static func url(threads: [Int]) -> URL {
        URL(string: "https://f95zone.to/sam/checker.php?threads=" + threads.map(String.init).joined(separator: ","))!
    }

    /// {"status":"ok","msg":{"32469":"v1.2.4"}} → [32469: "1.2.4"]; nil when F95zone says no thread was found.
    public static func versions(from data: Data) -> [Int: String]? {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any], object["status"] as? String == "ok",
              let found = object["msg"] as? [String: String] else { return nil }
        var versions: [Int: String] = [:]
        for (key, value) in found {
            guard let thread = Int(key) else { continue }
            var version = value.trimmingCharacters(in: .whitespaces)
            if version.lowercased().hasPrefix("v"), version.dropFirst().first?.isNumber == true { version.removeFirst() }
            if !version.isEmpty { versions[thread] = version }
        }
        return versions
    }

    public static func version(thread: Int, userAgent: String, session: URLSession = .shared) async throws -> String {
        var request = URLRequest(url: url(threads: [thread]), timeoutInterval: 20)
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        let (data, response) = try await session.data(for: request)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) { throw PageVersion.Failure.status(http.statusCode) }
        guard let version = versions(from: data)?[thread] else { throw PageVersion.Failure.status(404) }
        return version
    }
}

/// The person's F95zone sign-in (S-048): the cookies F95zone set when they signed in on its own page in RenChan.
/// RenChan never sees the password. They stay in the Keychain and go only to f95zone.to.
public struct F95Account: Codable, Equatable, Sendable {
    public struct Cookie: Codable, Equatable, Sendable {
        public var name: String
        public var value: String
        public var domain: String
        public var path: String
        public var expires: Date?

        public init(name: String, value: String, domain: String, path: String = "/", expires: Date? = nil) {
            self.name = name
            self.value = value
            self.domain = domain
            self.path = path
            self.expires = expires
        }
    }

    /// The name F95zone shows for them, when the page gave it.
    public var user: String?
    public var cookies: [Cookie]
    public var signedIn: Date

    public init(user: String?, cookies: [Cookie], signedIn: Date = .now) {
        self.user = user
        self.cookies = cookies
        self.signedIn = signedIn
    }

    /// The f95zone.to cookies among those a web view holds.
    public init(user: String?, from cookies: [HTTPCookie], signedIn: Date = .now) {
        self.init(user: user, cookies: cookies.filter { Self.isF95($0.domain) }.map {
            Cookie(name: $0.name, value: $0.value, domain: $0.domain, path: $0.path, expires: $0.expiresDate)
        }, signedIn: signedIn)
    }

    static func isF95(_ domain: String) -> Bool {
        let host = domain.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "."))
        return host == "f95zone.to" || host.hasSuffix(".f95zone.to")
    }

    /// The cookies for a cookie store, as session cookies: they live only while RenChan runs, and the Keychain
    /// keeps the real ones. Expired ones are left out.
    public func httpCookies(now: Date = .now) -> [HTTPCookie] {
        cookies.filter { Self.isF95($0.domain) && ($0.expires ?? .distantFuture) > now }.compactMap {
            HTTPCookie(properties: [.name: $0.name, .value: $0.value, .domain: $0.domain, .path: $0.path,
                                    .secure: "TRUE", .discard: "TRUE"])
        }
    }

    /// F95zone's "stay logged in" cookie, when it has run out.
    public func isExpired(now: Date = .now) -> Bool {
        guard let user = cookies.first(where: { $0.name == "xf_user" }) else { return false }
        return (user.expires ?? .distantFuture) <= now
    }

    // MARK: Keychain

    static let account = "f95zone"

    /// The kept sign-in, nil when there is none. Throws when the Keychain can't say (locked, a cancelled prompt), so a
    /// locked Keychain is never taken for a signed-out person.
    public static func load(from keychain: Keychain) throws(Keychain.Failure) -> F95Account? {
        guard let data = try keychain.readData(for: account) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(F95Account.self, from: data)
    }

    public func save(to keychain: Keychain) throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        try keychain.set(try encoder.encode(self), for: Self.account)
    }

    public static func remove(from keychain: Keychain) throws {
        try keychain.remove(account)
    }

    // MARK: Cookie store

    /// The session every request to f95zone.to goes through: its cookies stay in memory, so the sign-in is never
    /// written anywhere but the Keychain, and no other site's requests carry it.
    public static let cookieStorage: HTTPCookieStorage = sessionParts.storage
    public static let session: URLSession = sessionParts.session
    private static let sessionParts: (storage: HTTPCookieStorage, session: URLSession) = {
        let configuration = URLSessionConfiguration.ephemeral
        let storage = configuration.httpCookieStorage ?? HTTPCookieStorage()
        configuration.httpCookieStorage = storage
        return (storage, URLSession(configuration: configuration))
    }()

    /// The F95zone session for an F95zone link fetched with the shared session; other sessions (tests) stay.
    public static func session(for url: URL, default given: URLSession) -> URLSession {
        given === URLSession.shared && UpdateWatch.site(of: url) == .f95zone ? session : given
    }

    /// Puts the sign-in in the cookie store every request to f95zone.to reads, after taking out any old one.
    public func install(in storage: HTTPCookieStorage) {
        Self.uninstall(from: storage)
        for cookie in httpCookies() { storage.setCookie(cookie) }
    }

    /// Takes every f95zone.to cookie out of the store.
    public static func uninstall(from storage: HTTPCookieStorage) {
        for cookie in storage.cookies ?? [] where isF95(cookie.domain) { storage.deleteCookie(cookie) }
    }
}
