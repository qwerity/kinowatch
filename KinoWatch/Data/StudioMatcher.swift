import Foundation

/// Finds TMDB titles on kino.watch: searches by title, then confirms the candidate by the IMDb link on its page.
/// Results are kept on disk, as each new title costs a few requests.
actor StudioMatcher {
    private struct Match: Codable {
        /// `nil` when kino.watch doesn't have the title.
        let item: CatalogItem?
        let date: Date

        var isFresh: Bool {
            date.timeIntervalSinceNow > -(item == nil ? 3 : 30) * 86_400
        }
    }

    static let shared = TMDBClient.shared.map { StudioMatcher(tmdb: $0, repository: Services.repository) }

    /// Pages opened per title before giving up; short titles can have many namesakes.
    private static let maxChecks = 4

    private let tmdb: TMDBClient
    private let repository: any KinoRepository
    private let file = URL.cachesDirectory.appending(path: "studio-matches.json")
    private lazy var matches: [String: Match] = (try? Data(contentsOf: file))
        .flatMap { try? JSONDecoder().decode([String: Match].self, from: $0) } ?? [:]

    init(tmdb: TMDBClient, repository: any KinoRepository) {
        self.tmdb = tmdb
        self.repository = repository
    }

    /// The kino.watch items for `ids`, in the same order; titles the site doesn't have are left out.
    func items(for ids: [Int], media: StudioMedia) async throws -> [CatalogItem] {
        let found = try await withThrowingTaskGroup(of: (Int, CatalogItem?).self) { group in
            for (index, id) in ids.enumerated() {
                group.addTask { (index, try await self.item(for: id, media: media)) }
            }
            var found: [Int: CatalogItem] = [:]
            for try await (index, item) in group { found[index] = item }
            return found
        }
        save()
        return ids.indices.compactMap { found[$0] }
    }

    private func item(for id: Int, media: StudioMedia) async throws -> CatalogItem? {
        let key = "\(media.tmdbPath)/\(id)"
        if let match = matches[key], match.isFresh { return match.item }
        let item = try await find(try await tmdb.title(id: id, media: media))
        matches[key] = Match(item: item, date: .now)
        return item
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
                } catch KinoError.http(let code) where code == 403 || code == 404 {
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
        do {
            try JSONEncoder().encode(matches).write(to: file, options: .atomic)
        } catch {
            dataLog.error("studio matches not saved: \(error.localizedDescription, privacy: .public)")
        }
    }
}
