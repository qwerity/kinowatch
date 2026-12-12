import SwiftUI

/// A titled, horizontally scrolling row of posters with "See All".
struct PosterShelf: View {
    let title: String
    let path: String
    let state: ShelfState

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: title, destination: CatalogScreen(title: title, path: path))
            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: 14) {
                    switch state {
                    case .loading:
                        ForEach(0..<8, id: \.self) { _ in PosterSkeleton(width: Theme.posterWidth) }
                    case .loaded(let items):
                        ForEach(items) { item in
                            NavigationLink(value: item.ref) {
                                PosterCard(item: item, width: Theme.posterWidth)
                            }
                            .buttonStyle(.plain)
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
