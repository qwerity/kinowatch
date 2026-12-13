#if os(macOS)
import AVKit
import SwiftUI

/// In-window macOS player: AVPlayerView over the whole window with system controls,
/// PiP, full screen and track menus, plus a self-hiding bar for close, next episode, fitting the window
/// to the video and pinning.
struct PlayerOverlay: View {
    @Environment(PlayerModel.self) private var model
    /// Not persisted: every launch and every player session starts unpinned.
    @State private var keepOnTop = false
    @State private var isFullScreen = false
    @State private var chromeVisible = true
    @State private var lastActivity = Date.now

    var body: some View {
        PlayerSurface(player: model.player, isFullScreen: $isFullScreen)
            // AVPlayerView's full screen is a separate window; a floating window would cover it.
            .windowPinned(keepOnTop && !isFullScreen)
            .overlay {
                if let failure = model.failure {
                    ContentUnavailableView("Can't play", systemImage: "exclamationmark.triangle", description: Text(failure))
                }
            }
            .overlay(alignment: .top) {
                chrome
                    .opacity(chromeVisible ? 1 : 0)
                    .animation(.easeInOut(duration: 0.25), value: chromeVisible)
            }
            .background(.black)
            .ignoresSafeArea()
            .onContinuousHover { phase in
                guard case .active = phase else { return }
                if !chromeVisible { chromeVisible = true }
                // Throttled: each write restarts the hide timer and re-renders the overlay.
                if lastActivity.timeIntervalSinceNow < -0.5 { lastActivity = .now }
            }
            .task(id: lastActivity) {
                try? await Task.sleep(for: .seconds(2.5))
                if !Task.isCancelled { chromeVisible = false }
            }
    }

    private var chrome: some View {
        HStack(spacing: 12) {
            Button {
                model.stop()
            } label: {
                Image(systemName: "xmark").frame(width: 18, height: 18)
            }
            .keyboardShortcut(.cancelAction)
            .help("Close Player (Esc)")

            Text(model.nowPlayingTitle)
                .font(.headline)
                .lineLimit(1)
                .shadow(color: .black.opacity(0.6), radius: 6)

            Spacer(minLength: 12)

            if model.hasNext {
                Button {
                    model.playNext()
                } label: {
                    Label("Next Episode", systemImage: "forward.end.fill")
                }
                .keyboardShortcut("n", modifiers: [.command, .shift])
            }

            Button {
                // Only reachable from this window's bar or shortcut, so the key window is the player's window.
                if let window = NSApp.keyWindow, !(window is NSPanel), let item = model.player.currentItem {
                    VideoWindowFit.fit(window, to: item.presentationSize)
                }
            } label: {
                Image(systemName: "aspectratio").frame(width: 18, height: 18)
            }
            .keyboardShortcut("0", modifiers: .command)
            .help("Fit Window to Video (⌘0)")

            Toggle(isOn: $keepOnTop) {
                Image(systemName: keepOnTop ? "pin.fill" : "pin").frame(width: 18, height: 18)
            }
            .toggleStyle(.button)
            .help("Keep Window on Top")
        }
        .buttonStyle(.glass)
        .padding(.horizontal, 20)
        .padding(.top, 14)
        .padding(.bottom, 40)
        .background(LinearGradient(colors: [.black.opacity(0.6), .clear], startPoint: .top, endPoint: .bottom))
    }
}

private struct PlayerSurface: NSViewRepresentable {
    let player: AVPlayer
    @Binding var isFullScreen: Bool

    func makeCoordinator() -> Coordinator {
        Coordinator(isFullScreen: $isFullScreen)
    }

    func makeNSView(context: Context) -> VideoPlayerView {
        let view = VideoPlayerView()
        view.delegate = context.coordinator
        view.player = player
        view.controlsStyle = .floating
        view.allowsPictureInPicturePlayback = true
        view.showsFullScreenToggleButton = true
        view.showsSharingServiceButton = false
        return view
    }

    func updateNSView(_ view: VideoPlayerView, context: Context) {
        if view.player !== player { view.player = player }
    }

