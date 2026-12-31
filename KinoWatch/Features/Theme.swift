import SwiftUI

/// Colors, sizes and small shared views of the app's design.
enum Theme {
    static let background = Color(red: 0.043, green: 0.051, blue: 0.071)
    static let surface = Color(red: 0.094, green: 0.106, blue: 0.137)
    static let placeholder = LinearGradient(
        colors: [Color(red: 0.12, green: 0.13, blue: 0.17), Color(red: 0.08, green: 0.09, blue: 0.12)],
        startPoint: .topLeading, endPoint: .bottomTrailing
    )
    static let accent = Color(red: 1.0, green: 0.416, blue: 0.239)
    static let gold = Color(red: 0.98, green: 0.76, blue: 0.25)

    #if os(macOS)
    static let posterWidth: CGFloat = 168
    static let episodeWidth: CGFloat = 320
    static let pagePadding: CGFloat = 32
    #else
    static let posterWidth: CGFloat = 128
    static let episodeWidth: CGFloat = 270
    static let pagePadding: CGFloat = 20
    #endif

    static let posterRadius: CGFloat = 14
}

extension Color {
    static let kinoBackground = Theme.background
    static let kinoCard = Theme.surface
}

/// Formats seconds as `1 h 02 min` / `39 min`.
func formatRuntime(_ seconds: Double) -> String {
    guard seconds.isFinite, seconds > 0 else { return "" }
    let minutes = Int(seconds / 60)
    return minutes >= 60 ? "\(minutes / 60) h \(String(format: "%02d", minutes % 60)) min" : "\(max(minutes, 1)) min"
}

/// Full-area error with a retry button.
struct ErrorStateView: View {
    let message: String
    let retry: () -> Void

    var body: some View {
        ContentUnavailableView {
            Label("Something went wrong", systemImage: "wifi.exclamationmark")
        } description: {
            Text(message)
        } actions: {
            Button("Try Again", action: retry).buttonStyle(.glassProminent)
        }
    }
}

/// Section header with an optional "See All" link.
struct SectionHeader: View {
    let title: String
    /// Catalog path behind "See All".
    var path: String?
    /// Studio or chart behind "See All", for lists that aren't the site's.
    var studio: Studio?

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            if let path {
                NavigationLink(value: CatalogRef(title: title, path: path)) { linkLabel }
                    .buttonStyle(.plain)
            } else if let studio {
                NavigationLink(value: studio) { linkLabel }
                    .buttonStyle(.plain)
            } else {
                Text(title)
            }
            Spacer()
        }
        .font(.title3.bold())
        .padding(.horizontal, Theme.pagePadding)
    }

    private var linkLabel: some View {
        HStack(spacing: 4) {
            Text(title)
            Image(systemName: "chevron.right")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(.secondary)
        }
    }
}

/// Lifts a card slightly under the pointer on macOS/iPad.
struct HoverLift: ViewModifier {
    @State private var hovering = false

    func body(content: Content) -> some View {
        content
            .scaleEffect(hovering ? 1.04 : 1)
            .shadow(color: .black.opacity(hovering ? 0.5 : 0), radius: 16, y: 8)
            .animation(.spring(response: 0.3, dampingFraction: 0.75), value: hovering)
            .onHover { hovering = $0 }
    }
}

extension View {
    func hoverLift() -> some View { modifier(HoverLift()) }
}

/// Small rating pill: "IMDb 8.1".
struct RatingPill: View {
    let label: String
    let value: String

    var body: some View {
        HStack(spacing: 3) {
            Text(label).font(.system(size: 9, weight: .heavy))
            Text(value).font(.system(size: 11, weight: .bold)).monospacedDigit()
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 3)
        .background(.black.opacity(0.55), in: Capsule())
        .foregroundStyle(label == "IMDb" ? Theme.gold : .white)
    }
}
