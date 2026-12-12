import Foundation

/// Lenient decoding for the site's JSON, where numbers sometimes arrive as strings and values may be null.
extension KeyedDecodingContainer {
    func flexInt(_ key: Key) -> Int? {
        if let value = try? decodeIfPresent(Int.self, forKey: key) { return value }
        if let value = try? decodeIfPresent(Double.self, forKey: key), value.isFinite { return Int(value) }
        if let text = try? decodeIfPresent(String.self, forKey: key) {
            return Int(text) ?? Double(text).flatMap { $0.isFinite ? Int($0) : nil }
        }
        return nil
    }

    func flexDouble(_ key: Key) -> Double? {
        if let value = try? decodeIfPresent(Double.self, forKey: key), value.isFinite { return value }
        if let text = try? decodeIfPresent(String.self, forKey: key) { return Double(text) }
        return nil
    }

    func flexBool(_ key: Key) -> Bool? {
        if let value = try? decodeIfPresent(Bool.self, forKey: key) { return value }
        if let value = flexInt(key) { return value != 0 }
        if let text = try? decodeIfPresent(String.self, forKey: key) { return text.lowercased() == "true" }
        return nil
    }

    func flexString(_ key: Key) -> String? {
        if let text = try? decodeIfPresent(String.self, forKey: key) {
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        }
        return flexInt(key).map(String.init)
    }

    /// Decodes absolute, protocol-relative (`//host/x`) and site-relative (`/x`) URLs.
    func flexURL(_ key: Key) -> URL? {
        guard let text = flexString(key) else { return nil }
        if text.hasPrefix("//") { return URL(string: "https:" + text) }
        return URL(string: text, relativeTo: AppConfig.baseURL)?.absoluteURL
    }
}