    /// Reports AVPlayerView's full screen, which runs in a separate window.
    final class Coordinator: NSObject, @MainActor AVPlayerViewDelegate {
        private let isFullScreen: Binding<Bool>

        init(isFullScreen: Binding<Bool>) {
            self.isFullScreen = isFullScreen
        }

        // "Will enter" so the window drops its level before the full-screen window animates in.
        func playerViewWillEnterFullScreen(_ playerView: AVPlayerView) {
            isFullScreen.wrappedValue = true
        }

        func playerViewDidExitFullScreen(_ playerView: AVPlayerView) {
            isFullScreen.wrappedValue = false
        }
    }
}

/// Keeps the hosting window's resizing locked to the playing video's aspect ratio, so dragging never adds black
/// bars; the lock follows episode changes and is released when the player closes (the view leaves the window).
/// Also makes ← / → skip 15 seconds.
private final class VideoPlayerView: AVPlayerView {
    private var itemObservation: NSKeyValueObservation?
    private var sizeObservation: NSKeyValueObservation?
    private var keyMonitor: Any?

    override var player: AVPlayer? {
        didSet { observeCurrentItem() }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        applyAspectRatio()
        if window != nil, keyMonitor == nil {
            // A local monitor, because AVPlayerView's internal content view takes the arrows (stepping
            // frames and pausing) before any override on this view would see them.
            keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                MainActor.assumeIsolated { self?.handleSkipKey(event) ?? false } ? nil : event
            }
        }
    }

    /// ← and → jump 15 seconds and keep playing. Returns whether `event` was used.
    private func handleSkipKey(_ event: NSEvent) -> Bool {
        let step: Double? = switch event.specialKey {
        case .leftArrow: -15
        case .rightArrow: 15
        default: nil
        }
        guard let step, let player, let window, event.window === window,
              event.modifierFlags.intersection([.command, .option, .control, .shift]).isEmpty,
              window.firstResponder === window || (window.firstResponder as? NSView)?.isDescendant(of: self) == true
        else { return false }
        Self.skip(player, by: step)
        return true
    }

    private static func skip(_ player: AVPlayer, by seconds: Double) {
        let duration = player.currentItem?.duration.seconds ?? .nan
        var target = max(0, player.currentTime().seconds + seconds)
        if duration.isFinite { target = min(target, max(0, duration - 1)) }
        let tolerance = CMTime(seconds: 0.5, preferredTimescale: 600)
        player.seek(to: CMTime(seconds: target, preferredTimescale: 600), toleranceBefore: tolerance, toleranceAfter: tolerance)
    }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        if newWindow == nil {
            window.map { Self.lockAspectRatio(of: $0, to: .zero) }
            if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
            keyMonitor = nil
        }
        super.viewWillMove(toWindow: newWindow)
    }

    private func observeCurrentItem() {
        itemObservation = player?.observe(\.currentItem, options: [.initial]) { [weak self] player, _ in
            let item = player.currentItem
            Task { @MainActor in self?.observeSize(of: item) }
        }
    }

    private func observeSize(of item: AVPlayerItem?) {
        sizeObservation = item?.observe(\.presentationSize, options: [.initial]) { [weak self] _, _ in
            Task { @MainActor in self?.applyAspectRatio() }
        }
        applyAspectRatio()
    }

    private func applyAspectRatio() {
        guard let window else { return }
        Self.lockAspectRatio(of: window, to: player?.currentItem?.presentationSize ?? .zero)
    }

    /// Locks `window`'s content to `size`'s aspect ratio, or unlocks it when `size` is empty.
    private static func lockAspectRatio(of window: NSWindow, to size: CGSize) {
        if size.width > 0, size.height > 0 {
            window.contentAspectRatio = size
        } else {
            // Setting contentAspectRatio zeroes the frame's resize increments, and clearing the ratio leaves them at
            // zero, so the window could no longer be resized. Apple's documented reset is increments of 1.
            window.contentAspectRatio = .zero
            window.resizeIncrements = NSSize(width: 1, height: 1)
        }
    }
}
#endif
