#if os(macOS)
import AVKit
import SwiftUI

/// In-window macOS player: AVPlayerView over the whole window with system controls,
/// PiP, full screen and track menus, plus a self-hiding bar for close, next episode, fitting the window
/// to the video and pinning.
struct PlayerOverlay: View {
    @Environment(PlayerModel.self) private var model
    @AppStorage(WindowPin.storageKey) private var keepOnTop = false
    @State private var chromeVisible = true
    @State private var lastActivity = Date.now

    var body: some View {
        PlayerSurface(player: model.player)
            .overlay {
                if let failure = model.failure {
                    ContentUnavailableView("Can't play", systemImage: "exclamationmark.triangle", description: Text(failure))
                }
            }
            .overlay(alignment: .top) {
                chrome
                    .opacity(chromeVisible ? 1 : 0)
                    .animation(.easeInOut(duration: 0.25), value: chromeVisible)
            }
            .background(.black)
            .ignoresSafeArea()
            .onContinuousHover { phase in
                guard case .active = phase else { return }
                if !chromeVisible { chromeVisible = true }
                // Throttled: each write restarts the hide timer and re-renders the overlay.
                if lastActivity.timeIntervalSinceNow < -0.5 { lastActivity = .now }
            }
            .task(id: lastActivity) {
                try? await Task.sleep(for: .seconds(2.5))
                if !Task.isCancelled { chromeVisible = false }
            }
    }

    private var chrome: some View {
        HStack(spacing: 12) {
            Button {
                model.stop()
            } label: {
                Image(systemName: "xmark").frame(width: 18, height: 18)
            }
            .keyboardShortcut(.cancelAction)
            .help("Close Player (Esc)")

            Text(model.nowPlayingTitle)
                .font(.headline)
                .lineLimit(1)
                .shadow(color: .black.opacity(0.6), radius: 6)

            Spacer(minLength: 12)

            if model.hasNext {
                Button {
                    model.playNext()
                } label: {
                    Label("Next Episode", systemImage: "forward.end.fill")
                }
                .keyboardShortcut("n", modifiers: [.command, .shift])
            }

            Button {
                // Only reachable from this window's bar or shortcut, so the key window is the player's window.
                if let window = NSApp.keyWindow, !(window is NSPanel), let item = model.player.currentItem {
                    VideoWindowFit.fit(window, to: item.presentationSize)
                }
            } label: {
                Image(systemName: "aspectratio").frame(width: 18, height: 18)
            }
            .keyboardShortcut("0", modifiers: .command)
            .help("Fit Window to Video (⌘0)")

            Toggle(isOn: $keepOnTop) {
                Image(systemName: keepOnTop ? "pin.fill" : "pin").frame(width: 18, height: 18)
            }
            .toggleStyle(.button)
            .help("Keep Window on Top")
        }
        .buttonStyle(.glass)
        .padding(.horizontal, 20)
        .padding(.top, 14)
        .padding(.bottom, 40)
        .background(LinearGradient(colors: [.black.opacity(0.6), .clear], startPoint: .top, endPoint: .bottom))
    }
}

private struct PlayerSurface: NSViewRepresentable {
    let player: AVPlayer

    func makeNSView(context: Context) -> AVPlayerView {
        let view = AVPlayerView()
        view.player = player
        view.controlsStyle = .floating
        view.allowsPictureInPicturePlayback = true
        view.showsFullScreenToggleButton = true
        view.showsSharingServiceButton = false
        return view
    }

    func updateNSView(_ view: AVPlayerView, context: Context) {
        if view.player !== player { view.player = player }
    }
}
#endif
