#if os(macOS)
import AppKit
import SwiftUI

/// In-window macOS player: the video over the whole window, with self-hiding bars: close, title, next episode,
/// fitting the window to the video and pinning at the top; playback controls at the bottom.
struct PlayerOverlay: View {
    @Environment(PlayerModel.self) private var model
    /// Not persisted: every launch and every player session starts unpinned.
    @State private var keepOnTop = false
    @State private var isFullScreen = false
    @State private var chromeVisible = true
    /// Whether the pointer is over one of the bars, which keeps them up.
    @State private var overBars = false
    @State private var lastActivity = Date.now
    @State private var surface = PlayerSurfaceController()

    var body: some View {
        PlayerSurface(player: model.player, controller: surface, isFullScreen: $isFullScreen, onPointerActivity: showBars)
            // A full-screen window has its own space; a floating level would only get in the way there.
            .windowPinned(keepOnTop && !isFullScreen)
            .overlay {
                if let failure = model.failure {
                    ContentUnavailableView("Can't play", systemImage: "exclamationmark.triangle", description: Text(failure))
                } else if model.isBuffering {
                    ProgressView()
                        .controlSize(.large)
                        .allowsHitTesting(false)
                }
            }
            .overlay(alignment: .top) {
                chrome
                    .onHover { overBars = $0 }
                    .barVisibility(chromeVisible)
            }
            .overlay(alignment: .bottom) {
                PlayerControls(player: model.player, surface: surface, isFullScreen: isFullScreen)
                    .padding(.horizontal, 12)
                    .padding(.bottom, 12)
                    .onHover { overBars = $0 }
                    .barVisibility(chromeVisible)
            }
            .background(.black)
            .ignoresSafeArea()
            .task(id: lastActivity) {
                try? await Task.sleep(for: .seconds(2.5))
                guard !Task.isCancelled, !overBars else { return }
                chromeVisible = false
                NSCursor.setHiddenUntilMouseMoves(true)
            }
            .onChange(of: overBars) { if !overBars { lastActivity = .now } }
    }

    /// Shows the bars and restarts their hide timer.
    private func showBars() {
        if !chromeVisible { chromeVisible = true }
        // Throttled: each write restarts the hide timer and re-renders the overlay.
        if lastActivity.timeIntervalSinceNow < -0.5 { lastActivity = .now }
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
        .background(
            LinearGradient(colors: [.black.opacity(0.6), .clear], startPoint: .top, endPoint: .bottom)
                .gesture(WindowDragGesture())
        )
    }
}

private extension View {
    /// Fades a player bar in and out; a hidden bar takes no clicks.
    func barVisibility(_ visible: Bool) -> some View {
        opacity(visible ? 1 : 0)
            .allowsHitTesting(visible)
            .animation(.easeInOut(duration: 0.25), value: visible)
    }
}
#endif
