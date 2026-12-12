#if DEBUG && os(macOS)
import AppKit
import OSLog

private let snapLog = Logger(subsystem: AppConfig.bundleID, category: "snapshot")

/// Debug aid: with `KINO_SNAPSHOT=<name>` in the environment, writes the main window to `<container tmp>/<name>.png` after a delay.
enum DebugSnapshot {
    @MainActor
    static func scheduleIfRequested() {
        guard let name = ProcessInfo.processInfo.environment["KINO_SNAPSHOT"], !name.isEmpty else { return }
        snapLog.debug("snapshot: scheduled \(name, privacy: .public)")
        Task { @MainActor in
            let delay = ProcessInfo.processInfo.environment["KINO_SNAPSHOT_DELAY"].flatMap(Double.init) ?? 9
            try? await Task.sleep(for: .seconds(delay))
            guard let window = NSApp.windows.first(where: { $0.isVisible && $0.contentView != nil }),
                  let view = window.contentView?.superview ?? window.contentView,
                  let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)
            else {
                snapLog.error("snapshot: no window (\(NSApp.windows.count) windows)")
                return
            }
            view.cacheDisplay(in: view.bounds, to: rep)
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(name).png")
            do {
                try rep.representation(using: .png, properties: [:])?.write(to: url)
                snapLog.debug("snapshot: wrote \(url.path, privacy: .public)")
            } catch {
                snapLog.error("snapshot: write failed \(error.localizedDescription, privacy: .public)")
            }
            NSApp.terminate(nil)
        }
    }
}
#endif
