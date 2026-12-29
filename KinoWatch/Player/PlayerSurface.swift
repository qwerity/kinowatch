#if os(macOS)
import AVFoundation
import SwiftUI

/// The Mac player's video, drawn by an `AVPlayerLayer` with no system controls (the SwiftUI bars supply them).
/// Dragging the picture moves the window and double-clicking it toggles full screen.
struct PlayerSurface: NSViewRepresentable {
    let player: AVPlayer
    /// The surface's handle for actions the bars trigger (full screen, small window).
    let controller: PlayerSurfaceController
    @Binding var isFullScreen: Bool
    /// Called whenever the pointer moves over the video.
    let onPointerActivity: () -> Void

    func makeNSView(context: Context) -> VideoLayerView {
        let view = VideoLayerView()
        controller.view = view
        updateNSView(view, context: context)
        return view
    }

    func updateNSView(_ view: VideoLayerView, context: Context) {
        if view.player !== player { view.player = player }
        view.onFullScreenChange = { isFullScreen = $0 }
        view.onPointerActivity = onPointerActivity
    }
}

/// Lets SwiftUI controls reach the surface's AppKit side.
@MainActor
@Observable
final class PlayerSurfaceController {
    @ObservationIgnored fileprivate weak var view: VideoLayerView?
    /// Whether the window is shrunk to the small player size, with its earlier size remembered.
    private(set) var isSmallWindow = false

    func toggleFullScreen() {
        view?.window?.toggleFullScreen(nil)
    }

    /// Shrinks the window to the smallest player size, or back to the size it had before.
    func toggleSmallWindow() {
        guard let view else { return }
        isSmallWindow = view.toggleSmallWindow()
    }
}

/// Hosts the player layer. Keeps the window's resizing locked to the video's aspect ratio, so dragging never adds
/// black bars; the lock follows episode changes and is released when the player closes (the view leaves the window).
/// Also takes ← / → (skip 15 seconds), S (skip the intro), space (play/pause) and F (full screen).
final class VideoLayerView: NSView {
    var player: AVPlayer? {
        get { playerLayer.player }
        set {
            playerLayer.player = newValue
            observeCurrentItem()
        }
    }
    var onFullScreenChange: ((Bool) -> Void)?
    var onPointerActivity: (() -> Void)?

