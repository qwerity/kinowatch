import Foundation
#if os(iOS)
import UIKit
#else
import AppKit
#endif

/// Hands a URL over to the system (default browser, Mail, etc.).
@MainActor
enum ExternalOpener {
    static func open(_ url: URL) {
        #if os(iOS)
        UIApplication.shared.open(url)
        #else
        NSWorkspace.shared.open(url)
        #endif
    }
}
