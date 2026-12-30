import Foundation

/// A playable video: an episode of a series or the single video of a movie,
/// as delivered by the site's player playlist JSON.
struct Episode: Identifiable, Hashable, Sendable, Decodable {
    let itemId: Int
    let mediaId: Int
    let manifest: URL?
    let title: String
    let episodeTitle: String?
    let posterURL: URL?
    let thumbURL: URL?
    let duration: Double
    let season: Int
    let episode: Int
    var isCompleted: Bool
    var marktime: Double
    /// A trailer isn't in the site's playlists, so its progress is never saved.
    let isTrailer: Bool

    var id: Int { mediaId }

    /// `S03E07` for series, `nil` for movies.
    var code: String? {
        guard season > 0 else { return nil }
        return String(format: "S%02dE%02d", season, episode)
    }

    /// Fraction watched in 0...1, or `nil` when there is no saved position.
    var progress: Double? {
        if isCompleted { return 1 }
        guard duration > 0, marktime > 0 else { return nil }
        return min(marktime / duration, 1)
    }

    private enum CodingKeys: String, CodingKey {
        case itemId = "id"
        case mediaId = "media_id"
        case manifest, title, poster, thumb, duration, season, episode, completed, marktime
        case episodeTitle = "episode_title"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard let mediaId = c.flexInt(.mediaId) else {
            throw DecodingError.keyNotFound(CodingKeys.mediaId, .init(codingPath: c.codingPath, debugDescription: "media_id"))
        }
        self.mediaId = mediaId
        itemId = c.flexInt(.itemId) ?? 0
        manifest = c.flexURL(.manifest)
        title = c.flexString(.title) ?? ""
        episodeTitle = c.flexString(.episodeTitle)
        posterURL = c.flexURL(.poster)
        thumbURL = c.flexURL(.thumb)
        duration = c.flexDouble(.duration) ?? 0
        season = c.flexInt(.season) ?? 0
        episode = c.flexInt(.episode) ?? 0
        isCompleted = c.flexBool(.completed) ?? false
        marktime = c.flexDouble(.marktime) ?? 0
        isTrailer = false
    }

    /// The trailer of a title, playable like an episode.
    /// - Parameters:
    ///   - item: The title it belongs to.
    ///   - url: Its freshly read stream link.
    init(trailerOf item: ItemRef, url: URL) {
        itemId = item.id
        mediaId = 0
        manifest = url
        title = item.title
        episodeTitle = "Trailer"
        posterURL = item.posterURL
        thumbURL = nil
        duration = 0
        season = 0
        episode = 0
        isCompleted = false
        marktime = 0
        isTrailer = true
    }
}

/// A season entry from `PLAYER_SEASONS`. Movies have a single season `0`.
struct Season: Identifiable, Hashable, Sendable, Decodable {
    let number: Int
    let seasonId: Int
    let count: Int
    var allWatched: Bool

    var id: Int { number }

    private enum CodingKeys: String, CodingKey {
        case number = "season"
        case seasonId = "season_id"
        case count, allWatched
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        number = c.flexInt(.number) ?? 0
        seasonId = c.flexInt(.seasonId) ?? 0
        count = c.flexInt(.count) ?? 0
        allWatched = c.flexBool(.allWatched) ?? false
    }
}

/// Response of `GET /item/playlist?id=&season=`.
struct SeasonPlaylist: Decodable, Sendable {
    let success: Bool
    let episodes: [Episode]
    let firstUnwatchedIndex: Int

    private enum CodingKeys: String, CodingKey {
        case success, episodes, firstUnwatchedIndex
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        success = c.flexBool(.success) ?? false
        episodes = (try? c.decode(LossyArray<Episode>.self, forKey: .episodes).elements) ?? []
        firstUnwatchedIndex = c.flexInt(.firstUnwatchedIndex) ?? 0
    }
}

/// Decodes an array, skipping elements that fail to decode instead of failing the whole array.
struct LossyArray<Element: Decodable & Sendable>: Decodable, Sendable {
    let elements: [Element]

    private struct Skip: Decodable {}

    init(from decoder: Decoder) throws {
        var container = try decoder.unkeyedContainer()
        var result: [Element] = []
        while !container.isAtEnd {
            if let element = try? container.decode(Element.self) {
                result.append(element)
            } else {
                _ = try? container.decode(Skip.self)
            }
        }
        elements = result
    }
}
