import Foundation
import SwiftSoup

/// Parses list pages: poster grids (`a.kp-poster`) and row lists (`div.kp-item-row`, used by search and history).
enum CatalogParser {
    static func parse(_ html: String) throws -> CatalogPage {
        let doc = try SwiftSoup.parse(html, AppConfig.baseURL.absoluteString)
        var items: [CatalogItem] = []
        var seen = Set<Int>()
        for element in try doc.select("a.kp-poster, div.kp-item-row") {
            let item = element.hasClass("kp-item-row") ? try row(element) : try poster(element)
            if let item, seen.insert(item.id).inserted { items.append(item) }
        }
        let next = try doc.select(".pagination li.next:not(.disabled) a").first()?.attr("href")
        return CatalogPage(items: items, nextPath: (next?.isEmpty ?? true) ? nil : next)
    }

    private static func poster(_ link: Element) throws -> CatalogItem? {
        let href = try link.attr("href")
        guard let id = SiteParser.itemID(in: href) else { return nil }
        return CatalogItem(
            id: id,
            path: href,
            title: try text(link, ".kp-poster-title") ?? "—",
            originalTitle: try text(link, ".kp-poster-sub"),
            posterURL: try image(link),
            newEpisodes: try text(link, ".kp-badge").flatMap(Int.init),
            flags: try link.select(".kp-flag").map { try $0.text() },
            typeLabel: nil,
            plot: nil,
            isWatched: !(try link.select(".kp-watched").isEmpty()),
            imdbRating: try rating(link, "kp-mark-imdb"),
            kinopoiskRating: try rating(link, "kp-mark-kinopoisk")
        )
    }

    private static func row(_ row: Element) throws -> CatalogItem? {
        guard let link = try row.select("a.kp-item-row-poster").first() ?? row.select("a[href*=/item/view/]").first() else {
            return nil
        }
        let href = try link.attr("href")
        guard let id = SiteParser.itemID(in: href) else { return nil }
        return CatalogItem(
            id: id,
            path: href,
            title: try text(row, ".kp-item-row-name") ?? "—",
            originalTitle: try text(row, ".kp-item-row-sub"),
            posterURL: try image(link),
            newEpisodes: nil,
            flags: try link.select(".kp-flag").map { try $0.text() },
            typeLabel: try text(row, ".kp-type"),
            plot: try text(row, ".kp-item-row-plot"),
            isWatched: row.hasClass("is-watched"),
            imdbRating: try rating(row, "kp-mark-imdb"),
            kinopoiskRating: try rating(row, "kp-mark-kinopoisk")
        )
    }

    /// The score in a `.kp-rating-pill` marked with `markClass` (e.g. "8.1"); `nil` when absent or zero.
    private static func rating(_ element: Element, _ markClass: String) throws -> String? {
        guard let pill = try element.select(".kp-rating-pill:has(.\(markClass))").first() else { return nil }
        let value = try pill.text()
            .replacingOccurrences(of: "IMDb", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: ",", with: ".")
        guard let number = Double(value), number > 0 else { return nil }
        return String(format: "%.1f", number)
    }

    static func text(_ element: Element, _ selector: String) throws -> String? {
        guard let value = try element.select(selector).first()?.text() else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    static func image(_ element: Element) throws -> URL? {
        guard let img = try element.select("img").first() else { return nil }
        for attribute in ["src", "data-src"] {
            let value = try img.absUrl(attribute)
            if !value.isEmpty, let url = URL(string: value) { return url }
        }
        return nil
    }
}

/// Parses `/favorites`: one `.kp-selection` card per bookmark folder.
enum FolderParser {
    static func parse(_ html: String) throws -> [BookmarkFolder] {
        let doc = try SwiftSoup.parse(html, AppConfig.baseURL.absoluteString)
        return try doc.select(".kp-selection").compactMap { card in
            guard let link = try card.select("a.kp-poster").first(),
                  let id = SiteParser.firstCapture(#"[?&]id=(\d+)"#, in: try link.attr("href")).flatMap(Int.init)
            else { return nil }
            let count = try CatalogParser.text(card, ".kp-rating-pill")
                .map { $0.filter(\.isNumber) }
                .flatMap(Int.init)
            return BookmarkFolder(id: id, title: try CatalogParser.text(card, ".kp-poster-title") ?? "Folder \(id)", count: count)
        }
    }
}
