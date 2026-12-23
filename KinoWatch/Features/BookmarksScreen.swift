import SwiftUI

/// Bookmark folders ("Закладки") as tiles, each opening its poster grid.
struct BookmarksScreen: View {
    @State private var folders: [BookmarkFolder] = []
    @State private var error: String?
    @State private var hasLoaded = false

    private let columns = [GridItem(.adaptive(minimum: 160, maximum: 280), spacing: 14)]
    private let palette: [[Color]] = [
        [.indigo, .purple], [.teal, .blue], [.orange, .pink], [.green, .teal], [.purple, .pink], [.blue, .cyan],
    ]

    var body: some View {
        ScrollView {
            LazyVGrid(columns: columns, spacing: 14) {
                ForEach(Array(folders.enumerated()), id: \.element.id) { index, folder in
                    NavigationLink {
                        CatalogScreen(title: folder.title, path: "/favorites/view?id=\(folder.id)")
                    } label: {
                        tile(folder, colors: palette[index % palette.count])
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, Theme.pagePadding)
            .padding(.vertical, 12)
        }
        .background(Theme.background)
        .overlay {
            if folders.isEmpty {
                if let error {
                    ErrorStateView(message: error) { Task { await load() } }
                } else if !hasLoaded {
                    ProgressView()
                } else {
                    ContentUnavailableView("No bookmark folders", systemImage: "bookmark")
                }
            }
        }
        .navigationTitle("Bookmarks")
        .refreshable { await load() }
        .task { if !hasLoaded { await load() } }
    }

    private func tile(_ folder: BookmarkFolder, colors: [Color]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Image(systemName: "bookmark.fill")
                .font(.title3)
                .foregroundStyle(.white.opacity(0.85))
            Spacer(minLength: 0)
            Text(folder.title)
                .font(.headline.weight(.bold))
                .foregroundStyle(.white)
                .lineLimit(2)
            if let count = folder.count {
                Text(count == 1 ? "1 title" : "\(count) titles").font(.caption.weight(.medium)).foregroundStyle(.white.opacity(0.75))
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 110, alignment: .leading)
        .background(LinearGradient(colors: colors.map { $0.opacity(0.8) }, startPoint: .topLeading, endPoint: .bottomTrailing))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .hoverLift()
    }

    private func load() async {
        do {
            folders = try await Services.repository.folders()
            error = nil
        } catch is CancellationError {
            return
        } catch {
            self.error = error.localizedDescription
        }
        hasLoaded = true
    }
}
