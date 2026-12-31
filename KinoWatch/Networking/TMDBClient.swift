import Foundation

/// Errors from TMDB. Messages never include the request URL, which carries the API key.
enum TMDBError: LocalizedError, Equatable {
    case http(Int)
    case unreadable
    case missingList

    var errorDescription: String? {
        switch self {
        case .http(401): "TMDB rejected the API key."
        case .http(let code): "TMDB answered with HTTP \(code)."
        case .unreadable: "Couldn't read TMDB's answer."
        case .missingList: "The bundled Netflix movie list is missing."
        }
    }
}

/// One page of TMDB title ids.
struct TMDBPage: Sendable {
    let ids: [Int]
    let hasMore: Bool
}

/// What is needed to find a TMDB title on kino.watch.
struct TMDBTitle: Sendable {
    let imdbNumber: Int?
    /// Titles to search for, best first.
    let searchTitles: [String]
    /// Release or first air date, e.g. `2025-09-29`.
    let releaseDate: String?
    let title: String
    let originalTitle: String?
    let posterURL: URL?
}

/// Read-only access to TMDB. Uses its own session, so kino.watch cookies and headers are never sent there.
struct TMDBClient: Sendable {
    /// `nil` when the app was built without `TMDB_API_KEY`.
    static let shared = AppConfig.tmdbAPIKey.map { TMDBClient(apiKey: $0) }

    private static let pageSize = 20
    private let apiKey: String
    private let session: URLSession

    init(apiKey: String) {
        self.apiKey = apiKey
        session = .withoutCookies()
    }

    /// Lists a studio's titles.
    /// - Parameter page: 1-based page number.
    func titles(_ source: Studio.Source, media: StudioMedia, sort: StudioSort, page: Int) async throws -> TMDBPage {
        switch source {
        case .networks(let ids):
            try await discover(filter: "with_networks", ids: ids, media: media, sort: sort, page: page)
        case .companies(let ids):
            try await discover(filter: "with_companies", ids: ids, media: media, sort: sort, page: page)
        case .netflixMovies:
            try NetflixMovies.page(page, size: Self.pageSize, sort: sort)
        case .chart(let chart):
            try await titles(chart, media: media, page: page)
        }
    }

    /// Lists a chart's titles. TMDB's own popular and top rated lists aren't used: daily shows lead the first, and
    /// titles with a few hundred votes the second.
    private func titles(_ chart: Chart, media: StudioMedia, page: Int) async throws -> TMDBPage {
        let date = Self.dateField(media)
        let pastYear = [
            "\(date).gte": Self.day(.now.addingTimeInterval(-365 * 86_400)),
            "\(date).lte": Self.day(.now),
        ]
        switch chart {
        case .trending:
            return try await list("trending/\(media.tmdbPath)/week", [:], page: page)
        case .popular:
            return try await list("discover/\(media.tmdbPath)", pastYear.merging(["sort_by": "vote_count.desc"]) { $1 }, page: page)
        case .best:
            let query = ["sort_by": "vote_average.desc", "vote_count.gte": "300"]
            return try await list("discover/\(media.tmdbPath)", pastYear.merging(query) { $1 }, page: page)
        case .topRated:
            // Series get fewer votes than movies.
            let query = ["sort_by": "vote_average.desc", "vote_count.gte": media == .series ? "1000" : "3000"]
            return try await list("discover/\(media.tmdbPath)", query, page: page)
        case .streaming:
            return try await mdbList("official/justwatch-streaming-charts", media: media, page: page)
        case .imdbPopular:
            return try await mdbList("official/moviemeter", media: media, page: page)
        case .imdbTop:
            let list = media == .series ? "snoak/imdb-top-250-shows" : "snoak/imdb-top-250-movies"
            return try await mdbList(list, media: media, page: page)
        }
    }

    private func mdbList(_ list: String, media: StudioMedia, page: Int) async throws -> TMDBPage {
        guard let client = MDBListClient.shared else { throw MDBListError.noKey }
        return try await client.titles(list: list, media: media, page: page)
    }

    private static func dateField(_ media: StudioMedia) -> String {
        media == .series ? "first_air_date" : "primary_release_date"
    }

    private static func day(_ date: Date) -> String { date.formatted(.iso8601.year().month().day()) }

    /// The IMDb number and searchable titles of one TMDB title.
    func title(id: Int, media: StudioMedia) async throws -> TMDBTitle {
        let details = try await get(Details.self, "\(media.tmdbPath)/\(id)", [
            "language": "ru-RU", "append_to_response": "external_ids,translations",
        ])
        let english = details.translations?.translations.first { $0.iso_639_1 == "en" }?.data
        let candidates = [
            details.original_title ?? details.original_name,
            details.title ?? details.name,
            english?.title ?? english?.name,
        ]
        var seen = Set<String>()
        return TMDBTitle(
            imdbNumber: details.external_ids?.imdb_id.flatMap { Int($0.dropFirst(2)) },
            searchTitles: candidates.compactMap { $0 }.filter { !$0.isEmpty && seen.insert($0.lowercased()).inserted },
            releaseDate: details.date,
            title: candidates[1] ?? candidates[0] ?? "",
            originalTitle: candidates[0],
            posterURL: details.poster_path.flatMap { URL(string: "https://image.tmdb.org/t/p/w500\($0)") }
        )
    }

