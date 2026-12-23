import Foundation

/// Release dates for the poster cards. The site's lists don't carry them, so each title costs a look at its page
/// (for the IMDb number and the year) and one TMDB request, once; the answers are kept on disk.
actor ReleaseDates {
    private struct Answer: Codable {
        /// `2025-09-29`, only the year, or `nil` when neither is known.
        let date: String?
        let checked: Date

        /// Full dates are kept; for the rest TMDB is asked again after a few days.
        var isFresh: Bool { (date?.count ?? 0) > 4 || checked.timeIntervalSinceNow > -3 * 86_400 }
    }

    static let shared = ReleaseDates(tmdb: .shared, repository: Services.repository)

    /// Titles looked up at once; keeps the load on the site low while a grid scrolls.
    private static let maxLookups = 3

    private let tmdb: TMDBClient?
    private let repository: any KinoRepository
    private let file = URL.cachesDirectory.appending(path: "release-dates.json")
    /// By kino.watch item id.
    private lazy var answers: [Int: Answer] = (try? Data(contentsOf: file))
        .flatMap { try? JSONDecoder().decode([Int: Answer].self, from: $0) } ?? [:]
    /// This launch's lookups, running or done, so that each title is looked up once; removed to allow a retry.
    private var tasks: [Int: Task<String?, Never>] = [:]
    private var needsSave = false
    private var lookups = 0
    private var waiting: [CheckedContinuation<Void, Never>] = []

    init(tmdb: TMDBClient?, repository: any KinoRepository) {
        self.tmdb = tmdb
        self.repository = repository
    }

    /// The release date of a title, e.g. `2025-09-29` or only `2025`; `nil` when unknown.
    func date(for id: Int) async -> String? {
        if let answer = answers[id], answer.isFresh { return answer.date }
        if let task = tasks[id] { return await task.value }
        await beginLookup()
        defer { endLookup() }
        // While this one waited, it may have scrolled away, or another card may have started the lookup.
        if Task.isCancelled { return nil }
        if let task = tasks[id] { return await task.value }
        // Not tied to the card, so that scrolling away doesn't waste a page already being read.
        let task = Task { await lookUp(id) }
        tasks[id] = task
        return await task.value
    }

    /// A date as shown on a card: `2025-09-29` becomes "29 Sep 2025" in the user's format; a year stays as it is.
    static func label(_ date: String) -> String {
        guard let day = try? Date(date, strategy: .iso8601.year().month().day()) else { return date }
        return day.formatted(Date.FormatStyle(date: .abbreviated, time: .omitted, timeZone: .gmt))
    }

    private func lookUp(_ id: Int) async -> String? {
        var date: String?
        do {
            let detail = try await repository.item(id: id)
            date = detail.year
            if let tmdb, let imdb = detail.imdbNumber, let full = try? await tmdb.releaseDate(imdbNumber: imdb) {
                date = full
            }
        } catch let error as KinoError where error.isPageUnavailable {
            // Remembered as a title without a date.
        } catch {
            dataLog.debug("release date of \(id) not found: \(error.localizedDescription, privacy: .public)")
            tasks[id] = nil
            return answers[id]?.date
        }
        answers[id] = Answer(date: date, checked: .now)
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
            try JSONEncoder().encode(answers).write(to: file, options: .atomic)
            needsSave = false
        } catch {
            dataLog.error("release dates not saved: \(error.localizedDescription, privacy: .public)")
        }
    }
}
