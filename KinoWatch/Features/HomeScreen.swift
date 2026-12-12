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
                    Rectangle().fill(Theme.surface).frame(height: 420)
                }
                ForEach(model.shelves) { shelf in
                    let state = model.state(for: shelf)
                    if !state.isEmptyResult {
                        PosterShelf(title: shelf.title, path: shelf.path, state: state)
                    }
                }
            }
            .padding(.bottom, 40)
        }
        .ignoresSafeArea(edges: .top)
        .background(Theme.background)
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
}
