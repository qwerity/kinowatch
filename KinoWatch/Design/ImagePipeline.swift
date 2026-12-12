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
    private var inflight: [String: Task<DecodedImage?, Never>] = [:]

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
        if let running = inflight[key] { return await running.value }

        let session = session
        let task = Task.detached(priority: .userInitiated) { () -> DecodedImage? in
            guard let (data, response) = try? await session.data(from: url),
                  (response as? HTTPURLResponse).map({ (200..<300).contains($0.statusCode) }) ?? true
            else { return nil }
            return Self.downsample(data, maxPixelSize: maxPixelSize)
        }
        inflight[key] = task
        let result = await task.value
        inflight[key] = nil
        if let result {
            memory.setObject(result, forKey: key as NSString, cost: result.cgImage.bytesPerRow * result.cgImage.height)
        }
        return result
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
            .task(id: urls) {
                for url in urls {
                    if let loaded = await ImagePipeline.shared.image(for: url, maxPixelSize: maxPixelSize) {
                        withAnimation(.easeOut(duration: 0.25)) { image = loaded }
                        return
                    }
                    if Task.isCancelled { return }
                }
            }
    }
}
