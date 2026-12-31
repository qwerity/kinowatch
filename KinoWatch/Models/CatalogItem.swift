import Foundation

/// A title as shown in any list on the site (poster grid or row list).
struct CatalogItem: Identifiable, Hashable, Sendable, Codable {
    let id: Int
    let path: String
    let title: String
    let originalTitle: String?
    let posterURL: URL?
    let newEpisodes: Int?
    let flags: [String]
    let typeLabel: String?
    let plot: String?
    let isWatched: Bool
    let imdbRating: String?
    let kinopoiskRating: String?
    /// Release date, e.g. `2025-09-29`, where the list came with one; see `ReleaseDates` for the others.
    var releaseDate: String? = nil
    /// The title's IMDb or TMDB page, set only when kino.watch doesn't have it; its `id` is then a negative TMDB id.
    var externalURL: URL? = nil

    var isAvailable: Bool { externalURL == nil }
    var ref: ItemRef { ItemRef(id: id, title: title, posterURL: posterURL) }
}

/// One page of a paginated list.
struct CatalogPage: Sendable {
    let items: [CatalogItem]
    /// Site-relative link to the next page, if there is one.
    let nextPath: String?
}

/// Navigation value for a catalog listing: a site section, a bookmark folder or a Home row.
struct CatalogRef: Identifiable, Hashable, Sendable {
    let title: String
    let path: String
    var id: String { path }
}

/// Navigation value for opening a title.
struct ItemRef: Hashable, Sendable, Codable {
    let id: Int
    let title: String
    let posterURL: URL?
}

/// A bookmark folder ("Закладки").
struct BookmarkFolder: Identifiable, Hashable, Sendable {
    let id: Int
    let title: String
    let count: Int?
}
