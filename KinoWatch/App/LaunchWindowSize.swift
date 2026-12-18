#if os(macOS)
import AppKit
import SwiftUI

extension View {
    /// At launch, grows the hosting window to at least `minimum` content size, so a window last left small
    /// (e.g. shrunk to a video) reopens with the whole sidebar in view. Larger windows are left as they are.
    func launchWindowSize(atLeast minimum: CGSize) -> some View {
        background(LaunchWindowSizer(minimum: minimum))
    }
}

private struct LaunchWindowSizer: NSViewRepresentable {
    let minimum: CGSize

    func makeNSView(context: Context) -> LaunchWindowSizerView {
        let view = LaunchWindowSizerView()
        view.minimum = minimum
        return view
    }

    func updateNSView(_ view: LaunchWindowSizerView, context: Context) {}
}

private final class LaunchWindowSizerView: NSView {
    var minimum: CGSize = .zero
    /// Once per launch, not each time the view rejoins a window.
    private static var didApply = false

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard window != nil, !Self.didApply else { return }
        Self.didApply = true
        // Deferred until the window's restored frame has been applied.
        DispatchQueue.main.async { [weak self] in
            guard let self, let window = self.window else { return }
            Self.grow(window, toAtLeast: self.minimum)
        }
    }

    /// Enlarges `window`'s content to `minimum` where it is smaller, keeping the top-left corner and staying on screen.
    private static func grow(_ window: NSWindow, toAtLeast minimum: CGSize) {
        guard !window.styleMask.contains(.fullScreen), let screen = window.screen ?? NSScreen.main else { return }
        let content = window.contentRect(forFrameRect: window.frame).size
        guard content.width < minimum.width || content.height < minimum.height else { return }
        let bounds = screen.visibleFrame
        var frame = window.frameRect(forContentRect: CGRect(origin: .zero, size: CGSize(
            width: max(content.width, minimum.width),
            height: max(content.height, minimum.height)
        )))
        frame.size.width = min(frame.width, bounds.width)
        frame.size.height = min(frame.height, bounds.height)
        frame.origin = CGPoint(x: window.frame.minX, y: window.frame.maxY - frame.height)
        window.setFrame(VideoWindowFit.constrained(frame, to: bounds), display: true)
    }
}
#endif
