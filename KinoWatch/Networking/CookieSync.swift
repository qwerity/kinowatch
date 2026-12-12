import Foundation
import WebKit

/// Moves kino.watch cookies between the login web view (WebKit store) and `URLSession`/AVPlayer (`HTTPCookieStorage`).
@MainActor
enum CookieSync {
    /// Copies the web view's kino.watch cookies into `HTTPCookieStorage.shared`.
    static func importFromWebKit() async {
        let cookies = await WKWebsiteDataStore.default().httpCookieStore.allCookies()
        for cookie in cookies where isSiteCookie(cookie) {
            HTTPCookieStorage.shared.setCookie(cookie)
        }
    }

    /// Copies `HTTPCookieStorage.shared` kino.watch cookies into the web view store,
    /// so web screens see a session refreshed by native requests.
    static func exportToWebKit() async {
        let store = WKWebsiteDataStore.default().httpCookieStore
        for cookie in HTTPCookieStorage.shared.cookies ?? [] where isSiteCookie(cookie) {
            await store.setCookie(cookie)
        }
    }

    /// Removes every cookie and all website data (sign out).
    static func clearAll() async {
        let storage = HTTPCookieStorage.shared
        for cookie in storage.cookies ?? [] { storage.deleteCookie(cookie) }
        let store = WKWebsiteDataStore.default()
        await store.removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), modifiedSince: .distantPast)
    }

    private static func isSiteCookie(_ cookie: HTTPCookie) -> Bool {
        let domain = cookie.domain.trimmingCharacters(in: CharacterSet(charactersIn: ".")).lowercased()
        return domain == AppConfig.siteHost || domain.hasSuffix("." + AppConfig.siteHost)
    }
}
