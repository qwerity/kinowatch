#if os(macOS)
import AppKit
import SwiftUI

extension View {
    /// Floats the hosting window above other apps' windows while `pinned`; the window returns to the normal
    /// level when `pinned` turns off or this view leaves the window.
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

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        if newWindow == nil { window?.level = .normal }
        super.viewWillMove(toWindow: newWindow)
    }

    private func apply() {
        window?.level = pinned ? .floating : .normal
    }
}
#endif
