import SwiftUI

@main
struct KinoWatchApp: App {
    @State private var session = SessionModel(repository: Services.repository)
    @State private var player = PlayerModel(repository: Services.repository)

    var body: some Scene {
        #if os(macOS)
        Window("kino.watch", id: "main") {
            ContentView()
                .environment(session)
                .environment(player)
                // Smaller while playing, so the window can shrink to just the video; it grows back on close.
                .frame(minWidth: player.isActive ? 480 : 720, minHeight: player.isActive ? 200 : 480)
                // Tall enough for every sidebar entry.
                .launchWindowSize(atLeast: CGSize(width: 1000, height: 720))
                #if DEBUG
                .onAppear { DebugSnapshot.scheduleIfRequested() }
                #endif
        }
        .defaultSize(width: 1280, height: 820)
        .defaultLaunchBehavior(.presented)
        #else
        WindowGroup {
            ContentView()
                .environment(session)
                .environment(player)
        }
        #endif
    }
}
