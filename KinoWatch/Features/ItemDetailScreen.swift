import SwiftUI

/// Title screen: widescreen backdrop hero, play/resume, watchlist and bookmarks,
/// season chips, swipeable episode cards and details.
struct ItemDetailScreen: View {
    @Environment(PlayerModel.self) private var player
    @State private var model: ItemDetailModel
    @State private var plotExpanded = false

    #if os(macOS)
    private let heroHeight: CGFloat = 560
    #else
    private let heroHeight: CGFloat = 520
    #endif

    init(ref: ItemRef) {
        _model = State(initialValue: ItemDetailModel(ref: ref))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                hero
                if let detail = model.detail {
                    if let plot = detail.plot { plotView(plot) }
                    if detail.isSeries { episodesSection(detail) }
                    if !detail.info.isEmpty { infoSection(detail) }
                } else if let error = model.error {
                    ErrorStateView(message: error) { Task { await model.load() } }
                        .frame(minHeight: 240)
                }
            }
            .padding(.bottom, 40)
        }
        .ignoresSafeArea(edges: .top)
        .background(Theme.background)
        .navigationTitle("")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
        #endif
        .task { if model.detail == nil { await model.load() } }
        .refreshable { await model.load() }
        // Trailers save no progress, so only a closed episode or movie needs a reload.
        .onChange(of: player.current?.isTrailer) { wasTrailer, isTrailer in
            if wasTrailer == false, isTrailer == nil { Task { await model.reloadSeason() } }
        }
        .alert("Couldn't complete that", isPresented: Binding(
            get: { model.actionError != nil },
            set: { if !$0 { model.clearActionError() } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.actionError ?? "")
        }
    }

    // MARK: Hero

    private var hero: some View {
        ZStack(alignment: .bottomLeading) {
            ArtworkImage(
                urls: Artwork.backdrop(itemId: model.ref.id, poster: model.detail?.posterURL ?? model.ref.posterURL),
                maxPixelSize: 2400,
                alignment: .trailing
            )
            .backgroundExtensionEffect()
            LinearGradient(
                stops: [
                    .init(color: .clear, location: 0.25),
                    .init(color: Theme.background.opacity(0.8), location: 0.7),
                    .init(color: Theme.background, location: 1),
                ],
                startPoint: .top, endPoint: .bottom
            )
            LinearGradient(colors: [Theme.background.opacity(0.65), .clear], startPoint: .leading, endPoint: .center)

            VStack(alignment: .leading, spacing: 12) {
                Text(model.detail?.title ?? model.ref.title)
                    .font(.system(size: 36, weight: .heavy))
                    .lineLimit(3)
                    .minimumScaleFactor(0.6)
                    .shadow(color: .black.opacity(0.4), radius: 8)
                if let detail = model.detail {
                    if let original = detail.originalTitle {
                        Text(original).font(.headline).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    metaLine(detail)
                    actionBar(detail)
                } else if model.error == nil {
                    ProgressView().padding(.top, 8)
                }
            }
            .frame(maxWidth: 640, alignment: .leading)
            .padding(.horizontal, Theme.pagePadding)
            .padding(.bottom, 8)
        }
        .frame(height: heroHeight)
        .clipped()
    }

    private func metaLine(_ detail: ItemDetail) -> some View {
        Text(detail.chips.joined(separator: "  ·  "))
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.white.opacity(0.8))
            .lineLimit(1)
            .minimumScaleFactor(0.6)
    }

    private func actionBar(_ detail: ItemDetail) -> some View {
        HStack(spacing: 10) {
            if let episode = model.nextUp {
                Button {
                    Task { await model.play(episode, with: player) }
                } label: {
                    HStack(spacing: 8) {
                        if model.starting == .playback {
                            ProgressView().controlSize(.small).tint(.black)
                        } else {
                            Image(systemName: "play.fill")
                        }
                        // Large text sizes leave no room for the episode code.
                        ViewThatFits(in: .horizontal) {
                            Text(playTitle(for: episode))
                            Text(playVerb(for: episode))
                        }
                        .lineLimit(1)
                    }
                    .font(.headline)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                }
                .buttonStyle(.glassProminent)
                .tint(.white)
                .foregroundStyle(.black)
                .disabled(model.starting != nil)
            }

            if detail.trailerURL != nil {
                Button {
                    Task { await model.playTrailer(with: player) }
                } label: {
                    Group {
                        if model.starting == .trailer {
                            ProgressView().controlSize(.small)
                        } else {
                            Image(systemName: "movieclapper")
                        }
                    }
                    .actionIcon()
                }
                .circleGlass()
                .disabled(model.starting != nil)
                .help("Play Trailer")
                .accessibilityLabel("Play Trailer")
            }

            if let subscribed = detail.isSubscribed {
                Button {
                    Task { await model.toggleWatchlist() }
                } label: {
                    Image(systemName: subscribed ? "checkmark" : "plus")
                        .actionIcon()
                        .contentTransition(.symbolEffect(.replace))
                }
                .circleGlass()
                .help(subscribed ? "Remove from Watching" : "Add to Watching")
                .accessibilityLabel(subscribed ? "Remove from Watching" : "Add to Watching")
            }

            if !detail.folders.isEmpty {
                Menu {
                    Section("Bookmarks") {
                        ForEach(detail.folders) { folder in
                            Toggle(folder.title, isOn: Binding(
                                get: { folder.isMember },
                                set: { _ in Task { await model.toggleFolder(folder) } }
                            ))
                        }
                    }
                } label: {
                    Image(systemName: detail.folders.contains(where: \.isMember) ? "bookmark.fill" : "bookmark")
                        .actionIcon()
                }
                .menuIndicator(.hidden)
                .circleGlass()
                .fixedSize()
                .accessibilityLabel("Bookmarks")
            }
        }
        .padding(.top, 6)
    }

    private func playTitle(for episode: Episode) -> String {
        [playVerb(for: episode), episode.code.map { $0.replacingOccurrences(of: "E", with: " · E") }].compactMap { $0 }.joined(separator: " ")
    }

    private func playVerb(for episode: Episode) -> String {
        !episode.isCompleted && episode.marktime > 5 ? "Resume" : "Play"
    }

    private func plotView(_ plot: String) -> some View {
        Text(plot)
            .font(.body)
            .foregroundStyle(.white.opacity(0.78))
            .lineSpacing(3)
            .lineLimit(plotExpanded ? nil : 3)
            .frame(maxWidth: 760, alignment: .leading)
            .onTapGesture { withAnimation(.snappy) { plotExpanded.toggle() } }
            .padding(.horizontal, Theme.pagePadding)
    }

    // MARK: Episodes

    private func episodesSection(_ detail: ItemDetail) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Text("Episodes").font(.title3.bold())
                if model.isLoadingSeason { ProgressView().controlSize(.small) }
                Spacer()
                let allWatched = !model.episodes.isEmpty && model.episodes.allSatisfy(\.isCompleted)
                Menu {
                    Button(allWatched ? "Mark Season Unwatched" : "Mark Season Watched",
                           systemImage: allWatched ? "eye.slash" : "checkmark.circle") {
                        Task { await model.setSeasonWatched(!allWatched) }
                    }
                } label: {
                    Image(systemName: "ellipsis").font(.headline).frame(width: 22, height: 22)
                }
                .menuIndicator(.hidden)
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
                .fixedSize()
            }
            .padding(.horizontal, Theme.pagePadding)

            if detail.seasons.count > 1 { seasonChips(detail) }

            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: 16) {
                    ForEach(model.episodes) { episode in
                        EpisodeCard(episode: episode, isNextUp: episode.id == model.nextUp?.id) {
                            Task { await model.play(episode, with: player) }
                        }
                        .contextMenu {
                            Button(episode.isCompleted ? "Mark Unwatched" : "Mark Watched",
                                   systemImage: episode.isCompleted ? "eye.slash" : "checkmark.circle") {
                                Task { await model.setWatched(episode, !episode.isCompleted) }
                            }
                        }
                        .id(episode.id)
                    }
                }
                .scrollTargetLayout()
                .padding(.vertical, 6)
            }
            .contentMargins(.horizontal, Theme.pagePadding, for: .scrollContent)
            .scrollTargetBehavior(.viewAligned)
            .scrollIndicators(.hidden)
            .scrollPosition(id: .constant(model.nextUp?.id), anchor: .leading)
        }
    }

    private func seasonChips(_ detail: ItemDetail) -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(detail.seasons) { season in
                    let selected = season.number == model.selectedSeason
                    Button {
                        Task { await model.selectSeason(season.number) }
                    } label: {
                        HStack(spacing: 5) {
                            Text("Season \(season.number)")
                            if season.allWatched {
                                Image(systemName: "checkmark").font(.caption2.weight(.heavy))
                            }
                        }
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(selected ? Color.white : Color.white.opacity(0.08), in: Capsule())
                        .foregroundStyle(selected ? Color.black : Color.white)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .contentMargins(.horizontal, Theme.pagePadding, for: .scrollContent)
        .scrollIndicators(.hidden)
    }

    // MARK: Info

    private func infoSection(_ detail: ItemDetail) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Details").font(.title3.bold())
            Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 20, verticalSpacing: 10) {
                ForEach(detail.info) { row in
                    GridRow {
                        Text(row.label)
                            .foregroundStyle(.secondary)
                            .frame(minWidth: 90, alignment: .leading)
                        Text(row.value)
                            .foregroundStyle(.white.opacity(0.9))
                    }
                    .font(.callout)
                    Divider().gridCellUnsizedAxes(.horizontal).opacity(0.4)
                }
            }
            .padding(18)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .frame(maxWidth: 820, alignment: .leading)
        .padding(.horizontal, Theme.pagePadding)
    }
}

