import SwiftUI

/// Home: featured carousel and shelves.
struct HomeScreen: View {
    @State private var model: HomeModel
    #if os(iOS)
    @State private var showAccount = false
    #endif

    init(username: String) {
        _model = State(initialValue: HomeModel(username: username))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 34) {
                if !model.featured.isEmpty {
                    HeroCarousel(items: model.featured)
                } else if !model.hasLoaded {
                    Rectangle().fill(Theme.surface).frame(height: HeroCarousel.height)
                }
                shelves(model.personalShelves)
                if StudioMatcher.shared != nil { TrendingShelves(isReady: model.hasLoaded) }
                shelves(model.catalogShelves)
            }
            .padding(.bottom, 40)
            // Keeps the page full width when no shelf is shown.
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        // Only the hero runs under the top bar; without one the first shelf starts below it.
        .ignoresSafeArea(edges: model.featured.isEmpty && model.hasLoaded ? [] : .top)
        .background(Theme.background)
        .overlay {
            if model.hasFailed {
                ErrorStateView(message: "Couldn't load your titles from kino.watch.") { Task { await model.load() } }
            }
        }
        .refreshable { await model.load() }
        .task { if !model.hasLoaded { await model.load() } }
        #if os(iOS)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { showAccount = true } label: { Label("Account", systemImage: "person.crop.circle") }
            }
        }
        .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
        .sheet(isPresented: $showAccount) { AccountSheet() }
        #endif
    }

    private func shelves(_ shelves: [CatalogRef]) -> some View {
        ForEach(shelves) { shelf in
            let state = model.state(for: shelf)
            if !state.isEmptyResult {
                PosterShelf(title: shelf.title, path: shelf.path, state: state)
            }
        }
    }
}
