import SwiftUI

/// Root: session gate, then the native tab/sidebar app.
struct ContentView: View {
    @Environment(SessionModel.self) private var session

    var body: some View {
        Group {
            switch session.state {
            case .checking:
                ProgressView()
                    .controlSize(.large)
            case .loggedOut:
                LoginScreen()
            case .failed(let message):
                ErrorStateView(message: message) { Task { await session.restore() } }
            case .loggedIn(let username):
                MainTabs(username: username)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.kinoBackground.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .task { if session.state == .checking { await session.restore() } }
    }
}

/// Tabs on iPhone, sidebar on iPad and Mac.
private struct MainTabs: View {
    let username: String
    @Environment(PlayerModel.self) private var player
    @State private var selection = "home"
    @State private var searchQuery = ""
    #if os(iOS)
    @State private var presenter: PlayerPresenter?
    #else
    @State private var showAccount = false
    #endif
    /// Home navigation. Starts on the page of the last title left unfinished; in debug builds
    /// `KINO_OPEN_ITEM=<id>` opens that title instead.
    @State private var homePath: NavigationPath = {
        #if DEBUG
        if let id = ProcessInfo.processInfo.environment["KINO_OPEN_ITEM"].flatMap(Int.init) {
            return NavigationPath([ItemRef(id: id, title: "", posterURL: nil)])
        }
        #endif
        return NavigationPath(LastPlayed.load().map { [$0] } ?? [])
    }()
    /// Per-tab stack identities; bumping one rebuilds that tab's stack at its root page.
    @State private var stackIDs: [String: Int] = [:]
    /// Tabs whose root page is on screen, i.e. nothing is pushed over it. Not observed: it is only read when the
    /// sidebar is clicked, so keeping it current needn't re-render the tabs.
    @State private var tabsAtRoot = TabsAtRoot()

    var body: some View {
        TabView(selection: $selection) {
            Tab("Home", systemImage: "play.house", value: "home") {
                stack("home", path: $homePath) { HomeScreen(username: username) }
            }
            Tab("Watching", systemImage: "eye", value: "watching") {
                stack("watching") { CatalogScreen(title: "Watching", path: "/watchlist/\(username)") }
            }
            #if os(macOS)
            if StudioMatcher.shared != nil {
                TabSection("Discover") {
                    ForEach(Chart.available) { chart in
                        Tab(chart.title, systemImage: chart.icon, value: "chart/\(chart.id)") {
                            stack("chart/\(chart.id)") { StudioScreen(studio: chart.studio) }
                        }
                    }
                }
            }
            TabSection("Browse") {
                ForEach(BrowseScreen.categories) { catalogTab($0) }
            }
            if StudioMatcher.shared != nil {
                TabSection("Productions") {
                    ForEach(StudioGroup.all) { group in
                        Tab(group.title, systemImage: group.icon, value: "studios/\(group.id)") {
                            stack("studios/\(group.id)") { StudiosScreen(group: group) }
                        }
                    }
                }
            }
            #else
            Tab("Browse", systemImage: "square.grid.2x2", value: "browse") {
                stack("browse") { BrowseScreen() }
            }
            #endif
            Tab("Bookmarks", systemImage: "bookmark", value: "bookmarks") {
                stack("bookmarks") { BookmarksScreen() }
            }
            #if os(macOS)
            catalogTab(BrowseScreen.history)
            #else
            Tab(value: "search", role: .search) {
                stack("search") { SearchScreen(query: $searchQuery) }
            }
            #endif
        }
        .tabViewStyle(.sidebarAdaptable)
        #if os(macOS)
        // One toolbar field serves every tab; a new page starts without the previous page's search.
        .onChange(of: selection) { searchQuery = "" }
        // The sidebar doesn't report a click on the selected entry through `selection`.
        .onSidebarReselect { popToRoot(selection) }
        .tabViewSidebarBottomBar {
            Button { showAccount = true } label: {
                Label(username, systemImage: "person.crop.circle")
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
        }
        .sheet(isPresented: $showAccount) { AccountSheet() }
        .overlay {
            Group {
                if player.isActive {
                    PlayerOverlay().transition(.opacity)
                }
            }
            .animation(.easeInOut(duration: 0.2), value: player.isActive)
        }
        .toolbar(player.isActive ? .hidden : .automatic, for: .windowToolbar)
        #else
        .tabBarMinimizeBehavior(.onScrollDown)
        .onChange(of: player.presentationToken) { presentPlayer() }
        #endif
    }

    /// The navigation stack of the tab `tab`; `path` is an optional external navigation path.
    @ViewBuilder
    private func stack<Content: View>(
        _ tab: String,
        path: Binding<NavigationPath>? = nil,
        @ViewBuilder _ content: () -> Content
    ) -> some View {
        let root = content()
            .searchResults($searchQuery)
            // Every page that leads to a title is pushed by value: links to titles do nothing on a page
            // pushed by a `NavigationLink` with its own destination view.
            .navigationDestination(for: ItemRef.self) { ItemDetailScreen(ref: $0).pageSearch() }
            .navigationDestination(for: CatalogRef.self) { CatalogScreen(title: $0.title, path: $0.path) }
            .navigationDestination(for: StudioGroup.self) { StudiosScreen(group: $0) }
            .navigationDestination(for: Studio.self) { StudioScreen(studio: $0) }
            .onAppear { tabsAtRoot.tabs.insert(tab) }
            .onDisappear { tabsAtRoot.tabs.remove(tab) }
        Group {
            if let path {
                NavigationStack(path: path) { root }
            } else {
                NavigationStack { root }
            }
        }
        .toolbarSearch($searchQuery)
        .id(stackIDs[tab, default: 0])
    }

    /// Drops everything pushed on `tab`'s stack, if anything is. Rebuilding the stack covers the tabs
    /// that keep no path; Home's path is cleared too, or it would push its pages back.
    private func popToRoot(_ tab: String) {
        guard !tabsAtRoot.tabs.contains(tab) else { return }
        if tab == "home" { homePath = NavigationPath() }
        stackIDs[tab, default: 0] += 1
    }

    #if os(macOS)
    /// A sidebar entry showing one catalog section.
    private func catalogTab(_ section: BrowseScreen.Section) -> some TabContent<String> {
        Tab(section.title, systemImage: section.icon, value: section.path) {
            stack(section.path) { CatalogScreen(title: section.title, path: section.path) }
        }
    }
    #endif

    #if os(iOS)
    private func presentPlayer() {
        let presenter = presenter ?? PlayerPresenter(model: player)
        self.presenter = presenter
        presenter.present()
    }
    #endif
}

/// The set behind `MainTabs.tabsAtRoot`, a reference so that changing it doesn't invalidate the view.
private final class TabsAtRoot {
    var tabs: Set<String> = []
}

/// Sign-in through the site's own login page; the session is picked up once it leaves `/user/*`.
private struct LoginScreen: View {
    @Environment(SessionModel.self) private var session
    @StateObject private var store = WebViewStore(initialURL: AppConfig.url("/user/login"))

    var body: some View {
        NavigationStack {
            WebScreen(store: store)
                .navigationTitle("Sign in to kino.watch")
                #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
                #endif
        }
        .onAppear {
            store.onPageFinished = { url in
                guard AppConfig.isInternal(url), !url.path.hasPrefix("/user/") else { return }
                Task { await session.didLogIn() }
            }
        }
    }
}

private extension View {
    /// On the Mac, the window toolbar's always-open search field. Attached per tab stack: on the whole
    /// sidebar TabView it made the Mac open a random sidebar page at launch.
    func toolbarSearch(_ query: Binding<String>) -> some View {
        #if os(macOS)
        searchable(text: query, placement: .toolbar, prompt: "Title or person")
        #else
        self
        #endif
    }

    /// On the Mac, gives a pushed page its own toolbar search. The text isn't shared with the tab's root page, so a
    /// title opened from the results starts with an empty field instead of being covered by them.
    func pageSearch() -> some View {
        #if os(macOS)
        modifier(PageSearch())
        #else
        self
        #endif
    }

    /// On the Mac, covers the on-screen tab's page with results while the window toolbar's search field has text.
    func searchResults(_ query: Binding<String>) -> some View {
        #if os(macOS)
        modifier(SearchResultsOverlay(query: query))
        #else
        self
        #endif
    }
}

#if os(macOS)
/// Search for one pushed page; see `pageSearch()`.
private struct PageSearch: ViewModifier {
    @State private var query = ""

    func body(content: Content) -> some View {
        content
            .searchResults($query)
            .toolbarSearch($query)
    }
}

/// Shows search results only while its page is on screen. Visited tabs stay alive, so this avoids one search per
/// tab; it tracks visibility rather than the tab selection, which macOS can restore without updating the binding.
private struct SearchResultsOverlay: ViewModifier {
    @Binding var query: String
    @State private var isVisible = false

    func body(content: Content) -> some View {
        content
            .onAppear { isVisible = true }
            .onDisappear { isVisible = false }
            .overlay {
                if isVisible, !query.isEmpty {
                    SearchScreen(query: $query)
                }
            }
    }
}
#endif
