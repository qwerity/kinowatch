import Foundation
import ImageIO
import SwiftUI

/// Wraps a decoded image so it can cross actor boundaries.
final class DecodedImage: @unchecked Sendable {
    let cgImage: CGImage
    init(_ cgImage: CGImage) { self.cgImage = cgImage }
}

/// Downloads, downsamples (ImageIO) and caches artwork. 4K key art is decoded at display size only.
actor ImagePipeline {
    static let shared = ImagePipeline()

    private let session: URLSession
    private let memory = NSCache<NSString, DecodedImage>()
    /// Callers waiting on a download already in progress, by cache key. Plain continuations rather than shared
    /// `Task` handles: awaiting a stored detached task's value crashed optimized (Release) builds at launch.
    private var waiters: [String: [CheckedContinuation<DecodedImage?, Never>]] = [:]

    init() {
        let config = URLSessionConfiguration.default
        config.urlCache = URLCache(memoryCapacity: 64 << 20, diskCapacity: 768 << 20)
        config.requestCachePolicy = .returnCacheDataElseLoad
        session = URLSession(configuration: config)
        memory.totalCostLimit = 256 << 20
    }

    /// Returns the image at `url`, scaled so its longest side is at most `maxPixelSize`.
    func image(for url: URL, maxPixelSize: Int) async -> DecodedImage? {
        let key = "\(url.absoluteString)#\(maxPixelSize)"
        if let cached = memory.object(forKey: key as NSString) { return cached }
        if waiters[key] != nil {
            return await withCheckedContinuation { waiters[key, default: []].append($0) }
        }

        waiters[key] = []
        let result = await Self.fetch(url, session: session, maxPixelSize: maxPixelSize)
        if let result {
            memory.setObject(result, forKey: key as NSString, cost: result.cgImage.bytesPerRow * result.cgImage.height)
        }
        for waiter in waiters.removeValue(forKey: key) ?? [] { waiter.resume(returning: result) }
        return result
    }

    /// Runs off the actor, so downloads and decoding don't serialize behind each other.
    @concurrent
    private static func fetch(_ url: URL, session: URLSession, maxPixelSize: Int) async -> DecodedImage? {
        guard let (data, response) = try? await session.data(from: url),
              (response as? HTTPURLResponse).map({ (200..<300).contains($0.statusCode) }) ?? true
        else { return nil }
        return downsample(data, maxPixelSize: maxPixelSize)
    }

    private static func downsample(_ data: Data, maxPixelSize: Int) -> DecodedImage? {
        let sourceOptions = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithData(data as CFData, sourceOptions) else { return nil }
        let options = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
        ] as CFDictionary
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options).map(DecodedImage.init)
    }
}

/// Artwork view: tries each URL in order (e.g. wide art, then poster) and fades the image in.
struct ArtworkImage: View {
    let urls: [URL]
    var maxPixelSize = 700
    var alignment: Alignment = .center

    @State private var image: DecodedImage?

    init(_ url: URL?, maxPixelSize: Int = 700, alignment: Alignment = .center) {
        self.init(urls: [url].compactMap { $0 }, maxPixelSize: maxPixelSize, alignment: alignment)
    }

    init(urls: [URL], maxPixelSize: Int = 700, alignment: Alignment = .center) {
        self.urls = urls
        self.maxPixelSize = maxPixelSize
        self.alignment = alignment
    }

    var body: some View {
        Color.clear
            .overlay(alignment: alignment) {
                if let image {
                    Image(decorative: image.cgImage, scale: 1)
                        .resizable()
                        .scaledToFill()
                        .transition(.opacity)
                }
            }
            .background(Theme.placeholder)
            .clipped()
            .animation(.easeOut(duration: 0.25), value: image?.cgImage)
            // Kept as a plain assignment from a helper: the previous loop-with-early-return inside this
            // closure, assigning within `withAnimation`, crashed optimized (Release) builds.
            .task(id: urls) { image = await firstAvailableImage() }
    }

    private func firstAvailableImage() async -> DecodedImage? {
        for url in urls {
            if let loaded = await ImagePipeline.shared.image(for: url, maxPixelSize: maxPixelSize) { return loaded }
            if Task.isCancelled { return nil }
        }
        return nil
    }
}
