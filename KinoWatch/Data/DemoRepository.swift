#if DEBUG
import Foundation

/// Sample data for UI work without a session (launch with `-demo`). Uses real title ids so public artwork loads.
struct DemoRepository: KinoRepository {
    private static let titles: [(Int, String, String, Int?)] = [
        (97351, "Перси Джексон и Олимпийцы", "Percy Jackson and the Olympians", 1),
        (113461, "Тёмный демон", "Tougen Anki", 2),
        (8668, "Клан Сопрано", "The Sopranos", nil),
        (75412, "Шайка", "Yellowjackets", 3),
        (81745, "Миньоны: Грювитация", "Minions: The Rise of Gru", nil),
        (100468, "Дюна: Часть вторая", "Dune: Part Two", nil),
    ]

    private static func items() -> [CatalogItem] {
        titles.map { id, title, original, fresh in
            CatalogItem(
                id: id, path: "/item/view/\(id)", title: title, originalTitle: original,
                posterURL: URL(string: "https://m.staticpop.net/poster/item/medium/\(id).jpg"),
                newEpisodes: fresh, flags: ["4K"], typeLabel: nil, plot: nil, isWatched: fresh == nil,
                imdbRating: "8.\(id % 9)", kinopoiskRating: nil
            )
        }
    }

    func username() async throws -> String { "demo" }
    func catalog(path: String) async throws -> CatalogPage { CatalogPage(items: Self.items().shuffled(), nextPath: nil) }
    func search(_ query: String) async throws -> CatalogPage { CatalogPage(items: Self.items(), nextPath: nil) }
    func folders() async throws -> [BookmarkFolder] {
        ["cartoons", "ksh", "на будущее", "classics"].enumerated().map { BookmarkFolder(id: $0.offset, title: $0.element, count: 10 + $0.offset * 7) }
    }

    func item(id: Int) async throws -> ItemDetail {
        let base = Self.titles.first { $0.0 == id } ?? Self.titles[0]
        let episodes = try await self.episodes(itemId: id, season: 3)
        return ItemDetail(
            id: id, title: base.1, originalTitle: base.2,
            posterURL: URL(string: "https://m.staticpop.net/poster/item/medium/\(id).jpg"),
            plot: "Греческий бог Зевс обвиняет двенадцатилетнего Перси Джексона в краже своей молнии. Чтобы вернуть её и предотвратить войну богов, Перси отправляется в опасное путешествие через всю Америку вместе с друзьями.",
            chips: ["2023", "S03E07", "UHD 4K", "AC3", "12+"],
            info: [
                InfoRow(label: "Всего", value: "3 сезона и 24 эпизода"),
                InfoRow(label: "Статус", value: "в эфире"),
                InfoRow(label: "Год выхода", value: "2023"),
                InfoRow(label: "Страна", value: "США"),
                InfoRow(label: "Жанр", value: "Боевик, Фэнтези, Семейный"),
            ],
            seasons: (1...3).map { Self.season($0) },
            currentSeason: 3, playlist: episodes, startIndex: 6, isSubscribed: true,
            folders: [FolderMembership(id: 1, title: "ksh", isMember: true), FolderMembership(id: 2, title: "на будущее", isMember: false)],
            trailerURL: URL(string: "https://example.invalid/trailer.m3u8")
        )
    }

    func episodes(itemId: Int, season: Int) async throws -> [Episode] {
        let json = (1...8).map { n in
            """
            {"id":\(itemId),"media_id":\(itemId * 100 + n),"manifest":"https://example.invalid/\(n).m3u8","title":"Demo",
            "episode_title":"Эпизод \(n): название серии","thumb":"https://m.staticpop.net/poster/item/wide/\(itemId).jpg",
            "duration":2377,"season":\(season),"episode":\(n),"completed":\(n < 6 ? 1 : 0),"marktime":\(n == 6 ? 1200 : 0)}
            """
        }.joined(separator: ",")
        return try JSONDecoder().decode([Episode].self, from: Data("[\(json)]".utf8))
    }

    private static func season(_ n: Int) -> Season {
        try! JSONDecoder().decode(Season.self, from: Data(#"{"season":\#(n),"season_id":\#(n),"count":8,"allWatched":\#(n < 3)}"#.utf8))
    }

    func saveProgress(mediaId: Int, seconds: Int) async throws {}
    func setWatched(mediaId: Int, watched: Bool) async throws {}
    func setSeasonWatched(seasonId: Int, watched: Bool) async throws {}
    func setSubscribed(itemId: Int, subscribed: Bool) async throws {}
    func toggleFolder(folderId: Int, itemId: Int) async throws {}
}
#endif
