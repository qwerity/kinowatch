import Foundation
import OSLog

/// Everything the UI needs from kino.watch. The current implementation reads the website
/// with the signed-in session; an official-API implementation can replace it without UI changes.
protocol KinoRepository: Sendable {
    func username() async throws -> String
    func catalog(path: String) async throws -> CatalogPage
    func search(_ query: String) async throws -> CatalogPage
    func item(id: Int) async throws -> ItemDetail
    /// Fresh videos for a season (`0` for movies). Manifest URLs are tokenised, so call this right before playback.
    func episodes(itemId: Int, season: Int) async throws -> [Episode]
    func folders() async throws -> [BookmarkFolder]
    func saveProgress(mediaId: Int, seconds: Int) async throws
    func setWatched(mediaId: Int, watched: Bool) async throws
    func setSeasonWatched(seasonId: Int, watched: Bool) async throws
    func setSubscribed(itemId: Int, subscribed: Bool) async throws
    func toggleFolder(folderId: Int, itemId: Int) async throws
}

enum Services {
    static let repository: any KinoRepository = {
        #if DEBUG
        if ProcessInfo.processInfo.environment["KINO_DEMO"] == "1" { return DemoRepository() }
        #endif
        return WebKinoRepository(client: .shared)
    }()
}

let dataLog = Logger(subsystem: AppConfig.bundleID, category: "data")

/// `KinoRepository` backed by kino.watch pages and the JSON endpoints its own player uses.
struct WebKinoRepository: KinoRepository {
    let client: KinoClient

    func username() async throws -> String {
        let html = try await client.html("/")
        guard let name = SiteParser.username(in: html) else { throw KinoError.parse("your profile") }
        return name
    }

    func catalog(path: String) async throws -> CatalogPage {
        let page = try CatalogParser.parse(try await client.html(path))
        dataLog.debug("catalog \(path, privacy: .public): \(page.items.count) items, next=\(page.nextPath != nil)")
        return page
    }

    func search(_ query: String) async throws -> CatalogPage {
        let page = try CatalogParser.parse(
            try await client.html("/item/search", query: [URLQueryItem(name: "query", value: query)])
        )
        dataLog.debug("search: \(page.items.count) items")
        return page
    }

    func item(id: Int) async throws -> ItemDetail {
        let detail = try ItemDetailParser.parse(try await client.html("/item/view/\(id)"), id: id)
        dataLog.debug("item \(id): seasons=\(detail.seasons.count) playlist=\(detail.playlist.count) info=\(detail.info.count) folders=\(detail.folders.count)")
        return detail
    }

    func episodes(itemId: Int, season: Int) async throws -> [Episode] {
        guard season > 0 else { return try await item(id: itemId).playlist }
        let response = try await client.json(
            SeasonPlaylist.self,
            "/item/playlist",
            query: [URLQueryItem(name: "id", value: String(itemId)), URLQueryItem(name: "season", value: String(season))]
        )
        guard response.success else { throw KinoError.parse("season \(season)") }
        dataLog.debug("playlist \(itemId) s\(season): \(response.episodes.count) episodes")
        return response.episodes
    }

    func folders() async throws -> [BookmarkFolder] {
        let folders = try FolderParser.parse(try await client.html("/favorites"))
        dataLog.debug("folders: \(folders.count)")
        return folders
    }

    func saveProgress(mediaId: Int, seconds: Int) async throws {
        try await client.post("/item/media-marktime", form: [("media_id", String(mediaId)), ("time", String(seconds))])
    }

    func setWatched(mediaId: Int, watched: Bool) async throws {
        try await client.post("/item/update-watching", form: [("media_id", String(mediaId)), ("c", watched ? "1" : "0")])
    }

    func setSeasonWatched(seasonId: Int, watched: Bool) async throws {
        try await client.post("/item/update-watching", form: [("season_id", String(seasonId)), ("c", watched ? "1" : "0")])
    }

    func setSubscribed(itemId: Int, subscribed: Bool) async throws {
        try await client.post(subscribed ? "/watchlist/subscribe/\(itemId)" : "/watchlist/unsubscribe/\(itemId)", form: [])
    }

    func toggleFolder(folderId: Int, itemId: Int) async throws {
        try await client.post("/favorites/change", form: [("id", String(folderId)), ("item_id", String(itemId))])
    }
}
