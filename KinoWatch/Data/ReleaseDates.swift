import Foundation

/// Release dates for the poster cards. The site's lists don't carry them, so each title costs a look at its page
/// (for the IMDb number and the year) and one TMDB request, once; the answers are kept on disk.
actor ReleaseDates {
    static let shared = ReleaseDates(tmdb: .shared, repository: Services.repository)

    /// Titles looked up at once; keeps the load on the site low while a grid scrolls.
    private static let maxLookups = 3

    private let tmdb: TMDBClient?
    private let repository: any KinoRepository
    private let file = URL.cachesDirectory.appending(path: "release-dates.json")
    /// `2025-09-29`, or only the year, by kino.watch item id.
    private lazy var dates: [Int: String] = (try? Data(contentsOf: file))
        .flatMap { try? JSONDecoder().decode([Int: String].self, from: $0) } ?? [:]
    /// Years standing in for dates TMDB failed to give; not saved, so the next launch asks again.
    private var provisional: [Int: String] = [:]
    /// Titles without a date or a readable page, skipped until the next launch.
    private var unknown = Set<Int>()
    private var inFlight: [Int: Task<String?, Never>] = [:]
    private var needsSave = false
    private var lookups = 0
    private var waiting: [CheckedContinuation<Void, Never>] = []

    init(tmdb: TMDBClient?, repository: any KinoRepository) {
        self.tmdb = tmdb
        self.repository = repository
    }

    /// The release date of a title, e.g. `2025-09-29` or only `2025`; `nil` when unknown.
    func date(for id: Int) async -> String? {
        if let date = known(id) { return date }
        if unknown.contains(id) { return nil }
        if let task = inFlight[id] { return await task.value }
        await beginLookup()
        defer { endLookup() }
        // While this one waited, another card may have found the date, or this one may have scrolled away.
        if let date = known(id) { return date }
        if Task.isCancelled || unknown.contains(id) { return nil }
        if let task = inFlight[id] { return await task.value }
        // Not tied to the card, so that scrolling away doesn't waste a page already being read.
        let task = Task { await lookUp(id) }
        inFlight[id] = task
        defer { inFlight[id] = nil }
        return await task.value
    }

    /// A date as shown on a card: `2025-09-29` becomes "29 Sep 2025" in the user's format; a year stays as it is.
    static func label(_ date: String) -> String {
        guard let day = try? Date(date, strategy: .iso8601.year().month().day()) else { return date }
        return day.formatted(Date.FormatStyle(date: .abbreviated, time: .omitted, timeZone: .gmt))
    }

    private func known(_ id: Int) -> String? { dates[id] ?? provisional[id] }

    private func lookUp(_ id: Int) async -> String? {
        do {
            let detail = try await repository.item(id: id)
            do {
                if let tmdb, let imdb = detail.imdbNumber, let date = try await tmdb.releaseDate(imdbNumber: imdb) {
                    return remember(date, for: id)
                }
            } catch {
                provisional[id] = detail.year
                return detail.year
            }
            if let year = detail.year { return remember(year, for: id) }
            unknown.insert(id)
        } catch KinoError.http(let code) where code == 403 || code == 404 {
            unknown.insert(id)
        } catch {
            dataLog.debug("release date of \(id) not found: \(error.localizedDescription, privacy: .public)")
        }
        return nil
    }

    private func remember(_ date: String, for id: Int) -> String {
        dates[id] = date
        needsSave = true
        return date
    }

    private func beginLookup() async {
        if lookups < Self.maxLookups {
            lookups += 1
        } else {
            await withCheckedContinuation { waiting.append($0) }
        }
    }

    /// Hands the slot to the next waiting card; the last one out saves.
    private func endLookup() {
        if waiting.isEmpty {
            lookups -= 1
            if lookups == 0, needsSave { save() }
        } else {
            waiting.removeFirst().resume()
        }
    }

    private func save() {
        do {
            try JSONEncoder().encode(dates).write(to: file, options: .atomic)
            needsSave = false
        } catch {
            dataLog.error("release dates not saved: \(error.localizedDescription, privacy: .public)")
        }
    }
}
