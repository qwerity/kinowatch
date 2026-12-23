import SwiftUI

/// One group of networks or studios as logo tiles.
struct StudiosScreen: View {
    let group: StudioGroup

    private let columns = [GridItem(.adaptive(minimum: 140, maximum: 220), spacing: 16, alignment: .top)]

    var body: some View {
        ScrollView {
            LazyVGrid(columns: columns, spacing: 18) {
                ForEach(group.studios) { studio in
                    NavigationLink { StudioScreen(studio: studio) } label: { tile(studio) }
                        .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, Theme.pagePadding)
            .padding(.vertical, 16)
            Text("Lists and logos come from TMDB. This product uses the TMDB API but is not endorsed or certified by TMDB.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.horizontal, Theme.pagePadding)
                .padding(.bottom, 16)
        }
        .background(Theme.background)
        .navigationTitle(group.title)
    }

    private func tile(_ studio: Studio) -> some View {
        VStack(spacing: 8) {
            StudioLogo(url: studio.logoURL)
                .hoverLift()
            Text(studio.title)
                .font(.footnote.weight(.semibold))
                .lineLimit(1)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// A logo on a plate that contrasts with it: light, or dark for white logos.
private struct StudioLogo: View {
    let url: URL?
    @State private var logo: DecodedImage?
    @State private var isLight = false

    var body: some View {
        RoundedRectangle(cornerRadius: Theme.posterRadius, style: .continuous)
            .fill(logo == nil || isLight ? Theme.surface : Color(white: 0.94))
            .frame(height: 92)
            .overlay {
                if let logo {
                    Image(decorative: logo.cgImage, scale: 1)
                        .resizable()
                        .scaledToFit()
                        .padding(.horizontal, 20)
                        .padding(.vertical, 18)
                } else {
                    Image(systemName: "building.2").font(.title2).foregroundStyle(.secondary)
                }
            }
            .task(id: url) {
                guard let url, let image = await ImagePipeline.shared.image(for: url, maxPixelSize: 300) else { return }
                isLight = Self.isLight(image.cgImage)
                logo = image
            }
    }

    /// Whether the visible pixels of `image` are nearly white on average.
    private static func isLight(_ image: CGImage) -> Bool {
        let side = 32
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        let drawn = pixels.withUnsafeMutableBytes { buffer in
            guard let context = CGContext(
                data: buffer.baseAddress, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
            return true
        }
        guard drawn else { return false }
        var color = 0, alpha = 0
        for pixel in stride(from: 0, to: pixels.count, by: 4) {
            color += Int(pixels[pixel]) + Int(pixels[pixel + 1]) + Int(pixels[pixel + 2])
            alpha += Int(pixels[pixel + 3])
        }
        return alpha > 0 && Double(color) / Double(alpha * 3) > 0.8
    }
}
