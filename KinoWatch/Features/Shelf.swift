import SwiftUI

/// A titled, horizontally scrolling row of posters with "See All".
struct PosterShelf: View {
    let title: String
    var path: String?
    var studio: Studio?
    let state: ShelfState

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: title, path: path, studio: studio)
            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: 14) {
                    switch state {
                    case .loading:
                        ForEach(0..<8, id: \.self) { _ in PosterSkeleton(width: Theme.posterWidth) }
                    case .loaded(let items):
                        ForEach(items) { item in
                            PosterLink(item: item, width: Theme.posterWidth)
                        }
                    case .failed:
                        EmptyView()
                    }
                }
                .scrollTargetLayout()
                .padding(.vertical, 6)
            }
            .contentMargins(.horizontal, Theme.pagePadding, for: .scrollContent)
            .scrollTargetBehavior(.viewAligned)
            .scrollIndicators(.hidden)
        }
    }
}

/// This week's trending movies and series; those kino.watch lacks are marked.
struct TrendingShelves: View {
    /// Whether Home's own shelves are done; the lookups wait for them, as each new title costs the site a few requests.
    let isReady: Bool
    @State private var models = [
        StudioModel(studio: Studio(title: "Trending Movies", movies: .chart(.trending))),
        StudioModel(studio: Studio(title: "Trending Series", series: .chart(.trending))),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 34) {
            ForEach(models, id: \.studio) { model in
                if !model.shelfState.isEmptyResult {
                    PosterShelf(title: model.studio.title, studio: model.studio, state: model.shelfState)
                }
            }
        }
        .task(id: isReady) {
            guard isReady else { return }
            for model in models { await model.load() }
        }
    }
}

/// Load state of one shelf.
enum ShelfState {
    case loading
    case loaded([CatalogItem])
    case failed

    var items: [CatalogItem] {
        if case .loaded(let items) = self { return items }
        return []
    }

    var isEmptyResult: Bool {
        switch self {
        case .loaded(let items): items.isEmpty
        case .failed: true
        case .loading: false
        }
    }
}
