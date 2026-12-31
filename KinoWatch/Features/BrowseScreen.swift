import SwiftUI

/// Site sections as large gradient tiles.
struct BrowseScreen: View {
    struct Section: Identifiable {
        let title: String
        let path: String
        let icon: String
        let colors: [Color]
        var id: String { path }
    }

    /// Catalog sections; the Mac sidebar lists these under Browse.
    static let categories = [
        Section(title: "New Releases", path: "/popular", icon: "sparkles", colors: [.orange, .red]),
        Section(title: "New Episodes", path: "/media/new-serial-episodes", icon: "play.tv", colors: [.pink, .purple]),
        Section(title: "Movies", path: "/movie", icon: "film", colors: [.blue, .indigo]),
        Section(title: "Series", path: "/serial", icon: "tv", colors: [.teal, .blue]),
        Section(title: "Cartoons", path: "/movie?genre=23", icon: "teddybear", colors: [.yellow, .pink]),
        Section(title: "Animated Series", path: "/serial?genre=23", icon: "balloon.2", colors: [.orange, .pink]),
        Section(title: "Anime", path: "/anime", icon: "wand.and.stars", colors: [.purple, .pink]),
        Section(title: "Documentaries", path: "/documovie", icon: "globe.europe.africa", colors: [.green, .teal]),
        Section(title: "Docuseries", path: "/docuserial", icon: "books.vertical", colors: [.mint, .green]),
        Section(title: "TV Shows", path: "/tvshow", icon: "mic", colors: [.yellow, .orange]),
        Section(title: "Concerts", path: "/concert", icon: "music.mic", colors: [.red, .pink]),
        Section(title: "Sport", path: "/sport", icon: "figure.run", colors: [.cyan, .blue]),
    ]

    /// Watch history: its own sidebar item on the Mac, the last tile here.
    static let history = Section(title: "History", path: "/history", icon: "clock.arrow.circlepath", colors: [.gray, .indigo])

    private static let tiles = categories + [history]

    private let columns = [GridItem(.adaptive(minimum: 160, maximum: 280), spacing: 14)]

    var body: some View {
        ScrollView {
            LazyVGrid(columns: columns, spacing: 14) {
                ForEach(Self.tiles) { section in
                    NavigationLink(value: CatalogRef(title: section.title, path: section.path)) {
                        tile(section)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, Theme.pagePadding)
            .padding(.vertical, 12)
            if StudioMatcher.shared != nil {
                charts
                productions
            }
        }
        .background(Theme.background)
        .navigationTitle("Browse")
    }

    /// Trending, popular and top rated titles; the Mac sidebar lists these in their own section.
    private var charts: some View {
        tiles("Discover", Chart.available, value: \.studio) {
            Section(title: $0.title, path: $0.id, icon: $0.icon, colors: [.red, .orange])
        }
        .padding(.top, 12)
    }

    /// Networks and studios; the Mac sidebar lists these groups in their own section.
    private var productions: some View {
        tiles("Productions", StudioGroup.all, value: \.self) {
            Section(title: $0.title, path: $0.id, icon: $0.icon, colors: [.indigo, .purple])
        }
        .padding(.vertical, 12)
    }

    /// A titled grid of tiles, each opening the page for its item's `value`.
    private func tiles<Item: Identifiable>(
        _ title: String, _ items: [Item], value: KeyPath<Item, some Hashable>, section: @escaping (Item) -> Section
    ) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionHeader(title: title)
            LazyVGrid(columns: columns, spacing: 14) {
                ForEach(items) { item in
                    NavigationLink(value: item[keyPath: value]) {
                        tile(section(item))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, Theme.pagePadding)
        }
    }

    private func tile(_ section: Section) -> some View {
        ZStack(alignment: .bottomLeading) {
            LinearGradient(colors: section.colors.map { $0.opacity(0.85) }, startPoint: .topLeading, endPoint: .bottomTrailing)
            Image(systemName: section.icon)
                .font(.system(size: 64, weight: .semibold))
                .foregroundStyle(.white.opacity(0.18))
                .rotationEffect(.degrees(-12))
                .offset(x: 18, y: 10)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
            Text(section.title)
                .font(.headline.weight(.bold))
                .foregroundStyle(.white)
                .padding(14)
        }
        .frame(height: 96)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .hoverLift()
    }
}
