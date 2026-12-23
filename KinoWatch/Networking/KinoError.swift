import Foundation

/// Errors surfaced by the kino.watch data layer.
enum KinoError: LocalizedError, Equatable {
    case notLoggedIn
    case http(Int)
    case parse(String)

    /// Whether the site refuses this one page or doesn't have it, as opposed to failing in general.
    var isPageUnavailable: Bool { self == .http(403) || self == .http(404) }

    var errorDescription: String? {
        switch self {
        case .notLoggedIn: "You are signed out of kino.watch."
        case .http(let code): "kino.watch answered with HTTP \(code)."
        case .parse(let what): "Couldn't read \(what) from kino.watch."
        }
    }
}

extension Notification.Name {
    /// Posted when a request is redirected to the login page.
    static let kinoSessionExpired = Notification.Name("kinoSessionExpired")
}
