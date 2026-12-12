import Combine
import WebKit

/// Owns a `WKWebView` (login and the "Website" fallback tab) and exposes its navigation state to SwiftUI.
@MainActor
final class WebViewStore: NSObject, ObservableObject {
    let webView: WKWebView
    let initialURL: URL
    /// Called after each finished main-frame load.
    var onPageFinished: ((URL) -> Void)?

    @Published private(set) var title = "kino.watch"
    @Published private(set) var canGoBack = false
    @Published private(set) var canGoForward = false
    @Published private(set) var isLoading = false
    @Published private(set) var progress = 0.0
    @Published var loadError: String?

    private var observations: [NSKeyValueObservation] = []

    init(initialURL: URL) {
        self.initialURL = initialURL
        webView = WKWebView(frame: .zero, configuration: Self.makeConfiguration())
        super.init()
        webView.allowsBackForwardNavigationGestures = true
        #if DEBUG
        webView.isInspectable = true
        #endif
        observeWebView()
        load(initialURL)
    }

    func load(_ url: URL) {
        loadError = nil
        webView.load(URLRequest(url: url))
    }

    func goHome() { load(initialURL) }
    func goBack() { webView.goBack() }
    func goForward() { webView.goForward() }

    func reload() {
        loadError = nil
        if webView.url == nil { goHome() } else { webView.reload() }
    }

    func pageFinished() {
        loadError = nil
        if let url = webView.url { onPageFinished?(url) }
    }

    private static func makeConfiguration() -> WKWebViewConfiguration {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        config.applicationNameForUserAgent = "Version/18.0 Safari/605.1.15"
        config.mediaTypesRequiringUserActionForPlayback = []
        config.allowsAirPlayForMediaPlayback = true
        config.preferences.isElementFullscreenEnabled = true
        #if os(iOS)
        config.allowsInlineMediaPlayback = true
        config.allowsPictureInPictureMediaPlayback = true
        #endif
        return config
    }

    private func observeWebView() {
        observations = [
            webView.observe(\.title, options: [.new]) { [weak self] wv, _ in
                MainActor.assumeIsolated { self?.title = (wv.title?.isEmpty == false ? wv.title : nil) ?? "kino.watch" }
            },
            webView.observe(\.canGoBack, options: [.new]) { [weak self] wv, _ in
                MainActor.assumeIsolated { self?.canGoBack = wv.canGoBack }
            },
            webView.observe(\.canGoForward, options: [.new]) { [weak self] wv, _ in
                MainActor.assumeIsolated { self?.canGoForward = wv.canGoForward }
            },
            webView.observe(\.isLoading, options: [.new]) { [weak self] wv, _ in
                MainActor.assumeIsolated { self?.isLoading = wv.isLoading }
            },
            webView.observe(\.estimatedProgress, options: [.new]) { [weak self] wv, _ in
                MainActor.assumeIsolated { self?.progress = wv.estimatedProgress }
            },
        ]
    }
}
