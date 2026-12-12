import Foundation

/// Artwork URLs on the site's image CDN: `/poster/item/{small|medium|big|wide}/{id}.jpg`.
/// `wide` is 16:9 key art (up to 4K); the others are 2:3 posters.
enum Artwork {
    enum Size: String { case small, medium, big, wide }

    private static let fallbackHost = "m.staticpop.net"

    static func url(itemId: Int, size: Size, near poster: URL? = nil) -> URL? {
        let host = poster?.host ?? fallbackHost
        return URL(string: "https://\(host)/poster/item/\(size.rawValue)/\(itemId).jpg")
    }

    /// Wide art first, the large poster as a fallback.
    static func backdrop(itemId: Int, poster: URL?) -> [URL] {
        [url(itemId: itemId, size: .wide, near: poster), url(itemId: itemId, size: .big, near: poster), poster]
            .compactMap { $0 }
    }

    static func poster(itemId: Int, poster: URL?) -> [URL] {
        [url(itemId: itemId, size: .big, near: poster), poster].compactMap { $0 }
    }
}
