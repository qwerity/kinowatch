import Foundation

/// Everything the title screen shows, parsed from `/item/view/{id}`.
struct ItemDetail: Sendable {
    let id: Int
    let title: String
    let originalTitle: String?
    let posterURL: URL?
    let plot: String?
    let chips: [String]
    let info: [InfoRow]
    var seasons: [Season]
    let currentSeason: Int?
    /// Videos of `currentSeason` (or of the movie), in order.
    let playlist: [Episode]
    let startIndex: Int
    /// Watchlist ("Я смотрю") state; `nil` when the page offers no watchlist button.
    var isSubscribed: Bool?
    var folders: [FolderMembership]
    /// Number in the page's IMDb link (`tt0944947` → 944947).
    var imdbNumber: Int? = nil
    /// Stream of the page's trailer; `nil` when the site has none. Tokenised, so it is re-read right before playback.
    var trailerURL: URL? = nil

    /// Release year, from the header.
    var year: String? { chips.first { $0.count == 4 && Int($0) != nil } }
    var isSeries: Bool { seasons.contains { $0.number > 0 } }
}

/// A label/value pair from the "Информация" block.
struct InfoRow: Identifiable, Hashable, Sendable {
    let label: String
    let value: String
    var id: String { label }
}

/// Whether the title is in a given bookmark folder.
struct FolderMembership: Identifiable, Hashable, Sendable {
    let id: Int
    let title: String
    var isMember: Bool
}
