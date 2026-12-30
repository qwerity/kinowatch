import Foundation
import SwiftSoup

/// Parses a title page (`/item/view/{id}`): header, plot, info list, controls state and the player JSON.
enum ItemDetailParser {
    static func parse(_ html: String, id: Int) throws -> ItemDetail {
        let doc = try SwiftSoup.parse(html, AppConfig.baseURL.absoluteString)
        guard let title = try CatalogParser.text(doc, "h1") else { throw KinoError.parse("the title page") }

        let playlist = ScriptValue.decode(LossyArray<Episode>.self, "PLAYER_PLAYLIST", in: html)?.elements ?? []
        let seasons = ScriptValue.decode(LossyArray<Season>.self, "PLAYER_SEASONS", in: html)?.elements ?? []
        let currentSeason = ScriptValue.raw("PLAYER_CURRENT_SEASON", in: html).flatMap { Int($0) }
        let startIndex = ScriptValue.raw("PLAYER_START_INDEX", in: html).flatMap { Int($0) } ?? 0

        return ItemDetail(
            id: id,
            title: title,
            originalTitle: try CatalogParser.text(doc, ".kp-head-orig"),
            posterURL: try doc.select("img.kp-cover").first().flatMap { URL(string: try $0.absUrl("src")) },
            plot: try CatalogParser.text(doc, ".tab-content .tab-pane.active"),
            chips: try doc.select(".kp-head-titles .kp-chip").map { try $0.text() },
            info: try info(doc),
            seasons: seasons,
            currentSeason: currentSeason ?? playlist.first?.season,
            playlist: playlist,
            startIndex: min(max(startIndex, 0), max(playlist.count - 1, 0)),
            isSubscribed: try doc.select("[data-kp-watchlist]").first().map { try $0.attr("data-subscribed") == "1" },
            folders: try folders(doc),
            imdbNumber: try doc.select("a[href*=imdb.com/title/]").first()
                .flatMap { SiteParser.firstCapture(#"/title/tt(\d+)"#, in: try $0.attr("href")) }
                .flatMap(Int.init),
            trailerURL: try doc.select("#kpTrailer source[src]").first().flatMap { URL(string: try $0.absUrl("src")) }
        )
    }

    private static func info(_ doc: Document) throws -> [InfoRow] {
        try doc.select("dl.kp-dl > div").compactMap { row in
            guard let label = try CatalogParser.text(row, "dt"), let value = try CatalogParser.text(row, "dd") else {
                return nil
            }
            return InfoRow(label: label, value: value)
        }
    }

    private static func folders(_ doc: Document) throws -> [FolderMembership] {
        try doc.select("[data-kp-fav]").compactMap { button in
            guard let id = Int(try button.attr("data-kp-fav")) else { return nil }
            let title = try button.text().trimmingCharacters(in: .whitespacesAndNewlines)
            return FolderMembership(id: id, title: title, isMember: !(try button.select(".bi-check-square").isEmpty()))
        }
    }
}
