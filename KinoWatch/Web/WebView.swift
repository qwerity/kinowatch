import SwiftUI
import WebKit

#if os(iOS)
/// Hosts the store's `WKWebView` in SwiftUI, with pull-to-refresh.
struct WebView: UIViewRepresentable {
    @ObservedObject var store: WebViewStore

    func makeCoordinator() -> WebCoordinator { WebCoordinator(store: store) }

    func makeUIView(context: Context) -> WKWebView {
        let webView = store.webView
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator
        webView.isOpaque = false
        webView.backgroundColor = .clear
        let refresh = UIRefreshControl()
        refresh.addAction(UIAction { [weak store, weak refresh] _ in
            store?.reload()
            refresh?.endRefreshing()
        }, for: .valueChanged)
        webView.scrollView.refreshControl = refresh
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {}
}
#else
/// Hosts the store's `WKWebView` in SwiftUI.
struct WebView: NSViewRepresentable {
    @ObservedObject var store: WebViewStore

    func makeCoordinator() -> WebCoordinator { WebCoordinator(store: store) }

    func makeNSView(context: Context) -> WKWebView {
        let webView = store.webView
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator
        webView.underPageBackgroundColor = NSColor(Color.kinoBackground)
        return webView
    }

    func updateNSView(_ webView: WKWebView, context: Context) {}
}
#endif
