import Foundation

/// Errors from MDBList. Messages never include the request URL, which carries the API key.
enum MDBListError: LocalizedError, Equatable {
    case noKey
    case http(Int)
    case unreadable

    var errorDescription: String? {
        switch self {
        case .noKey: "The app was built without an MDBList API key."
        case .http(401), .http(403): "MDBList rejected the API key."
        case .http(429): "MDBList's request limit is used up. Try again later."
        case .http(let code): "MDBList answered with HTTP \(code)."
        case .unreadable: "Couldn't read MDBList's answer."
        }
    }
}

/// Read-only access to MDBList's charts, which identify titles by TMDB id. Uses its own session, so kino.watch
/// cookies and headers are never sent there.
struct MDBListClient: Sendable {
    /// `nil` when the app was built without `MDBLIST_API_KEY`.
    static let shared = AppConfig.mdbListAPIKey.map { MDBListClient(apiKey: $0) }

    private static let pageSize = 20
    private let apiKey: String
    private let session: URLSession

    init(apiKey: String) {
        self.apiKey = apiKey
        session = .withoutCookies()
    }

    /// Lists the series or movies of one list, in its order.
    /// - Parameters:
    ///   - list: The list's owner and name, e.g. `official/moviemeter`.
    ///   - page: 1-based page number.
    func titles(list: String, media: StudioMedia, page: Int) async throws -> TMDBPage {
        var components = URLComponents(string: "https://api.mdblist.com/lists/\(list)/items")!
        components.queryItems = [
            URLQueryItem(name: "mediatype", value: media == .series ? "show" : "movie"),
            URLQueryItem(name: "limit", value: String(Self.pageSize)),
            URLQueryItem(name: "offset", value: String((page - 1) * Self.pageSize)),
            URLQueryItem(name: "apikey", value: apiKey),
        ]
        let (data, response) = try await session.fetch(components.url!)
        guard response?.statusCode == 200 else { throw MDBListError.http(response?.statusCode ?? -1) }
        guard let items = try? JSONDecoder().decode(Items.self, from: data) else { throw MDBListError.unreadable }
        return TMDBPage(
            ids: (media == .series ? items.shows : items.movies).compactMap(\.id),
            hasMore: response?.value(forHTTPHeaderField: "X-Has-More") == "true"
        )
    }

    private struct Items: Decodable {
        struct Entry: Decodable { let id: Int? }
        let movies: [Entry]
        let shows: [Entry]
    }
}
