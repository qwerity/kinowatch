import SwiftUI

/// A web page with a progress bar and an error overlay, used for login and the "Website" tab.
struct WebScreen: View {
    @ObservedObject var store: WebViewStore

    var body: some View {
        WebView(store: store)
            .overlay(alignment: .top) {
                if store.isLoading {
                    ProgressView(value: store.progress)
                        .progressViewStyle(.linear)
                        .frame(height: 2)
                }
            }
            .overlay {
                if let message = store.loadError {
                    ErrorStateView(message: message) { store.reload() }
                        .background(Color.kinoBackground)
                }
            }
            .background(Color.kinoBackground.ignoresSafeArea())
    }
}
