import AVFoundation
import Observation
import OSLog

private let playerLog = Logger(subsystem: AppConfig.bundleID, category: "player")

/// Plays a queue of episodes with AVPlayer and keeps kino.watch progress in sync,
/// following the site's player: position after 60 s in ≥10 s steps, flush on pause,
/// "watched" near the end, then auto-advance to the next episode.
@MainActor
@Observable
final class PlayerModel {
    private(set) var queue: [Episode] = []
    private(set) var index = 0
    private(set) var showTitle = ""
    private(set) var failure: String?
    /// Whether playback is waiting for data (starting up or rebuffering).
    private(set) var isBuffering = false
    /// Whether the video has reached the part that counts as watched, usually the credits.
    private(set) var isEnding = false
    /// Incremented on every `play` call so the UI knows to present the player.
    private(set) var presentationToken = 0

    let player = AVPlayer()

    @ObservationIgnored let repository: any KinoRepository
    @ObservationIgnored private var timeObserver: Any?
    @ObservationIgnored private var endObserver: NSObjectProtocol?
    @ObservationIgnored private var statusObservation: NSKeyValueObservation?
    @ObservationIgnored private var rateObservation: NSKeyValueObservation?
    @ObservationIgnored private var lastSentTime: Double?
    @ObservationIgnored private var completedSent = Set<Int>()
    @ObservationIgnored private var item: ItemRef?
    @ObservationIgnored private let audioMemory = AudioTrackMemory()

    private static let minTimeBeforeSend = 60.0
    private static let minDeltaBetweenSends = 10.0
    private static let completedFraction = 0.95

    init(repository: any KinoRepository) {
        self.repository = repository
        player.allowsExternalPlayback = true
        rateObservation = player.observe(\.timeControlStatus, options: [.new]) { [weak self] player, _ in
            MainActor.assumeIsolated {
                if player.timeControlStatus == .paused { self?.flushProgress() }
                self?.isBuffering = player.timeControlStatus == .waitingToPlayAtSpecifiedRate
            }
        }
    }

    var current: Episode? { queue.indices.contains(index) ? queue[index] : nil }
    var hasNext: Bool { index + 1 < queue.count }
    var isActive: Bool { current != nil }
    /// The media id to save progress under; `nil` for trailers.
    private var trackedMediaId: Int? { current.flatMap { $0.isTrailer ? nil : $0.mediaId } }

    /// Display title for the current video, e.g. "Show — S03E07 Episode name".
    var nowPlayingTitle: String {
        guard let episode = current else { return showTitle }
        let parts = [episode.code, episode.episodeTitle].compactMap { $0 }
        return parts.isEmpty ? showTitle : "\(showTitle) — \(parts.joined(separator: " "))"
    }

    /// Starts playback of `episodes[startIndex]` of `item`, resuming from its saved position.
    func play(_ episodes: [Episode], startAt startIndex: Int, item: ItemRef) {
        guard episodes.indices.contains(startIndex) else { return }
        flushProgress()
        queue = episodes
        index = startIndex
        showTitle = item.title
        self.item = item
        configureAudioSession()
        load()
        presentationToken += 1
        if trackedMediaId != nil { LastPlayed.save(item) }
    }

    func playNext() {
        guard hasNext else { return }
        flushProgress()
        index += 1
        load()
    }

    /// Saves the position and tears playback down (player dismissed).
    func stop() {
        flushProgress()
        player.pause()
        detachItemObservers()
        player.replaceCurrentItem(with: nil)
        queue = []
        index = 0
    }

