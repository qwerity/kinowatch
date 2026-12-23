import SwiftUI

/// Full-bleed paging carousel of featured titles over their wide key art.
struct HeroCarousel: View {
    let items: [CatalogItem]
    @Environment(PlayerModel.self) private var player
    /// Slide ids are namespaced so scrolling the carousel never matches poster ids in the shelves below.
    @State private var current: String?
    @State private var startingPlayback: Int?
    @State private var playError: String?

    #if os(macOS)
    static let height: CGFloat = 520
    #else
    static let height: CGFloat = 540
    #endif

    var body: some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 0) {
                ForEach(items) { item in
                    slide(item)
                        .containerRelativeFrame(.horizontal)
                        .id(slideID(item))
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollIndicators(.hidden)
        .scrollPosition(id: $current)
        .frame(height: Self.height)
        .overlay(alignment: .bottom) { pageDots }
        .task(id: items.map(\.id)) { await autoAdvance() }
        .alert("Can't start playback", isPresented: Binding(get: { playError != nil }, set: { if !$0 { playError = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(playError ?? "")
        }
    }

    private func slide(_ item: CatalogItem) -> some View {
        ZStack(alignment: .bottomLeading) {
            ArtworkImage(urls: Artwork.backdrop(itemId: item.id, poster: item.posterURL), maxPixelSize: 2400, alignment: .trailing)
                .backgroundExtensionEffect()
            LinearGradient(
                stops: [
                    .init(color: .clear, location: 0.35),
                    .init(color: Theme.background.opacity(0.75), location: 0.72),
                    .init(color: Theme.background, location: 1),
                ],
                startPoint: .top, endPoint: .bottom
            )
            LinearGradient(colors: [Theme.background.opacity(0.7), .clear], startPoint: .leading, endPoint: .center)

            VStack(alignment: .leading, spacing: 10) {
                if let count = item.newEpisodes, count > 0 {
                    Text(count == 1 ? "NEW EPISODE" : "\(count) NEW EPISODES")
                        .font(.caption.weight(.heavy))
                        .tracking(1.2)
                        .foregroundStyle(Theme.accent)
                }
                Text(item.title)
                    .font(.system(size: 34, weight: .heavy))
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                    .shadow(color: .black.opacity(0.4), radius: 8)
                if let original = item.originalTitle {
                    Text(original).font(.subheadline).foregroundStyle(.secondary)
                }
                HStack(spacing: 10) {
                    Button {
                        Task { await play(item) }
                    } label: {
                        Label {
                            Text("Play")
                        } icon: {
                            // Hidden rather than removed, so the button keeps its size.
                            Image(systemName: "play.fill")
                                .opacity(startingPlayback == item.id ? 0 : 1)
                                .overlay {
                                    if startingPlayback == item.id { ProgressView().controlSize(.small).tint(.black) }
                                }
                        }
                        .font(.headline)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                    }
                    .buttonStyle(.glassProminent)
                    .tint(.white)
                    .foregroundStyle(.black)
                    .disabled(startingPlayback != nil)

                    NavigationLink(value: item.ref) {
                        Label("Details", systemImage: "info.circle")
                            .font(.headline)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 4)
                    }
                    .buttonStyle(.glass)
                }
                .padding(.top, 4)
            }
            .frame(maxWidth: 560, alignment: .leading)
            .padding(.horizontal, Theme.pagePadding)
            .padding(.bottom, 44)
        }
        .frame(height: Self.height)
        .clipped()
    }

    @ViewBuilder private var pageDots: some View {
        if items.count > 1 {
            HStack(spacing: 6) {
                ForEach(items) { item in
                    Capsule()
                        .fill(isCurrent(item) ? Color.white : Color.white.opacity(0.35))
                        .frame(width: isCurrent(item) ? 18 : 6, height: 6)
                        .onTapGesture { withAnimation { current = slideID(item) } }
                }
            }
            .animation(.spring(response: 0.35), value: current)
            .padding(.bottom, 16)
        }
    }

    private func autoAdvance() async {
        guard items.count > 1 else { return }
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(7))
            guard !Task.isCancelled else { return }
            let index = items.firstIndex { slideID($0) == currentID } ?? 0
            withAnimation(.easeInOut(duration: 0.6)) { current = slideID(items[(index + 1) % items.count]) }
        }
    }

    private func slideID(_ item: CatalogItem) -> String { "hero-\(item.id)" }

    private var currentID: String? { current ?? items.first.map(slideID) }

    private func isCurrent(_ item: CatalogItem) -> Bool { slideID(item) == currentID }

    private func play(_ item: CatalogItem) async {
        startingPlayback = item.id
        defer { startingPlayback = nil }
        do {
            try await player.playNextUp(itemId: item.id, title: item.title)
        } catch {
            playError = error.localizedDescription
        }
    }
}
