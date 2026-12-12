#if os(macOS)
import AppKit
import SwiftUI

/// "Keep on Top": floats the main window above other apps' windows while enabled.
enum WindowPin {
    static let storageKey = "keepWindowOnTop"
}

extension View {
    /// Sets the hosting window's level to floating when `pinned`, normal otherwise.
    func windowPinned(_ pinned: Bool) -> some View {
        background(WindowLevelSetter(pinned: pinned))
    }
}

private struct WindowLevelSetter: NSViewRepresentable {
    let pinned: Bool

    func makeNSView(context: Context) -> WindowLevelView {
        let view = WindowLevelView()
        view.pinned = pinned
        return view
    }

    func updateNSView(_ view: WindowLevelView, context: Context) {
        view.pinned = pinned
    }
}

/// Applies the level as soon as it joins a window and whenever `pinned` changes.
private final class WindowLevelView: NSView {
    var pinned = false {
        didSet { if pinned != oldValue { apply() } }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        apply()
    }

    private func apply() {
        window?.level = pinned ? .floating : .normal
    }
}
#endif
