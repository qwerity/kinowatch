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
                    NavigationLink {
                        CatalogScreen(title: section.title, path: section.path)
                    } label: {
                        tile(section)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, Theme.pagePadding)
            .padding(.vertical, 12)
            if TMDBClient.shared != nil { productions }
        }
        .background(Theme.background)
        .navigationTitle("Browse")
    }

    /// Networks and studios; the Mac sidebar lists these groups in their own section.
    private var productions: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionHeader(title: "Productions")
            LazyVGrid(columns: columns, spacing: 14) {
                ForEach(StudioGroup.all) { group in
                    NavigationLink { StudiosScreen(group: group) } label: {
                        tile(Section(title: group.title, path: group.id, icon: group.icon, colors: [.indigo, .purple]))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, Theme.pagePadding)
        }
        .padding(.vertical, 12)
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
