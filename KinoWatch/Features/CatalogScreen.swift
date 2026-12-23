import Observation
import SwiftUI

/// Loads a paginated site list page by page.
@MainActor
@Observable
final class CatalogModel {
    private(set) var items: [CatalogItem] = []
    private(set) var isLoading = false
    private(set) var error: String?
    private(set) var hasLoaded = false
    private(set) var sort = CatalogSort.default
    @ObservationIgnored private var nextPath: String?
    @ObservationIgnored private let repository: any KinoRepository
    /// Bumped on every sort change so responses for the previous order are dropped.
    @ObservationIgnored private var generation = 0
    let path: String
    let sortOptions: [CatalogSort]

    init(path: String, repository: any KinoRepository = Services.repository) {
        self.path = path
        self.repository = repository
        sortOptions = CatalogSort.options(for: path)
    }

    func reload() async {
        guard !isLoading else { return }
        let current = generation
        isLoading = true
        defer { if current == generation { isLoading = false } }
        do {
            let page = try await repository.catalog(path: sort.applied(to: path))
            guard current == generation else { return }
            items = page.items
            nextPath = page.nextPath
            error = nil
        } catch is CancellationError {
            return
        } catch {
            guard current == generation else { return }
            self.error = error.localizedDescription
        }
        hasLoaded = true
    }

    /// Switches the order and reloads from the first page.
    func setSort(_ newSort: CatalogSort) async {
        guard newSort != sort else { return }
        generation += 1
        sort = newSort
        items = []
        nextPath = nil
        error = nil
        hasLoaded = false
        isLoading = false
        await reload()
    }

    func loadMore(after item: CatalogItem) async {
        guard item.id == items.last?.id, let next = nextPath, !isLoading else { return }
        let current = generation
        isLoading = true
        defer { if current == generation { isLoading = false } }
        do {
            let page = try await repository.catalog(path: next)
            guard current == generation else { return }
            let known = Set(items.map(\.id))
            items += page.items.filter { !known.contains($0.id) }
            nextPath = page.nextPath
        } catch {
            if current == generation { nextPath = nil }
        }
    }
}

/// A poster grid for any list page (watchlist, categories, history, bookmark folders).
struct CatalogScreen: View {
    let title: String
    @State private var model: CatalogModel

    init(title: String, path: String) {
        self.title = title
        _model = State(initialValue: CatalogModel(path: path))
    }

    var body: some View {
        PosterGrid(items: model.items, isLoading: !model.hasLoaded && model.error == nil) { item in
            Task { await model.loadMore(after: item) }
        }
        .overlay { state }
        .navigationTitle(title)
        .refreshable { await model.reload() }
        .task { if !model.hasLoaded { await model.reload() } }
        .toolbar {
            if !model.sortOptions.isEmpty {
                ToolbarItem(placement: .primaryAction) { sortMenu }
            }
            #if os(macOS)
            ToolbarItem(placement: .primaryAction) {
                Button { Task { await model.reload() } } label: { Label("Reload", systemImage: "arrow.clockwise") }
                    .keyboardShortcut("r")
            }
            #endif
        }
    }

    private var sortMenu: some View {
        Menu {
            Picker("Sort By", selection: Binding(
                get: { model.sort },
                set: { newSort in Task { await model.setSort(newSort) } }
            )) {
                ForEach(model.sortOptions) { Text($0.title).tag($0) }
            }
            .pickerStyle(.inline)
        } label: {
            Label("Sort: \(model.sort.title)", systemImage: "arrow.up.arrow.down")
        }
        .help("Sort By")
    }

    @ViewBuilder private var state: some View {
        if model.items.isEmpty && model.hasLoaded {
            if let error = model.error {
                ErrorStateView(message: error) { Task { await model.reload() } }
            } else {
                ContentUnavailableView("Nothing here yet", systemImage: "film.stack")
            }
        }
    }
}

/// Adaptive poster grid that links to the title screen.
struct PosterGrid: View {
    let items: [CatalogItem]
    var isLoading = false
    /// Shows placeholders after the last item while more are being fetched.
    var isLoadingMore = false
    var onAppear: (CatalogItem) -> Void = { _ in }

    private let columns = [
        GridItem(.adaptive(minimum: Theme.posterWidth, maximum: Theme.posterWidth * 1.35), spacing: 16, alignment: .top)
    ]

    var body: some View {
        ScrollView {
            LazyVGrid(columns: columns, spacing: 24) {
                if isLoading && items.isEmpty {
                    ForEach(0..<18, id: \.self) { _ in PosterSkeleton() }
                }
                ForEach(items) { item in
                    NavigationLink(value: item.ref) {
                        PosterCard(item: item)
                    }
                    .buttonStyle(.plain)
                    .onAppear { onAppear(item) }
                }
                if isLoadingMore && !items.isEmpty {
                    ForEach(0..<4, id: \.self) { _ in PosterSkeleton() }
                }
            }
            .padding(.horizontal, Theme.pagePadding)
            .padding(.vertical, 16)
        }
        .background(Theme.background)
    }
}
