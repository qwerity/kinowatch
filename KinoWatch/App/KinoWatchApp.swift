import SwiftUI

@main
struct KinoWatchApp: App {
    @State private var session = SessionModel(repository: Services.repository)
    @State private var player = PlayerModel(repository: Services.repository)
    #if os(macOS)
    @AppStorage(WindowPin.storageKey) private var keepOnTop = false
    #endif

    var body: some Scene {
        #if os(macOS)
        Window("kino.watch", id: "main") {
            ContentView()
                .environment(session)
                .environment(player)
                // Smaller while playing, so the window can shrink to just the video; it grows back on close.
                .frame(minWidth: player.isActive ? 480 : 720, minHeight: player.isActive ? 200 : 480)
                .windowPinned(keepOnTop)
                #if DEBUG
                .onAppear { DebugSnapshot.scheduleIfRequested() }
                #endif
        }
        .defaultSize(width: 1280, height: 820)
        .defaultLaunchBehavior(.presented)
        .commands {
            CommandGroup(after: .windowArrangement) {
                Toggle("Keep on Top", isOn: $keepOnTop)
                    .keyboardShortcut("t", modifiers: [.command, .option])
            }
        }
        #else
        WindowGroup {
            ContentView()
                .environment(session)
                .environment(player)
        }
        #endif
    }
}