    private let playerLayer = AVPlayerLayer()
    /// The content size before the window was made small, to go back to.
    private var sizeBeforeSmall: CGSize?
    private var itemObservation: NSKeyValueObservation?
    private var sizeObservation: NSKeyValueObservation?
    private var keyMonitor: Any?
    private var fullScreenObservers: [NSObjectProtocol] = []
    /// Whether full screen was entered while this player was up, so closing the player leaves it.
    private var enteredFullScreen = false

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.backgroundColor = NSColor.black.cgColor
        playerLayer.videoGravity = .resizeAspect
        layer?.addSublayer(playerLayer)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        playerLayer.frame = bounds
        CATransaction.commit()
    }

    override var acceptsFirstResponder: Bool { true }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .activeAlways, .inVisibleRect],
                                       owner: self, userInfo: nil))
    }

    override func mouseMoved(with event: NSEvent) {
        onPointerActivity?()
    }

    override func mouseDown(with event: NSEvent) {
        guard let window else { return }
        if event.clickCount == 2 {
            window.toggleFullScreen(nil)
        } else if !window.styleMask.contains(.fullScreen) {
            window.performDrag(with: event)
        }
    }

    /// Shrinks the window to the player's minimum width at the video's aspect ratio, or grows it back to its earlier width, keeping
    /// its top-left corner. Returns whether the window is now small.
    func toggleSmallWindow() -> Bool {
        guard let window, !window.styleMask.contains(.fullScreen),
              let size = player?.currentItem?.presentationSize, size.width > 0, size.height > 0
        else { return sizeBeforeSmall != nil }
        if let earlier = sizeBeforeSmall {
            sizeBeforeSmall = nil
            VideoWindowFit.fit(window, to: size, contentWidth: earlier.width)
            return false
        }
        sizeBeforeSmall = window.contentRect(forFrameRect: window.frame).size
        VideoWindowFit.fit(window, to: size, contentWidth: window.contentMinSize.width)
        return true
    }

    // MARK: Window

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard let window else { return }
        applyAspectRatio()
        observeFullScreen(of: window)
        DispatchQueue.main.async { [weak self] in
            guard let self, let window = self.window, !(window.firstResponder is NSText) else { return }
            window.makeFirstResponder(self)
        }
        if keyMonitor == nil {
            // A local monitor, so the keys work whichever control in the overlay last took focus.
            keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                MainActor.assumeIsolated { self?.handleKey(event) ?? false } ? nil : event
            }
        }
    }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        if newWindow == nil {
            window.map { Self.lockAspectRatio(of: $0, to: .zero) }
            if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
            keyMonitor = nil
            fullScreenObservers.forEach(NotificationCenter.default.removeObserver)
            fullScreenObservers = []
            if let window, let size = sizeBeforeSmall { Self.restore(window, toContentSize: size) }
            sizeBeforeSmall = nil
            if enteredFullScreen, let window, window.styleMask.contains(.fullScreen) { window.toggleFullScreen(nil) }
            enteredFullScreen = false
        }
        super.viewWillMove(toWindow: newWindow)
    }

    /// Gives `window` back the content size it had before it was made small, once it is out of full screen.
    private static func restore(_ window: NSWindow, toContentSize size: CGSize) {
        let isFullScreen = window.styleMask.contains(.fullScreen)
        // Deferred either way: the page behind the player needs its own minimum size back first.
        Task { @MainActor in
            if isFullScreen {
                let exits = NotificationCenter.default.notifications(named: NSWindow.didExitFullScreenNotification, object: window)
                for await _ in exits.map({ _ in () }) { break }
            }
            VideoWindowFit.resize(window, toContentSize: size)
        }
    }

    private func observeFullScreen(of window: NSWindow) {
        fullScreenObservers.forEach(NotificationCenter.default.removeObserver)
        let center = NotificationCenter.default
        // "Will enter" so a pinned window drops its level before the full-screen animation.
        fullScreenObservers = [
            center.addObserver(forName: NSWindow.willEnterFullScreenNotification, object: window, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.enteredFullScreen = true
                    self?.onFullScreenChange?(true)
                }
            },
            center.addObserver(forName: NSWindow.didExitFullScreenNotification, object: window, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.onFullScreenChange?(false) }
            },
        ]
        onFullScreenChange?(window.styleMask.contains(.fullScreen))
    }

    // MARK: Keys

    /// ← / → jump 15 seconds, S jumps past the intro, space plays or pauses, F toggles full screen, and Esc leaves full screen
    /// before it can close the player.
    /// Returns whether `event` was used.
    private func handleKey(_ event: NSEvent) -> Bool {
        guard let player, let window, event.window === window, !(window.firstResponder is NSText),
              event.modifierFlags.intersection([.command, .option, .control, .shift]).isEmpty
        else { return false }
        if event.keyCode == Self.escapeKeyCode {
            guard window.styleMask.contains(.fullScreen) else { return false }
            window.toggleFullScreen(nil)
            return true
        }
        if event.keyCode == Self.fKeyCode {
            // Holding the key down must not flip full screen back and forth.
            if !event.isARepeat { window.toggleFullScreen(nil) }
            return true
        }
        if event.keyCode == Self.sKeyCode {
            // Holding the key down must not skip several times over.
            if !event.isARepeat { player.skip(by: Self.introLength) }
            return true
        }
        switch event.specialKey {
        case .leftArrow: player.skip(by: -15)
        case .rightArrow: player.skip(by: 15)
        default:
            guard event.charactersIgnoringModifiers == " " else { return false }
            player.togglePlayPause()
        }
        return true
    }

    private static let escapeKeyCode: UInt16 = 53
    /// The F key by position, so it also works with a Russian keyboard layout.
    private static let fKeyCode: UInt16 = 3
    /// The S key by position, like F.
    private static let sKeyCode: UInt16 = 1
    /// The usual length of a series intro, in seconds; the site has no intro timings to go by.
    private static let introLength = 85.0

    // MARK: Aspect ratio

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
extension AVPlayer {
    /// Seeks by `seconds`, staying inside the video, and keeps playing or paused as before.
    func skip(by seconds: Double) {
        let duration = currentItem?.duration.seconds ?? .nan
        var target = max(0, currentTime().seconds + seconds)
        if duration.isFinite { target = min(target, max(0, duration - 1)) }
        let tolerance = CMTime(seconds: 0.5, preferredTimescale: 600)
        seek(to: CMTime(seconds: target, preferredTimescale: 600), toleranceBefore: tolerance, toleranceAfter: tolerance)
    }

    func togglePlayPause() {
        if timeControlStatus == .paused { play() } else { pause() }
    }
}
#endif
