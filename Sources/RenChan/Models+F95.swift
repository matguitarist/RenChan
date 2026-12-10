import FileKit
import Foundation
import RenChanKit

/// The F95zone sign-in (S-048): cookies from F95zone's own login page, kept in the Keychain and handed to the
/// in-memory store of F95zone's session, so every request RenChan makes to f95zone.to is signed in and no other site sees them.
extension AppModel {
    /// The Keychain, or one in memory during a test run, which never touches the person's.
    static let f95Keychain = Store.isOverridden ? Keychain.inMemory(service: "RenChan-test.f95zone")
        : Keychain(service: (Bundle.main.bundleIdentifier ?? "RenChan") + ".f95zone", label: "RenChan F95zone sign-in")

    func loadF95Account() {
        let kept: F95Account?
        do {
            kept = try F95Account.load(from: Self.f95Keychain)
        } catch {
            // Locked or refused: the sign-in may well be there, so nothing is written over or forgotten.
            log.post(.warning, "Couldn't read the F95zone sign-in from the Keychain\(error.isLocked ? " (it is locked)" : ""): \(error.localizedDescription)", source: "F95zone")
            return
        }
        guard let account = kept else { return }
        f95Account = account
        f95Expired = account.isExpired()
        account.install(in: F95Account.cookieStorage)
    }

    func signInToF95(_ account: F95Account) {
        do {
            try account.save(to: Self.f95Keychain)
        } catch {
            notice = String(localized: "RenChan couldn't keep the F95zone sign-in: \(error.localizedDescription)")
            return
        }
        f95Account = account
        f95Expired = false
        account.install(in: F95Account.cookieStorage)
        log.post(.info, "Signed in to F95zone", source: "F95zone")
        // Threads that showed the login page get read again.
        let walled = games.filter { $0.threadMods?.loginWall == true }.map(\.id)
        guard !Store.isOverridden, !walled.isEmpty else { return }
        Task { for id in walled { await checkThreadMods(id) } }
    }

    func signOutOfF95() {
        try? F95Account.remove(from: Self.f95Keychain)
        F95Account.uninstall(from: F95Account.cookieStorage)
        f95Account = nil
        f95Expired = false
        log.post(.info, "Signed out of F95zone", source: "F95zone")
    }
}
