#if os(macOS)
import AppKit
import SwiftUI

/// Sizes a window's content to a video's exact aspect ratio, so the picture fills it without black bars.
enum VideoWindowFit {
    /// Resizes `window` around a video of `videoSize` (its display size, e.g. `AVPlayerItem.presentationSize`).
    ///
    /// Keeps the current width (or `contentWidth` when given) and the top-left corner where possible; grows to honour
    /// the window's minimum content size and shrinks to fit the screen, always preserving the video's aspect ratio.
    /// Does nothing in full screen or before the video's size is known.
    @MainActor
    static func fit(_ window: NSWindow, to videoSize: CGSize, contentWidth: CGFloat? = nil) {
        guard videoSize.width > 0, videoSize.height > 0, !window.styleMask.contains(.fullScreen),
              let screen = window.screen ?? NSScreen.main
        else { return }

        let width = contentWidth ?? window.contentRect(forFrameRect: window.frame).width
        let base = CGSize(width: width, height: width * videoSize.height / videoSize.width)
        let minimum = window.contentMinSize
        let chrome = window.frameRect(forContentRect: .zero).size
        let grow = max(1, minimum.width / base.width, minimum.height / base.height)
        let shrink = min(1, (screen.visibleFrame.width - chrome.width) / (base.width * grow),
                         (screen.visibleFrame.height - chrome.height) / (base.height * grow))
        let scale = grow * shrink
        resize(window, toContentSize: CGSize(width: (base.width * scale).rounded(), height: (base.height * scale).rounded()))
    }

    /// Resizes `window`'s content to `size`, keeping its top-left corner where the screen allows.
    @MainActor
    static func resize(_ window: NSWindow, toContentSize size: CGSize) {
        guard let screen = window.screen ?? NSScreen.main else { return }
        var frame = window.frameRect(forContentRect: CGRect(origin: .zero, size: size))
        frame.origin = CGPoint(x: window.frame.minX, y: window.frame.maxY - frame.height)
        window.setFrame(constrained(frame, to: screen.visibleFrame), display: true, animate: true)
    }

    /// Moves `frame` (not resizing it) so it lies inside `bounds`.
    static func constrained(_ frame: CGRect, to bounds: CGRect) -> CGRect {
        var frame = frame
        frame.origin.x = min(max(frame.minX, bounds.minX), bounds.maxX - frame.width)
        frame.origin.y = min(max(frame.minY, bounds.minY), bounds.maxY - frame.height)
        return frame
    }
}
#endif
