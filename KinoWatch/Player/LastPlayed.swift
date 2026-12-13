import Foundation

/// The title whose video was last started and not yet watched to the end, so the next launch can reopen its page.
enum LastPlayed {
    private static let key = "lastPlayedItem"

    /// The remembered title, or `nil` when nothing is unfinished.
    static func load() -> ItemRef? {
        UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode(ItemRef.self, from: $0) }
    }

    static func save(_ ref: ItemRef) {
        guard let data = try? JSONEncoder().encode(ref) else { return }
        UserDefaults.standard.set(data, forKey: key)
    }

    /// Forgets the title once it has been finished.
    static func clear(itemId: Int) {
        guard load()?.id == itemId else { return }
        UserDefaults.standard.removeObject(forKey: key)
    }
}
