import Observation
import SwiftUI

/// Loads the Home shelves in parallel; each shelf fails on its own.
@MainActor
@Observable
final class HomeModel {
    struct ShelfSpec: Identifiable, Hashable {
        let title: String
        let path: String
        var id: String { path }
    }

    let shelves: [ShelfSpec]
    private(set) var states: [String: ShelfState] = [:]
    private(set) var hasLoaded = false
    @ObservationIgnored private let repository: any KinoRepository
    @ObservationIgnored private let watchlistPath: String

    init(username: String, repository: any KinoRepository = Services.repository) {
        self.repository = repository
        watchlistPath = "/watchlist/\(username)"
        shelves = [
            ShelfSpec(title: "Watching", path: "/watchlist/\(username)"),
            ShelfSpec(title: "New Episodes", path: "/media/new-serial-episodes"),
            ShelfSpec(title: "Recently Watched", path: "/history"),
            ShelfSpec(title: "New Releases", path: "/popular"),
            ShelfSpec(title: "Movies", path: "/movie"),
            ShelfSpec(title: "Series", path: "/serial"),
        ]
    }

    func state(for shelf: ShelfSpec) -> ShelfState { states[shelf.path] ?? .loading }

    /// Featured titles: watched shows with new episodes first, then the rest of the watchlist.
    var featured: [CatalogItem] {
        let watching = states[watchlistPath]?.items ?? []
        let fresh = watching.filter { ($0.newEpisodes ?? 0) > 0 }
        return Array((fresh.isEmpty ? watching : fresh).prefix(6))
    }

    /// Whether every shelf failed, leaving nothing to show.
    var hasFailed: Bool {
        hasLoaded && shelves.allSatisfy { if case .failed = state(for: $0) { true } else { false } }
    }

    /// Loads every shelf. A shelf that fails to refresh keeps the titles it already shows.
    func load() async {
        if hasFailed {
            states = [:]
            hasLoaded = false
        }
        // One task per shelf rather than a task group: the group aborted optimized (Release) builds at launch
        // inside Swift concurrency (`completeFuture` → `__cxa_pure_virtual`).
        let repository = repository
        let loads = shelves.map { shelf in
            (shelf.path, Task { () -> ShelfState in
                do {
                    return .loaded(try await repository.catalog(path: shelf.path).items)
                } catch {
                    return .failed
                }
            })
        }
        for (path, task) in loads {
            let state = await task.value
            if case .failed = state, case .loaded = states[path] { continue }
            states[path] = state
        }
        hasLoaded = true
    }
}
