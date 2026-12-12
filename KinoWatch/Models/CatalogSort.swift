import Foundation

/// Sort orders offered by the site's catalog pages (the `order` query parameter).
enum CatalogSort: String, CaseIterable, Identifiable, Sendable {
    case updated, added, watchers, votes, views, kinopoisk, imdb

    /// The site's default order, sent without a parameter.
    static let `default` = CatalogSort.updated

    /// Top-level catalog sections whose pages accept `order`.
    private static let sortableSections: Set<String> = [
        "movie", "serial", "anime", "documovie", "docuserial", "tvshow", "concert", "sport",
    ]

    var id: String { rawValue }

    var title: String {
        switch self {
        case .updated: "Recently Updated"
        case .added: "Recently Added"
        case .watchers: "Popular"
        case .votes: "User Rating"
        case .views: "Most Viewed"
        case .kinopoisk: "Kinopoisk Rating"
        case .imdb: "IMDb Rating"
        }
    }

    /// Orders available for a list path such as `/movie?genre=23`; empty when the page can't be sorted.
    static func options(for path: String) -> [CatalogSort] {
        let section = path.split(separator: "?").first?.split(separator: "/").first.map(String.init) ?? ""
        guard sortableSections.contains(section) else { return [] }
        // Only series lists offer "Popular".
        return allCases.filter { $0 != .watchers || section == "serial" }
    }

    /// `path` with this order applied, e.g. `/movie?genre=23&order=imdb`.
    func applied(to path: String) -> String {
        guard self != .default else { return path }
        return path + (path.contains("?") ? "&" : "?") + "order=\(rawValue)"
    }
}