private extension View {
    /// The size of an icon in the action bar's round buttons.
    func actionIcon() -> some View {
        font(.headline)
            .frame(width: 22, height: 22)
            .padding(6)
    }

    /// The action bar's round glass button.
    func circleGlass() -> some View {
        buttonStyle(.glass)
            .buttonBorderShape(.circle)
    }
}

/// 16:9 episode card with still, progress, number, runtime and title.
struct EpisodeCard: View {
    let episode: Episode
    let isNextUp: Bool
    let play: () -> Void

    var body: some View {
        Button(action: play) {
            VStack(alignment: .leading, spacing: 10) {
                ArtworkImage(urls: [episode.thumbURL, episode.posterURL].compactMap { $0 }, maxPixelSize: 720)
                    .aspectRatio(16 / 9, contentMode: .fit)
                    .overlay(alignment: .bottom) { progressBar }
                    .overlay(alignment: .topTrailing) {
                        if episode.isCompleted {
                            Image(systemName: "checkmark")
                                .font(.caption.weight(.heavy))
                                .padding(6)
                                .background(.black.opacity(0.6), in: Circle())
                                .padding(8)
                        }
                    }
                    .overlay {
                        if isNextUp {
                            Image(systemName: "play.fill")
                                .font(.title2)
                                .padding(16)
                                .glassEffect(.regular, in: .circle)
                        }
                    }
                    .overlay {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(isNextUp ? Color.white.opacity(0.85) : Color.white.opacity(0.08), lineWidth: isNextUp ? 2 : 1)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .hoverLift()

                VStack(alignment: .leading, spacing: 3) {
                    Text(caption)
                        .font(.caption.weight(.bold))
                        .foregroundStyle(isNextUp ? Theme.accent : .secondary)
                    Text(episode.episodeTitle ?? episode.title)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }
            }
            .frame(width: Theme.episodeWidth, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var caption: String {
        var parts: [String] = []
        if episode.season > 0 { parts.append("EPISODE \(episode.episode)") }
        let runtime = formatRuntime(episode.duration)
        if !runtime.isEmpty { parts.append(runtime.uppercased()) }
        if isNextUp && !episode.isCompleted && episode.marktime > 5 && episode.duration > 0 {
            parts.append("\(formatRuntime(episode.duration - episode.marktime).uppercased()) LEFT")
        }
        return parts.joined(separator: " · ")
    }

    @ViewBuilder private var progressBar: some View {
        if let progress = episode.progress, !episode.isCompleted, progress > 0.01 {
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.25))
                    Capsule().fill(Theme.accent).frame(width: max(6, geo.size.width * progress))
                }
            }
            .frame(height: 4)
            .padding(.horizontal, 10)
            .padding(.bottom, 8)
        }
    }
}
