import AVFoundation
import Combine

/// Remembers the audio track picked in each series and selects it again in the series' other episodes.
/// Works from the player item's own selection, so it covers both the Mac track menu and the iPhone's system player.
@MainActor
final class AudioTrackMemory {
    private static let key = "seriesAudioTracks"

    private var task: Task<Void, Never>?

    /// Selects the track remembered for `seriesId` in `item`, then remembers any other track picked while it plays.
    /// An episode without the remembered track plays the default one and leaves the memory as it was.
    func attach(to item: AVPlayerItem, seriesId: Int) {
        detach()
        task = Task {
            guard let group = try? await item.asset.loadMediaSelectionGroup(for: .audible) else { return }
            if let saved = Self.track(for: seriesId) {
                var names: [String] = []
                for option in group.options { names.append(await option.streamName) }
                guard !Task.isCancelled else { return }
                if let match = Self.match(saved, in: names) { item.select(group.options[match], in: group) }
            }
            // Until the item is ready the player may still be making its own choice, which isn't the user's.
            // Buffered because `values` alone drops a change that arrives between two reads.
            let statuses = item.publisher(for: \.status).buffer(size: 1, prefetch: .byRequest, whenFull: .dropOldest)
            for await status in statuses.values where status == .readyToPlay { break }
            guard !Task.isCancelled else { return }

            var current = item.currentMediaSelection.selectedMediaOption(in: group)
            let changes = NotificationCenter.default
                .notifications(named: AVPlayerItem.mediaSelectionDidChangeNotification, object: item)
                .map { _ in () }
            for await _ in changes {
                // Also posted for subtitles, so only a different audio track counts.
                guard let picked = item.currentMediaSelection.selectedMediaOption(in: group), picked != current else { continue }
                current = picked
                Self.save(await picked.streamName, for: seriesId)
            }
        }
    }

    func detach() {
        task?.cancel()
        task = nil
    }

    /// The index of `saved` in `names`: the same name, or else the same name under another number, since a track's
    /// number changes between seasons ("01. Многоголосый. NewStudio (RUS)" → "02. Многоголосый. NewStudio (RUS)").
    static func match(_ saved: String, in names: [String]) -> Int? {
        names.firstIndex(of: saved) ?? names.firstIndex { unnumbered($0) == unnumbered(saved) }
    }

    private static func unnumbered(_ name: String) -> String {
        name.replacing(/^\d+\.\s*/, with: "")
    }

    private static func track(for seriesId: Int) -> String? {
        UserDefaults.standard.dictionary(forKey: key)?[String(seriesId)] as? String
    }

    private static func save(_ name: String, for seriesId: Int) {
        var tracks = UserDefaults.standard.dictionary(forKey: key) ?? [:]
        tracks[String(seriesId)] = name
        UserDefaults.standard.set(tracks, forKey: key)
    }
}

extension AVMediaSelectionOption {
    /// The option's `NAME` in the HLS playlist, or the system's name for one without it. `displayName` often reduces
    /// the name to the language, which leaves several tracks in one language looking the same.
    @MainActor
    var streamName: String {
        get async {
            guard let title = commonMetadata.first(where: { $0.commonKey == .commonKeyTitle }),
                  let name = try? await title.load(.stringValue)?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
            else { return displayName }
            return name
        }
    }
}
