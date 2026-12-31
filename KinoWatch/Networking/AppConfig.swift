import Foundation

/// Static configuration for the kino.watch client.
enum AppConfig {
    static let baseURL = URL(string: "https://kino.watch")!
    static let siteHost = "kino.watch"
    static let bundleID = Bundle.main.bundleIdentifier ?? "kinowatch"
    /// TMDB API key from the `TMDB_API_KEY` build setting; `nil` when the app was built without one.
    static let tmdbAPIKey = apiKey("TMDBAPIKey")
    /// MDBList API key from the `MDBLIST_API_KEY` build setting; `nil` when the app was built without one.
    static let mdbListAPIKey = apiKey("MDBListAPIKey")
    static let userAgent =
        "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15"

    private static func apiKey(_ name: String) -> String? {
        let key = Bundle.main.object(forInfoDictionaryKey: name) as? String ?? ""
        return key.isEmpty ? nil : key
    }

    /// Builds an absolute site URL from a path that may already carry a query string
    /// (pagination links come back from the site as `/serial?page=2`).
    static func url(_ path: String, query: [URLQueryItem] = []) -> URL {
        let base = URL(string: path, relativeTo: baseURL)?.absoluteURL ?? baseURL
        guard !query.isEmpty, var components = URLComponents(url: base, resolvingAgainstBaseURL: false) else {
            return base
        }
        components.queryItems = (components.queryItems ?? []) + query
        return components.url ?? base
    }

    /// Returns `true` when `url` belongs to kino.watch (or one of its subdomains)
    /// and should therefore stay inside the app instead of opening in the system browser.
    static func isInternal(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased() else { return false }
        if scheme == "about" || scheme == "blob" || scheme == "data" { return true }
        guard scheme == "https" || scheme == "http", let host = url.host?.lowercased() else { return false }
        return host == siteHost || host.hasSuffix("." + siteHost)
    }
}
