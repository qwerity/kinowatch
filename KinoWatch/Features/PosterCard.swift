import SwiftUI

/// Poster tile: 2:3 artwork with new-episode badge, watched mark and ratings, title and release date below.
struct PosterCard: View {
    let item: CatalogItem
    var width: CGFloat? = nil
    @State private var releaseDate: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ArtworkImage(urls: artwork, maxPixelSize: 520)
                .aspectRatio(2 / 3, contentMode: .fit)
                .opacity(item.isAvailable ? 1 : 0.45)
                .overlay(alignment: .bottom) { unavailableLabel }
                .overlay(alignment: .topTrailing) { badge }
                .overlay(alignment: .topLeading) { ratings }
                .overlay {
                    RoundedRectangle(cornerRadius: Theme.posterRadius, style: .continuous)
                        .strokeBorder(.white.opacity(0.08))
                }
                .clipShape(RoundedRectangle(cornerRadius: Theme.posterRadius, style: .continuous))
                .hoverLift()

            VStack(alignment: .leading, spacing: 2) {
                Text(item.title)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Group {
                    Text(item.originalTitle ?? item.typeLabel ?? " ")
                    Text((item.releaseDate ?? releaseDate).map(ReleaseDates.label) ?? " ")
                }
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            }
        }
        .frame(width: width)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .task(id: item.id) {
            if item.releaseDate == nil, item.isAvailable { releaseDate = await ReleaseDates.shared.date(for: item.id) }
        }
    }

    private var artwork: [URL] {
        item.isAvailable ? Artwork.poster(itemId: item.id, poster: item.posterURL) : [item.posterURL].compactMap { $0 }
    }

    @ViewBuilder private var unavailableLabel: some View {
        if !item.isAvailable {
            Label("Not available yet", systemImage: "clock")
                .font(.caption2.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .padding(.vertical, 7)
                .frame(maxWidth: .infinity)
                .background(.black.opacity(0.75))
                .foregroundStyle(.white)
        }
    }

    @ViewBuilder private var badge: some View {
        if let count = item.newEpisodes, count > 0 {
            Text("+\(count)")
                .font(.caption.weight(.heavy))
                .monospacedDigit()
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Theme.accent, in: Capsule())
                .foregroundStyle(.white)
                .padding(8)
                .accessibilityLabel("\(count) new episodes")
        } else if item.isWatched {
            Image(systemName: "checkmark")
                .font(.caption.weight(.heavy))
                .padding(6)
                .background(.black.opacity(0.55), in: Circle())
                .foregroundStyle(.white)
                .padding(8)
                .accessibilityLabel("Watched")
        }
    }

    @ViewBuilder private var ratings: some View {
        if let imdb = item.imdbRating {
            RatingPill(label: "IMDb", value: imdb).padding(8)
        } else if let kp = item.kinopoiskRating {
            RatingPill(label: "KP", value: kp).padding(8)
        }
    }
}

/// A poster that opens the title's page: in the app, or in the browser for a title kino.watch doesn't have.
struct PosterLink: View {
    let item: CatalogItem
    var width: CGFloat? = nil

    var body: some View {
        Group {
            if let url = item.externalURL {
                Link(destination: url) { PosterCard(item: item, width: width) }
                    .help("Not on kino.watch yet. Opens its page in the browser.")
            } else {
                NavigationLink(value: item.ref) { PosterCard(item: item, width: width) }
            }
        }
        .buttonStyle(.plain)
    }
}

/// Placeholder tile shown while a shelf or grid loads.
struct PosterSkeleton: View {
    var width: CGFloat? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            RoundedRectangle(cornerRadius: Theme.posterRadius, style: .continuous)
                .fill(Theme.surface)
                .aspectRatio(2 / 3, contentMode: .fit)
            RoundedRectangle(cornerRadius: 4).fill(Theme.surface).frame(height: 10)
            RoundedRectangle(cornerRadius: 4).fill(Theme.surface).frame(width: 60, height: 8)
        }
        .frame(width: width)
        .phaseAnimator([0.45, 0.9]) { view, opacity in
            view.opacity(opacity)
        } animation: { _ in .easeInOut(duration: 0.9) }
    }
}
