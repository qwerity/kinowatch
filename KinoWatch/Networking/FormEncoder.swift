import Foundation

/// `application/x-www-form-urlencoded` encoding, matching `URLSearchParams` in the site's own scripts.
enum FormEncoder {
    private static let unreserved = CharacterSet(
        charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~"
    )

    /// Encodes ordered key/value pairs into a request body.
    /// - Parameter pairs: Form fields in the order they should be sent.
    /// - Returns: UTF-8 body data, e.g. `media_id=1&time=60`.
    static func encode(_ pairs: [(String, String)]) -> Data {
        let body = pairs
            .map { "\(escape($0.0))=\(escape($0.1))" }
            .joined(separator: "&")
        return Data(body.utf8)
    }

    private static func escape(_ value: String) -> String {
        value.addingPercentEncoding(withAllowedCharacters: unreserved) ?? value
    }
}