    /// An IMDb number as in IMDb's links, e.g. `tt0111161`.
    static func imdbID(_ number: Int) -> String { String(format: "tt%07ld", number) }

    /// The release or first air date (e.g. `2025-09-29`) of the title with an IMDb number.
    func releaseDate(imdbNumber: Int) async throws -> String? {
        let found = try await get(Found.self, "find/\(Self.imdbID(imdbNumber))", ["external_source": "imdb_id"])
        return (found.movie_results + found.tv_results).compactMap(\.date).first
    }

    private func discover(
        filter: String, ids: [Int], media: StudioMedia, sort: StudioSort, page: Int
    ) async throws -> TMDBPage {
        let date = Self.dateField(media)
        var query = [filter: ids.map(String.init).joined(separator: "|")]
        switch sort {
        case .popular:
            // TMDB's own `popularity` puts daily and licensed shows first; the number of votes doesn't.
            query["sort_by"] = "vote_count.desc"
        case .newest:
            query["sort_by"] = "\(date).desc"
            query["\(date).lte"] = Self.day(.now)
            // Titles nobody has voted for are hardly ever on kino.watch, and there are enough to end the list early.
            query["vote_count.gte"] = "1"
        case .rating:
            query["sort_by"] = "vote_average.desc"
            query["vote_count.gte"] = String(NetflixMovies.minimumRatingVotes)
        }
        return try await list("discover/\(media.tmdbPath)", query, page: page)
    }

    private func list(_ path: String, _ query: [String: String], page: Int) async throws -> TMDBPage {
        let result = try await get(Discover.self, path, query.merging(["page": String(page)]) { $1 })
        return TMDBPage(ids: result.results.map(\.id), hasMore: page < min(result.total_pages, 500))
    }

    private func get<T: Decodable>(_ type: T.Type, _ path: String, _ query: [String: String]) async throws -> T {
        var components = URLComponents(string: "https://api.themoviedb.org/3/\(path)")!
        components.queryItems = query.map { URLQueryItem(name: $0.key, value: $0.value) }
            + [URLQueryItem(name: "api_key", value: apiKey)]
        let (data, response) = try await session.fetch(components.url!)
        let status = response?.statusCode ?? -1
        guard status == 200 else { throw TMDBError.http(status) }
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw TMDBError.unreadable
        }
    }

    private struct Discover: Decodable {
        struct Entry: Decodable { let id: Int }
        let results: [Entry]
        let total_pages: Int
    }

    private struct Found: Decodable {
        let movie_results: [Details]
        let tv_results: [Details]
    }

    private struct Details: Decodable {
        struct ExternalIDs: Decodable { let imdb_id: String? }
        struct Translations: Decodable { let translations: [Translation] }
        struct Translation: Decodable {
            struct Names: Decodable { let title: String?; let name: String? }
            let iso_639_1: String
            let data: Names
        }
        let title: String?
        let name: String?
        let original_title: String?
        let original_name: String?
        let poster_path: String?
        let release_date: String?
        let first_air_date: String?
        var date: String? { release_date?.nilIfEmpty ?? first_air_date?.nilIfEmpty }
        let external_ids: ExternalIDs?
        let translations: Translations?
    }
}

/// The bundled list of Netflix movies, written by `scripts/update-netflix-movies.py`.
enum NetflixMovies {
    private struct Movie: Decodable {
        let id: Int
        let date: String
        let rating: Double
        let votes: Int
    }

    /// Fewest votes for a title to be listed by rating.
    static let minimumRatingVotes = 100

    private static let movies: [Movie]? = Bundle.main.url(forResource: "netflix-movies", withExtension: "json")
        .flatMap { try? Data(contentsOf: $0) }
        .flatMap { try? JSONDecoder().decode([Movie].self, from: $0) }

    static func page(_ page: Int, size: Int, sort: StudioSort) throws -> TMDBPage {
        guard let movies else { throw TMDBError.missingList }
        let sorted = switch sort {
        case .popular: movies.sorted { $0.votes > $1.votes }
        case .newest: movies.sorted { $0.date > $1.date }
        case .rating: movies.filter { $0.votes >= minimumRatingVotes }.sorted { $0.rating > $1.rating }
        }
        return TMDBPage(ids: sorted.dropFirst((page - 1) * size).prefix(size).map(\.id), hasMore: page * size < sorted.count)
    }
}
