#if os(macOS)
import AppKit
import SwiftUI

extension View {
    /// Calls `action` when the sidebar row that is already selected is clicked again, which the sidebar TabView
    /// does not report through its selection binding.
    func onSidebarReselect(_ action: @escaping () -> Void) -> some View {
        background(SidebarReselectMonitor(action: action))
    }
}

private struct SidebarReselectMonitor: NSViewRepresentable {
    let action: () -> Void

    func makeNSView(context: Context) -> SidebarReselectView {
        let view = SidebarReselectView()
        view.action = action
        return view
    }

    func updateNSView(_ view: SidebarReselectView, context: Context) {
        view.action = action
    }
}

private final class SidebarReselectView: NSView {
    var action: (() -> Void)?
    private var monitor: Any?

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil, monitor == nil {
            // Seen before the sidebar handles the click, so the row is still marked selected only when it already was.
            monitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { [weak self] event in
                MainActor.assumeIsolated { self?.check(event) }
                return event
            }
        }
    }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        if newWindow == nil, let monitor {
            NSEvent.removeMonitor(monitor)
            self.monitor = nil
        }
        super.viewWillMove(toWindow: newWindow)
    }

    private func check(_ event: NSEvent) {
        guard let window, event.window === window, event.clickCount == 1,
              let hit = window.contentView?.hitTest(event.locationInWindow)
        else { return }
        var view: NSView? = hit
        while let current = view {
            if let sidebar = current as? NSOutlineView {
                let row = sidebar.row(at: sidebar.convert(event.locationInWindow, from: nil))
                guard row >= 0, sidebar.isRowSelected(row) else { return }
                DispatchQueue.main.async { [weak self] in self?.action?() }
                return
            }
            view = current.superview
        }
    }
}
#endif
