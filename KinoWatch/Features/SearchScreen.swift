import SwiftUI

/// Native search over `/item/search`. The query is owned by the caller: on the Mac it is the window toolbar's
/// search field; on iOS this screen shows its own field.
struct SearchScreen: View {
    @Binding var query: String
    @State private var results: [CatalogItem] = []
    @State private var error: String?
    @State private var isSearching = false
    @State private var searchedQuery = ""

    var body: some View {
        PosterGrid(items: results)
            .overlay { state }
            .background(Theme.background)
            .navigationTitle("Search")
            #if os(iOS)
            .searchable(text: $query, prompt: "Title or person")
            #endif
            .task(id: query) {
                try? await Task.sleep(for: .milliseconds(500))
                guard !Task.isCancelled else { return }
                await search()
            }
    }

    @ViewBuilder private var state: some View {
        if results.isEmpty {
            if isSearching {
                ProgressView()
            } else if let error {
                ErrorStateView(message: error) { Task { await search() } }
            } else if !searchedQuery.isEmpty {
                ContentUnavailableView.search(text: searchedQuery)
            } else {
                ContentUnavailableView("Search kino.watch", systemImage: "magnifyingglass", description: Text("Movies, series and people."))
            }
        }
    }

    private func search() async {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.count >= 2 else {
            results = []
            searchedQuery = ""
            error = nil
            return
        }
        guard text != searchedQuery || error != nil else { return }
        isSearching = true
        defer { isSearching = false }
        do {
            results = try await Services.repository.search(text).items
            searchedQuery = text
            error = nil
        } catch is CancellationError {
            return
        } catch {
            results = []
            self.error = error.localizedDescription
        }
    }
}
