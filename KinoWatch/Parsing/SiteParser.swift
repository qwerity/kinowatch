import Foundation

/// Small regex-based extractors used on every page.
enum SiteParser {
    /// Reads Yii's `<meta name="csrf-param">` / `<meta name="csrf-token">` pair.
    static func csrf(in html: String) -> KinoClient.CSRFToken? {
        guard let param = firstCapture(#"<meta\s+name="csrf-param"\s+content="([^"]+)""#, in: html),
              let token = firstCapture(#"<meta\s+name="csrf-token"\s+content="([^"]+)""#, in: html)
        else { return nil }
        return KinoClient.CSRFToken(param: param, token: token)
    }

    /// The signed-in user's login, from the profile link `/users/{name}`.
    static func username(in html: String) -> String? {
        firstCapture(#"href="/users/([^"/?#]+)""#, in: html)?.removingPercentEncoding
    }

    /// The numeric title id in `/item/view/{id}/...`.
    static func itemID(in path: String) -> Int? {
        firstCapture(#"/item/view/(\d+)"#, in: path).flatMap(Int.init)
    }

    static func firstCapture(_ pattern: String, in text: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              match.numberOfRanges > 1,
              let range = Range(match.range(at: 1), in: text)
        else { return nil }
        return String(text[range])
    }
}
