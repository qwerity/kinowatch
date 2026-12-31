import Foundation

/// Finds TMDB titles on kino.watch: searches by title, then confirms the candidate by the IMDb link on its page.
/// Results are kept on disk, as each new title costs a few requests.
actor StudioMatcher {
    private struct Match: Codable {
        /// The title on kino.watch, or as TMDB describes it when the site doesn't have it; earlier versions of the app
        /// saved `nil` for the latter.
        let item: CatalogItem?
        let date: Date

        var isFresh: Bool {
            date.timeIntervalSinceNow > -(item?.isAvailable == true ? 30 : 3) * 86_400
        }
    }

    /// `nil` without a TMDB key, and for sample data, whose misses would be kept for the real site.
    static let shared = Services.repository is WebKinoRepository
        ? TMDBClient.shared.map { StudioMatcher(tmdb: $0, repository: Services.repository) } : nil

    /// Pages opened per title before giving up; short titles can have many namesakes.
    private static let maxChecks = 4
    /// Titles looked up at once; the site may block a connection that sends it too much.
    private static let maxLookups = 3

    private let tmdb: TMDBClient
    private let repository: any KinoRepository
    private let file = URL.cachesDirectory.appending(path: "studio-matches.json")
    private lazy var matches: [String: Match] = (try? Data(contentsOf: file))
        .flatMap { try? JSONDecoder().decode([String: Match].self, from: $0) } ?? [:]
    private var needsSave = false

    init(tmdb: TMDBClient, repository: any KinoRepository) {
        self.tmdb = tmdb
        self.repository = repository
    }

    /// The titles for `ids`, in the same order; those the site doesn't have come with an `externalURL`.
    func items(for ids: [Int], media: StudioMedia) async throws -> [CatalogItem] {
        defer { save() }
        let found = try await withThrowingTaskGroup(of: (Int, CatalogItem).self) { group in
            var found: [Int: CatalogItem] = [:]
            for (index, id) in ids.enumerated() {
                if index >= Self.maxLookups, let (done, item) = try await group.next() { found[done] = item }
                group.addTask { (index, try await self.item(for: id, media: media)) }
            }
            for try await (index, item) in group { found[index] = item }
            return found
        }
        return ids.indices.compactMap { found[$0] }
    }

    private func item(for id: Int, media: StudioMedia) async throws -> CatalogItem {
        let key = "\(media.tmdbPath)/\(id)"
        let saved = matches[key].flatMap { $0.isFresh ? $0 : nil }
        if let item = saved?.item { return item }
        let title = try await tmdb.title(id: id, media: media)
        // A fresh match without an item is a known miss that only lacks its description.
        let found = saved == nil ? try await find(title) : nil
        let item = found ?? Self.missing(title, id: id, key: key)
        matches[key] = Match(item: item, date: saved?.date ?? .now)
        needsSave = true
        return item
    }

    /// A title kino.watch doesn't have, as TMDB describes it.
    private static func missing(_ title: TMDBTitle, id: Int, key: String) -> CatalogItem {
        let page = title.imdbNumber.map { "https://www.imdb.com/title/\(TMDBClient.imdbID($0))/" }
            ?? "https://www.themoviedb.org/\(key)"
        return CatalogItem(
            id: -id, path: "", title: title.title, originalTitle: title.originalTitle, posterURL: title.posterURL,
            newEpisodes: nil, flags: [], typeLabel: nil, plot: nil, isWatched: false, imdbRating: nil,
            kinopoiskRating: nil, releaseDate: title.releaseDate, externalURL: URL(string: page)
        )
    }

    private func find(_ title: TMDBTitle) async throws -> CatalogItem? {
        guard let imdb = title.imdbNumber else { return nil }
        let names = Set(title.searchTitles.map(Self.normalized))
        var checked = Set<Int>()
        for query in title.searchTitles.flatMap(Self.spellings) {
            let results = try await repository.search(query).items.filter { !checked.contains($0.id) }
            let exact = results.filter {
                names.contains(Self.normalized($0.title)) || names.contains(Self.normalized($0.originalTitle ?? ""))
            }
            // Without an exact title only the site's best guess is worth opening.
            for candidate in exact.isEmpty ? Array(results.prefix(1)) : exact {
                guard checked.count < Self.maxChecks else { return nil }
                checked.insert(candidate.id)
                do {
                    if try await repository.item(id: candidate.id).imdbNumber == imdb {
                        return Self.listed(candidate, releaseDate: title.releaseDate)
                    }
                } catch let error as KinoError where error.isPageUnavailable {
                    // The site refuses some of the pages its search lists; that rules out one candidate, not the list.
                    continue
                }
            }
        }
        return nil
    }

    /// The site's search treats "and" and "&" as different words.
    private static func spellings(_ title: String) -> [String] {
        let ampersand = title.replacingOccurrences(of: " and ", with: " & ", options: .caseInsensitive)
        return ampersand == title ? [title] : [title, ampersand]
    }

    private static func normalized(_ title: String) -> String {
        title.lowercased()
            .replacingOccurrences(of: "&", with: " and ")
            .replacingOccurrences(of: "ё", with: "е")
            .split { !$0.isLetter && !$0.isNumber }
            .joined(separator: " ")
    }

    /// `item` with its release date and without its watched mark, which would go stale on disk.
    private static func listed(_ item: CatalogItem, releaseDate: String?) -> CatalogItem {
        CatalogItem(
            id: item.id, path: item.path, title: item.title, originalTitle: item.originalTitle,
            posterURL: item.posterURL, newEpisodes: nil, flags: item.flags, typeLabel: item.typeLabel, plot: nil,
            isWatched: false, imdbRating: item.imdbRating, kinopoiskRating: item.kinopoiskRating,
            releaseDate: releaseDate
        )
    }

    private func save() {
        guard needsSave else { return }
        do {
            try JSONEncoder().encode(matches).write(to: file, options: .atomic)
            needsSave = false
        } catch {
            dataLog.error("studio matches not saved: \(error.localizedDescription, privacy: .public)")
        }
    }
}
