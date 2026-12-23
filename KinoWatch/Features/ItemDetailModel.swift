import Observation
import SwiftUI

/// State and actions of the title screen.
@MainActor
@Observable
final class ItemDetailModel {
    let ref: ItemRef
    private(set) var detail: ItemDetail?
    private(set) var episodes: [Episode] = []
    private(set) var selectedSeason: Int?
    private(set) var error: String?
    private(set) var actionError: String?
    private(set) var isLoadingSeason = false
    private(set) var isStartingPlayback = false
    @ObservationIgnored private let repository: any KinoRepository

    init(ref: ItemRef, repository: any KinoRepository = Services.repository) {
        self.ref = ref
        self.repository = repository
    }

    /// The episode "Play" starts: the first unfinished one in the selected season (as the site does).
    var nextUp: Episode? {
        episodes.first { !$0.isCompleted } ?? episodes.first
    }

    func load() async {
        do {
            let detail = try await repository.item(id: ref.id)
            self.detail = detail
            selectedSeason = detail.currentSeason ?? detail.seasons.last?.number
            episodes = detail.playlist
            isLoadingSeason = false
            error = nil
        } catch is CancellationError {
            return
        } catch {
            self.error = error.localizedDescription
        }
    }

    func selectSeason(_ season: Int) async {
        guard season != selectedSeason else { return }
        selectedSeason = season
        // After a failure the old episodes stay on screen, so their season's chip is selected again.
        if await !reloadSeason(), selectedSeason == season, let shown = episodes.first?.season { selectedSeason = shown }
    }

    /// Re-reads the selected season (after playback, to show new progress). A response for a season that is no
    /// longer selected is dropped. Returns `false` when loading failed.
    @discardableResult
    func reloadSeason() async -> Bool {
        guard let season = selectedSeason, detail != nil else { return true }
        isLoadingSeason = true
        defer { if season == selectedSeason { isLoadingSeason = false } }
        do {
            let loaded = try await repository.episodes(itemId: ref.id, season: season)
            if season == selectedSeason { episodes = loaded }
            return true
        } catch is CancellationError {
            return false
        } catch {
            if season == selectedSeason { actionError = error.localizedDescription }
            return false
        }
    }

    /// Fetches fresh stream links for the episode's season and starts playback.
    func play(_ episode: Episode, with player: PlayerModel) async {
        guard let detail, !isStartingPlayback else { return }
        isStartingPlayback = true
        defer { isStartingPlayback = false }
        do {
            let fresh = try await repository.episodes(itemId: ref.id, season: episode.season)
            let start = fresh.firstIndex { $0.mediaId == episode.mediaId } ?? 0
            guard !fresh.isEmpty else { throw KinoError.parse("the stream links") }
            player.play(fresh, startAt: start, item: ItemRef(id: ref.id, title: detail.title, posterURL: detail.posterURL ?? ref.posterURL))
        } catch {
            actionError = error.localizedDescription
        }
    }

    func setWatched(_ episode: Episode, _ watched: Bool) async {
        guard let index = episodes.firstIndex(where: { $0.id == episode.id }) else { return }
        let previous = episodes[index]
        episodes[index].isCompleted = watched
        if !watched { episodes[index].marktime = 0 }
        do {
            try await repository.setWatched(mediaId: episode.mediaId, watched: watched)
        } catch {
            // Looked up again: another season may have been loaded meanwhile.
            if let index = episodes.firstIndex(where: { $0.id == episode.id }) { episodes[index] = previous }
            actionError = error.localizedDescription
        }
    }

    func setSeasonWatched(_ watched: Bool) async {
        guard let season = detail?.seasons.first(where: { $0.number == selectedSeason }) else { return }
        let previous = episodes
        for index in episodes.indices { episodes[index].isCompleted = watched }
        do {
            try await repository.setSeasonWatched(seasonId: season.seasonId, watched: watched)
            if let i = detail?.seasons.firstIndex(where: { $0.number == season.number }) {
                detail?.seasons[i].allWatched = watched
            }
        } catch {
            if selectedSeason == season.number { episodes = previous }
            actionError = error.localizedDescription
        }
    }

    func toggleWatchlist() async {
        guard let subscribed = detail?.isSubscribed else { return }
        detail?.isSubscribed = !subscribed
        do {
            try await repository.setSubscribed(itemId: ref.id, subscribed: !subscribed)
        } catch {
            detail?.isSubscribed = subscribed
            actionError = error.localizedDescription
        }
    }

    func toggleFolder(_ folder: FolderMembership) async {
        guard let index = detail?.folders.firstIndex(where: { $0.id == folder.id }) else { return }
        detail?.folders[index].isMember.toggle()
        do {
            try await repository.toggleFolder(folderId: folder.id, itemId: ref.id)
        } catch {
            detail?.folders[index].isMember.toggle()
            actionError = error.localizedDescription
        }
    }

    func clearActionError() { actionError = nil }
}
