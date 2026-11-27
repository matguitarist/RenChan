import RenChanKit
import SwiftUI
import WebKit

/// F95zone's own login page in a window (S-048). RenChan never sees the password: once the page says the
/// person is signed in, it keeps F95zone's cookies and closes the window.
struct F95SignInWindow: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismissWindow) private var dismissWindow

    var body: some View {
        VStack(spacing: 0) {
            Text("Sign in on F95zone’s own page. RenChan keeps the sign-in in your Keychain and uses it only to read the threads you link to games.")
                .font(.callout).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(Space.md)
            Divider()
            F95LoginPage { account in
                model.signInToF95(account)
                dismissWindow(id: F95SignInWindow.id)
            }
        }
        .frame(minWidth: 480, minHeight: 560)
    }

    static let id = "f95-sign-in"
}

/// The web view: a private store, so nothing of F95zone's stays behind but what RenChan keeps.
struct F95LoginPage: NSViewRepresentable {
    static let login = URL(string: "https://f95zone.to/login/")!
    let signedIn: @MainActor (F95Account) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(signedIn: signedIn) }

    func makeNSView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        let view = WKWebView(frame: .zero, configuration: configuration)
        view.navigationDelegate = context.coordinator
        view.load(URLRequest(url: Self.login))
        return view
    }

    func updateNSView(_ view: WKWebView, context: Context) {}

    @MainActor final class Coordinator: NSObject, WKNavigationDelegate {
        let signedIn: @MainActor (F95Account) -> Void
        private var done = false

        init(signedIn: @escaping @MainActor (F95Account) -> Void) { self.signedIn = signedIn }

        func webView(_ view: WKWebView, didFinish navigation: WKNavigation!) {
            Task { await check(view) }
        }

        /// XenForo marks a signed-in page with data-logged-in="true" on <html>.
        private func check(_ view: WKWebView) async {
            guard !done, (try? await view.evaluateJavaScript("document.documentElement.getAttribute('data-logged-in')")) as? String == "true" else { return }
            done = true
            let user = try? await view.evaluateJavaScript("document.querySelector('.p-navgroup-link--user .p-navgroup-linkText')?.textContent?.trim() ?? null") as? String
            let cookies = await view.configuration.websiteDataStore.httpCookieStore.allCookies()
            signedIn(F95Account(user: user?.isEmpty == false ? user : nil, from: cookies))
        }

        /// Links that leave F95zone open in the browser.
        func webView(_ view: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
            guard let url = action.request.url, let host = url.host()?.lowercased(), action.targetFrame?.isMainFrame != false else { return .allow }
            if host == "f95zone.to" || host.hasSuffix(".f95zone.to") || url.scheme == "about" { return .allow }
            // Captchas and the like load in frames; only a page of its own goes to the browser.
            NSWorkspace.shared.open(url)
            return .cancel
        }
    }
}

/// Settings › Accounts: F95zone (S-048).
struct AccountSettings: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Section {
            if let account = model.f95Account {
                LabeledContent("Signed In As") {
                    HStack(spacing: Space.sm) {
                        Text(verbatim: account.user ?? "F95zone")
                        Button("Sign Out") { model.signOutOfF95() }
                    }
                }
                if model.f95Expired {
                    LabeledContent("F95zone no longer accepts this sign-in.") {
                        Button("Sign In Again…") { openWindow(id: F95SignInWindow.id) }
                    }
                    .foregroundStyle(.orange)
                }
            } else {
                LabeledContent("Not signed in") {
                    Button("Sign In…") { openWindow(id: F95SignInWindow.id) }
                }
            }
        } header: {
            Text(verbatim: "F95zone")
        } footer: {
            Text("RenChan uses the sign-in only to read the F95zone threads you link to games: their changelogs and walkthrough mods. It never posts and never searches the site. New versions are checked without it.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }
}
