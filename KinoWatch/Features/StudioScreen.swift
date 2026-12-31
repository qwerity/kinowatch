import Observation
import SwiftUI

/// Loads a studio's titles, a few at a time, as they are found on kino.watch. Charts also list the titles it lacks.
@MainActor
@Observable
final class StudioModel {
    /// Titles looked up before the list is updated.
    private static let batchSize = 8
    /// Posters to add per load.
    private static let loadSize = 16
    /// Titles in a row missing from the site after which the rest of the list is skipped.
    private static let maxMisses = 60

    /// What the screen should be showing; each change is one more `load()`.
    struct Request: Hashable {
        var media: StudioMedia
        var sort = StudioSort.newest
        var loads = 1
    }

    let studio: Studio
    private(set) var items: [CatalogItem] = []
    private(set) var isLoading = false
    private(set) var error: String?
    private(set) var isFinished = false
    private(set) var request: Request
    var media: StudioMedia {
        get { request.media }
        set { if newValue != media { restart(Request(media: newValue, sort: sort)) } }
    }
    var sort: StudioSort {
        get { request.sort }
        set { if newValue != sort { restart(Request(media: media, sort: newValue)) } }
    }

    @ObservationIgnored private var pending: [Int] = []
    @ObservationIgnored private var nextPage: Int? = 1
    @ObservationIgnored private var misses = 0
    /// The last request that ran to its end; one cancelled by leaving the screen runs again when it returns.
    @ObservationIgnored private var completed: Request?

    init(studio: Studio) {
        self.studio = studio
        request = Request(media: studio.media.first ?? .series)
    }

    /// Fulfils `request`. Run by the screen's `task(id:)`, which also cancels it.
    func load() async {
        guard completed != request else { return }
        let current = request
        isLoading = true
        error = nil
        do {
            try await loadBatches()
        } catch {
            guard !Task.isCancelled else { return }
            self.error = error.localizedDescription
        }
        guard !Task.isCancelled else { return }
        completed = current
        isLoading = false
    }

    /// The titles found so far as a shelf.
    var shelfState: ShelfState {
        if !items.isEmpty || isFinished { return .loaded(items) }
        return error == nil ? .loading : .failed
    }

    func retry() { request.loads += 1 }

    func loadMore(after item: CatalogItem) {
        if item.id == items.last?.id, !isLoading, !isFinished { request.loads += 1 }
    }

    private func restart(_ newRequest: Request) {
        items = []
        pending = []
        nextPage = 1
        misses = 0
        error = nil
        isFinished = false
        isLoading = true
        request = newRequest
    }

    private func loadBatches() async throws {
        guard let tmdb = TMDBClient.shared, let matcher = StudioMatcher.shared, let source = studio.source(for: media) else {
            isFinished = true
            return
        }
        let target = items.count + Self.loadSize
        while items.count < target {
            if pending.isEmpty {
                guard let page = nextPage, misses < Self.maxMisses else {
                    isFinished = true
                    return
                }
                let result = try await tmdb.titles(source, media: media, sort: sort, page: page)
                try Task.checkCancellation()
                pending = result.ids
                nextPage = result.hasMore ? page + 1 : nil
                continue
            }
            let batch = Array(pending.prefix(Self.batchSize))
            let found = try await matcher.items(for: batch, media: media).filter { studio.isChart || $0.isAvailable }
            try Task.checkCancellation()
            pending.removeFirst(batch.count)
            misses = found.isEmpty ? misses + batch.count : 0
            let known = Set(items.map(\.id))
            items += found.filter { !known.contains($0.id) }
        }
    }
}

/// A studio's series or movies that kino.watch has, or a chart's, with those it lacks marked.
struct StudioScreen: View {
    @State private var model: StudioModel

    init(studio: Studio) {
        _model = State(initialValue: StudioModel(studio: studio))
    }

    var body: some View {
        PosterGrid(
            items: model.items,
            isLoading: model.isLoading,
            isLoadingMore: model.isLoading
        ) { model.loadMore(after: $0) }
        .overlay { state }
        .safeAreaInset(edge: .bottom) { loadMoreError }
        .navigationTitle(model.studio.title)
        .task(id: model.request) { await model.load() }
        .toolbar {
            if model.studio.media.count > 1 {
                ToolbarItem(placement: .principal) { mediaPicker }
            }
            if !model.studio.isChart {
                ToolbarItem(placement: .primaryAction) { sortMenu }
            }
        }
    }

    /// Shown under the posters already loaded when the rest of the list couldn't be fetched.
    @ViewBuilder private var loadMoreError: some View {
        if let error = model.error, !model.items.isEmpty {
            HStack(spacing: 12) {
                Text(error).font(.callout)
                Button("Try Again") { model.retry() }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(.regularMaterial, in: .capsule)
            .padding(.bottom, 12)
        }
    }

    private var mediaPicker: some View {
        Picker("Show", selection: $model.media) {
            ForEach(model.studio.media) { Text($0.title).tag($0) }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .fixedSize()
    }

    private var sortMenu: some View {
        Menu {
            Picker("Sort By", selection: $model.sort) {
                ForEach(StudioSort.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.inline)
        } label: {
            Label("Sort: \(model.sort.title)", systemImage: "arrow.up.arrow.down")
        }
        .help("Sort By")
    }

    @ViewBuilder private var state: some View {
        if model.items.isEmpty {
            if let error = model.error {
                ErrorStateView(message: error) { model.retry() }
            } else if model.isFinished {
                ContentUnavailableView("Nothing found on kino.watch", systemImage: "film.stack")
            }
        }
    }
}
