#if os(macOS)
import AVFoundation
import SwiftUI

/// The Mac player's bottom bar: play/pause, 15-second skips, next episode, the timeline, volume, audio and subtitle
/// tracks, the small-window toggle and full screen.
struct PlayerControls: View {
    let player: AVPlayer
    let surface: PlayerSurfaceController
    let isFullScreen: Bool
    /// Plays the next episode; `nil` when there is none, which hides its button.
    let onNext: (() -> Void)?
    @State private var clock = PlaybackClock()
    /// The timeline position while the knob is being dragged; the player seeks on release.
    @State private var scrubTime: Double?

    var body: some View {
        VStack(spacing: 8) {
            timeline
            // The widest layout that fits; narrower windows drop the volume slider, then the track menus.
            ViewThatFits(in: .horizontal) {
                ForEach(Layout.allCases, id: \.self, content: buttonRow)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(maxWidth: 760)
        .glassEffect(.regular, in: .rect(cornerRadius: 22))
        .buttonStyle(.plain)
        .foregroundStyle(.white)
        .onAppear { clock.attach(to: player) }
        .onDisappear { clock.detach() }
    }

    /// How much of the button row is shown, widest first.
    private enum Layout: CaseIterable {
        case full, noVolumeSlider, essential
    }

    /// Transport centered, with the leading and trailing groups sharing the rest of the width.
    private func buttonRow(_ layout: Layout) -> some View {
        HStack(spacing: 12) {
            volume(showsSlider: layout == .full)
                .frame(maxWidth: .infinity, alignment: .leading)
            transport
                .fixedSize()
            trailingButtons(layout)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
    }

    private var timeline: some View {
        HStack(spacing: 10) {
            Text(Self.format(scrubTime ?? clock.time))
                .fixedSize()
            Slider(value: Binding(
                get: { scrubTime ?? clock.time },
                set: { scrubTime = $0 }
            ), in: 0...max(clock.duration, 1)) { editing in
                guard !editing, let target = scrubTime else { return }
                clock.seek(to: target)
                scrubTime = nil
            }
            .controlSize(.small)
            .disabled(clock.duration <= 0)
            Text(Self.format(clock.duration))
                .fixedSize()
        }
        .font(.caption.monospacedDigit())
        .foregroundStyle(.white.opacity(0.85))
    }

    private var transport: some View {
        HStack(spacing: 18) {
            Button { player.skip(by: -15) } label: {
                Image(systemName: "gobackward.15").font(.title2)
            }
            .help("Back 15 Seconds (←)")
            Button { player.togglePlayPause() } label: {
                Image(systemName: clock.isPlaying ? "pause.fill" : "play.fill")
                    .font(.largeTitle)
                    .frame(width: 34)
            }
            .help(clock.isPlaying ? "Pause (Space)" : "Play (Space)")
            Button { player.skip(by: 15) } label: {
                Image(systemName: "goforward.15").font(.title2)
            }
            .help("Forward 15 Seconds (→)")
            if let onNext {
                Button(action: onNext) {
                    Image(systemName: "forward.end.fill").font(.title2)
                }
                .keyboardShortcut("n", modifiers: [.command, .shift])
                .help("Next Episode (⇧⌘N)")
            }
        }
    }

    private func volume(showsSlider: Bool) -> some View {
        HStack(spacing: 6) {
            Button { clock.toggleMute() } label: {
                Image(systemName: clock.isMuted || clock.volume == 0 ? "speaker.slash.fill" : "speaker.wave.2.fill")
                    .frame(width: 22)
            }
            .help(clock.isMuted ? "Unmute" : "Mute")
            if showsSlider {
                Slider(value: Binding(get: { Double(clock.volume) }, set: { clock.setVolume(Float($0)) }), in: 0...1)
                    .controlSize(.mini)
                    .frame(width: 90)
            }
        }
        .fixedSize()
    }

    private func trailingButtons(_ layout: Layout) -> some View {
        HStack(spacing: 14) {
            if layout != .essential {
                TrackMenu(item: clock.item, characteristic: .audible, systemImage: "waveform.circle", title: "Audio")
                TrackMenu(item: clock.item, characteristic: .legible, systemImage: "captions.bubble", title: "Subtitles")
            }
            Button { surface.toggleSmallWindow() } label: {
                Image(systemName: surface.isSmallWindow ? "pip.exit" : "pip.enter")
            }
            .disabled(isFullScreen)
            .help(surface.isSmallWindow ? "Restore Window Size" : "Small Window")
            Button { surface.toggleFullScreen() } label: {
                Image(systemName: isFullScreen ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
            }
            .help(isFullScreen ? "Exit Full Screen (F)" : "Full Screen (F)")
        }
        .font(.title3)
        .fixedSize()
    }

    /// "1:02:03" or "02:03".
    static func format(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds > 0 else { return "00:00" }
        let total = Int(seconds)
        let (h, m, s) = (total / 3600, total / 60 % 60, total % 60)
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%02d:%02d", m, s)
    }
}

/// The player's position, length, play state and volume, refreshed for the bar.
@MainActor
@Observable
final class PlaybackClock {
    private(set) var time: Double = 0
    private(set) var duration: Double = 0
    private(set) var isPlaying = false
    private(set) var volume: Float = 1
    private(set) var isMuted = false
    private(set) var item: AVPlayerItem?

    @ObservationIgnored private weak var player: AVPlayer?
    @ObservationIgnored private var timeObserver: Any?
    @ObservationIgnored private var statusObservation: NSKeyValueObservation?
    @ObservationIgnored private var itemObservation: NSKeyValueObservation?

    func attach(to player: AVPlayer) {
        detach()
        self.player = player
        volume = player.volume
        isMuted = player.isMuted
        refresh()
        // Only the position changes every tick; the rest is set by its own observation, so the bar isn't
        // re-rendered four times a second for values that didn't change.
        timeObserver = player.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 0.25, preferredTimescale: 600), queue: .main
        ) { [weak self] time in
            MainActor.assumeIsolated { self?.time = time.seconds.isFinite ? time.seconds : 0 }
        }
        statusObservation = player.observe(\.timeControlStatus, options: [.new]) { [weak self] _, _ in
            Task { @MainActor in self?.refresh() }
        }
        itemObservation = player.observe(\.currentItem, options: [.new]) { [weak self] _, _ in
            Task { @MainActor in self?.refresh() }
        }
    }

    func detach() {
        if let timeObserver { player?.removeTimeObserver(timeObserver) }
        timeObserver = nil
        statusObservation = nil
        itemObservation = nil
    }

    func seek(to seconds: Double) {
        time = seconds
        player?.seek(to: CMTime(seconds: seconds, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
    }

    func setVolume(_ value: Float) {
        volume = value
        player?.volume = value
        if value > 0, isMuted { toggleMute() }
    }

    func toggleMute() {
        isMuted.toggle()
        player?.isMuted = isMuted
    }

    /// Re-reads everything but the position, writing only what changed.
    private func refresh() {
        guard let player else { return }
        let length = player.currentItem?.duration.seconds ?? .nan
        let newDuration = length.isFinite ? length : 0
        if duration != newDuration { duration = newDuration }
        let playing = player.timeControlStatus != .paused
        if isPlaying != playing { isPlaying = playing }
        if item !== player.currentItem { item = player.currentItem }
    }
}

/// A menu of the current video's audio or subtitle options, checked on the one playing. Tracks go by the
/// stream's own names, as on the site ("01. Многоголосый. NewStudio (RUS)", "RUS #02 Forced").
private struct TrackMenu: View {
    let item: AVPlayerItem?
    let characteristic: AVMediaCharacteristic
    let systemImage: String
    let title: String
    @State private var group: AVMediaSelectionGroup?
    @State private var selected: AVMediaSelectionOption?
    /// The stream's names for its options; one without a name shows the system's (its language).
    @State private var names: [AVMediaSelectionOption: String] = [:]

    var body: some View {
        Menu {
            if let group {
                if group.allowsEmptySelection {
                    Toggle("Off", isOn: binding(for: nil, in: group))
                }
                ForEach(group.options, id: \.self) { option in
                    Toggle(names[option] ?? option.displayName, isOn: binding(for: option, in: group))
                }
            }
        } label: {
            Image(systemName: systemImage)
        }
        .menuStyle(.button)
        .menuIndicator(.hidden)
        .fixedSize()
        .disabled((group?.options.count ?? 0) < (characteristic == .legible ? 1 : 2))
        .help(title)
        .task(id: item.map(ObjectIdentifier.init)) { await load() }
    }

    private func binding(for option: AVMediaSelectionOption?, in group: AVMediaSelectionGroup) -> Binding<Bool> {
        Binding(
            get: { selected == option },
            set: { isOn in
                guard isOn, let item else { return }
                item.select(option, in: group)
                selected = option
            }
        )
    }

    private func load() async {
        group = nil
        selected = nil
        guard let item, let loaded = try? await item.asset.loadMediaSelectionGroup(for: characteristic) else { return }
        let loadedNames = await Self.streamNames(of: loaded.options)
        guard !Task.isCancelled else { return }
        names = loadedNames
        group = loaded
        selected = item.currentMediaSelection.selectedMediaOption(in: loaded)
    }

    /// The `NAME` each option has in the HLS playlist. `displayName` often reduces it to the language, which leaves
    /// several tracks in one language looking the same.
    private static func streamNames(of options: [AVMediaSelectionOption]) async -> [AVMediaSelectionOption: String] {
        var names: [AVMediaSelectionOption: String] = [:]
        for option in options {
            guard let title = option.commonMetadata.first(where: { $0.commonKey == .commonKeyTitle }),
                  let name = try? await title.load(.stringValue)?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
            else { continue }
            names[option] = name
        }
        return names
    }
}
#endif