    private func load() {
        guard let episode = current else { return }
        failure = nil
        isEnding = false
        detachItemObservers()
        guard let url = episode.manifest else {
            player.replaceCurrentItem(with: nil)
            failure = "This video has no stream link."
            return
        }
        let cookies = HTTPCookieStorage.shared.cookies(for: url) ?? []
        let asset = AVURLAsset(url: url, options: [AVURLAssetHTTPCookiesKey: cookies])
        let item = AVPlayerItem(asset: asset)
        // A minute ahead rides out short network hiccups without stalling playback.
        item.preferredForwardBufferDuration = 60
        #if os(iOS)
        item.externalMetadata = metadata(for: episode)
        #endif
        attachItemObservers(item)
        if episode.season > 0, let series = self.item { audioMemory.attach(to: item, seriesId: series.id) }
        player.replaceCurrentItem(with: item)
        lastSentTime = nil

        let resume = episode.isCompleted ? 0 : episode.marktime
        if resume > 5, episode.duration <= 0 || resume < episode.duration - 30 {
            player.seek(to: CMTime(seconds: resume, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
        }
        player.play()
        playerLog.debug("player: loading media \(episode.mediaId), resume=\(Int(resume))")
    }

    private func attachItemObservers(_ item: AVPlayerItem) {
        statusObservation = item.observe(\.status, options: [.new]) { [weak self] item, _ in
            MainActor.assumeIsolated {
                switch item.status {
                case .readyToPlay: playerLog.debug("player: readyToPlay")
                case .failed:
                    let message = item.error?.localizedDescription ?? "Playback failed."
                    playerLog.error("player: failed \(message, privacy: .public)")
                    self?.failure = message
                default: break
                }
            }
        }
        endObserver = NotificationCenter.default.addObserver(
            forName: AVPlayerItem.didPlayToEndTimeNotification, object: item, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.itemDidFinish() }
        }
        timeObserver = player.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 5, preferredTimescale: 1), queue: .main
        ) { [weak self] time in
            MainActor.assumeIsolated { self?.tick(time.seconds) }
        }
    }

    private func detachItemObservers() {
        if let timeObserver { player.removeTimeObserver(timeObserver) }
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
        timeObserver = nil
        endObserver = nil
        statusObservation = nil
        audioMemory.detach()
    }

    private func tick(_ seconds: Double) {
        guard seconds.isFinite, current != nil else { return }
        queue[index].marktime = seconds
        if seconds >= Self.minTimeBeforeSend, abs(seconds - (lastSentTime ?? -.infinity)) >= Self.minDeltaBetweenSends {
            sendProgress(seconds)
        }
        let duration = itemDuration
        let isEnding = duration > 0 && seconds >= duration * Self.completedFraction
        if isEnding != self.isEnding { self.isEnding = isEnding }
        if isEnding { markCompleted() }
    }

    private var itemDuration: Double {
        let seconds = player.currentItem?.duration.seconds ?? .nan
        return seconds.isFinite && seconds > 0 ? seconds : (current?.duration ?? 0)
    }

    private func itemDidFinish() {
        markCompleted()
        if hasNext { playNext() }
    }

    private func flushProgress() {
        guard current != nil else { return }
        let seconds = player.currentTime().seconds
        guard seconds.isFinite, seconds >= Self.minTimeBeforeSend, seconds != lastSentTime else { return }
        sendProgress(seconds)
    }

    private func sendProgress(_ seconds: Double) {
        guard let mediaId = trackedMediaId else { return }
        lastSentTime = seconds
        let repository = repository
        Task {
            do { try await repository.saveProgress(mediaId: mediaId, seconds: Int(seconds)) }
            catch { playerLog.error("player: marktime failed \(error.localizedDescription, privacy: .public)") }
        }
    }

    private func markCompleted() {
        guard let mediaId = trackedMediaId, completedSent.insert(mediaId).inserted else { return }
        queue[index].isCompleted = true
        // The title counts as finished once the last video in the queue is watched.
        if !hasNext, let item { LastPlayed.clear(itemId: item.id) }
        let repository = repository
        Task {
            do { try await repository.setWatched(mediaId: mediaId, watched: true) }
            catch { playerLog.error("player: completed failed \(error.localizedDescription, privacy: .public)") }
        }
    }

    private func configureAudioSession() {
        #if os(iOS)
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .moviePlayback)
        try? session.setActive(true)
        #endif
    }

    #if os(iOS)
    private func metadata(for episode: Episode) -> [AVMetadataItem] {
        let title = AVMutableMetadataItem()
        title.identifier = .commonIdentifierTitle
        title.value = ([episode.code, episode.episodeTitle].compactMap { $0 }.joined(separator: " ")
            .nilIfEmpty ?? showTitle) as NSString
        let subtitle = AVMutableMetadataItem()
        subtitle.identifier = .iTunesMetadataTrackSubTitle
        subtitle.value = showTitle as NSString
        return [title, subtitle]
    }
    #endif
}

extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}

extension PlayerModel {
    /// Plays what the site would start for this title (first unwatched episode, or the movie)
    /// with freshly fetched stream links.
    func playNextUp(itemId: Int, title: String) async throws {
        let detail = try await repository.item(id: itemId)
        guard detail.playlist.indices.contains(detail.startIndex) else { throw KinoError.parse("the episode list") }
        let target = detail.playlist[detail.startIndex]
        let fresh = target.season > 0 ? try await repository.episodes(itemId: itemId, season: target.season) : detail.playlist
        let start = fresh.firstIndex { $0.mediaId == target.mediaId } ?? 0
        guard !fresh.isEmpty else { throw KinoError.parse("the stream links") }
        play(fresh, startAt: start, item: ItemRef(id: itemId, title: detail.title, posterURL: detail.posterURL))
    }
}
