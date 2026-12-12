import Foundation

/// Extracts values assigned in inline scripts, e.g. `window.PLAYER_PLAYLIST = [...];`.
enum ScriptValue {
    /// Returns the raw JSON text assigned to `window.<name>`.
    ///
    /// Arrays and objects are cut with a bracket-balanced, string-aware scan, so `]` or `;`
    /// inside string values (episode titles) can't end the value early.
    static func raw(_ name: String, in html: String) -> String? {
        let bytes = Array(html.utf8)
        guard let start = valueStart(of: name, in: bytes) else { return nil }
        let end: Int?
        switch bytes[start] {
        case UInt8(ascii: "["), UInt8(ascii: "{"): end = balancedEnd(bytes, from: start)
        default: end = scalarEnd(bytes, from: start)
        }
        guard let end, end > start else { return nil }
        return String(decoding: bytes[start..<end], as: UTF8.self)
    }

    /// Decodes the JSON assigned to `window.<name>`.
    static func decode<T: Decodable>(_ type: T.Type, _ name: String, in html: String) -> T? {
        guard let text = raw(name, in: html) else { return nil }
        return try? JSONDecoder().decode(T.self, from: Data(text.utf8))
    }

    private static func valueStart(of name: String, in bytes: [UInt8]) -> Int? {
        let needle = Array("window.\(name)".utf8)
        var i = 0
        while i + needle.count <= bytes.count {
            if bytes[i] == needle[0], Array(bytes[i..<(i + needle.count)]) == needle {
                var j = i + needle.count
                while j < bytes.count, bytes[j] == UInt8(ascii: " ") || bytes[j] == UInt8(ascii: "\t") { j += 1 }
                if j < bytes.count, bytes[j] == UInt8(ascii: "=") {
                    j += 1
                    while j < bytes.count, isSpace(bytes[j]) { j += 1 }
                    return j < bytes.count ? j : nil
                }
            }
            i += 1
        }
        return nil
    }

    private static func balancedEnd(_ bytes: [UInt8], from start: Int) -> Int? {
        var depth = 0
        var quote: UInt8?
        var escaped = false
        var i = start
        while i < bytes.count {
            let byte = bytes[i]
            if let open = quote {
                if escaped { escaped = false }
                else if byte == UInt8(ascii: "\\") { escaped = true }
                else if byte == open { quote = nil }
            } else {
                switch byte {
                case UInt8(ascii: "\""), UInt8(ascii: "'"): quote = byte
                case UInt8(ascii: "["), UInt8(ascii: "{"): depth += 1
                case UInt8(ascii: "]"), UInt8(ascii: "}"):
                    depth -= 1
                    if depth == 0 { return i + 1 }
                default: break
                }
            }
            i += 1
        }
        return nil
    }

    private static func scalarEnd(_ bytes: [UInt8], from start: Int) -> Int? {
        var i = start
        while i < bytes.count, bytes[i] != UInt8(ascii: ";"), bytes[i] != UInt8(ascii: "\n") { i += 1 }
        while i > start, isSpace(bytes[i - 1]) { i -= 1 }
        return i
    }

    private static func isSpace(_ byte: UInt8) -> Bool {
        byte == UInt8(ascii: " ") || byte == UInt8(ascii: "\t") || byte == UInt8(ascii: "\n") || byte == UInt8(ascii: "\r")
    }
}
