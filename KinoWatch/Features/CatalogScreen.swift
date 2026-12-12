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
    @ObservationIgnored private var nextPath: String?
    @ObservationIgnored private let repository: any KinoRepository
    let path: String

    init(path: String, repository: any KinoRepository = Services.repository) {
        self.path = path
        self.repository = repository
    }

    func reload() async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            let page = try await repository.catalog(path: path)
            items = page.items
            nextPath = page.nextPath
            error = nil
        } catch is CancellationError {
            return
        } catch {
            self.error = error.localizedDescription
        }
        hasLoaded = true
    }

    func loadMore(after item: CatalogItem) async {
        guard item.id == items.last?.id, let next = nextPath, !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            let page = try await repository.catalog(path: next)
            let known = Set(items.map(\.id))
            items += page.items.filter { !known.contains($0.id) }
            nextPath = page.nextPath
        } catch {
            nextPath = nil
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
        #if os(macOS)
        .toolbar {
            Button { Task { await model.reload() } } label: { Label("Reload", systemImage: "arrow.clockwise") }
                .keyboardShortcut("r")
        }
        #endif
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
            }
            .padding(.horizontal, Theme.pagePadding)
            .padding(.vertical, 16)
        }
        .background(Theme.background)
    }
}
