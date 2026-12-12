import SwiftUI

/// Account: open the full website (settings, devices, payments) or sign out.
struct AccountSheet: View {
    @Environment(SessionModel.self) private var session
    @Environment(\.dismiss) private var dismiss
    @State private var showWebsite = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Label(session.username ?? "kino.watch", systemImage: "person.crop.circle.fill")
                        .font(.headline)
                }
                Section {
                    NavigationLink {
                        WebsitePane(path: "/user/settings/profile", title: "Settings")
                    } label: {
                        Label("Account Settings", systemImage: "gearshape")
                    }
                    NavigationLink {
                        WebsitePane(path: "/device", title: "Devices")
                    } label: {
                        Label("Devices", systemImage: "laptopcomputer.and.iphone")
                    }
                    NavigationLink {
                        WebsitePane(path: "/", title: "kino.watch")
                    } label: {
                        Label("Open Website", systemImage: "globe")
                    }
                }
                Section {
                    Button("Sign Out", role: .destructive) {
                        Task {
                            await session.logOut()
                            dismiss()
                        }
                    }
                }
            }
            .navigationTitle("Account")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        #if os(macOS)
        .frame(minWidth: 520, minHeight: 560)
        #endif
    }
}

/// A site page inside the app, sharing the native session's cookies.
private struct WebsitePane: View {
    let path: String
    let title: String
    @StateObject private var store: WebViewStore

    init(path: String, title: String) {
        self.path = path
        self.title = title
        _store = StateObject(wrappedValue: WebViewStore(initialURL: AppConfig.url(path)))
    }

    var body: some View {
        WebScreen(store: store)
            .navigationTitle(title)
            .task {
                await CookieSync.exportToWebKit()
                store.reload()
            }
    }
}
