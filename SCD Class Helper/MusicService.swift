import AVFoundation
import Foundation
import MusicKit
import Observation

/// Searches Apple Music for dance recordings and plays them.
@MainActor
@Observable
final class MusicService {
    static let shared = MusicService()

    private(set) var authorization: MusicAuthorization.Status = MusicAuthorization.currentStatus
    private(set) var nowPlaying: Song?
    private(set) var isPlaying = false
    var errorMessage: String?
    private(set) var playbackTime: TimeInterval = 0
    private(set) var duration: TimeInterval = 0
    private(set) var queueCount = 0

    /// Screens that must not change the song (the crib, while teaching) hold a lock while they're showing.
    private var songLocks = 0
    var locksSongChanges: Bool { songLocks > 0 }
    func lockSongChanges() { songLocks += 1 }
    func unlockSongChanges() { songLocks = max(0, songLocks - 1) }
    /// Pausing also goes back to the start of the song.
    var rewindOnPause = UserDefaults.standard.object(forKey: "musicRewindOnPause") as? Bool ?? true {
        didSet { UserDefaults.standard.set(rewindOnPause, forKey: "musicRewindOnPause") }
    }

    /// Playback speed, 0.75 to 1.25; kept across songs and applied whenever playback starts.
    private(set) var playbackRate: Double = 1.0

    func setPlaybackRate(_ rate: Double) {
        playbackRate = min(1.25, max(0.75, rate))
        player.state.playbackRate = Float(playbackRate)
    }

    private let player = ApplicationMusicPlayer.shared
    private var monitorTask: Task<Void, Never>?

    var isAuthorized: Bool { authorization == .authorized }

    @discardableResult
    func requestAuthorization() async -> Bool {
        if authorization == .notDetermined {
            authorization = await MusicAuthorization.request()
        }
        return isAuthorized
    }

    func search(term: String, limit: Int = 10) async throws -> [Song] {
        guard await requestAuthorization() else { throw MusicServiceError.notAuthorized }
        // MusicKit sometimes fails to decode a response ("data couldn't be read"), often for terms
        // with punctuation, so retry with a cleaned term and a smaller page.
        let cleaned = term.components(separatedBy: CharacterSet.alphanumerics.union(.whitespaces).inverted)
            .joined(separator: " ")
            .split(separator: " ").joined(separator: " ")
        let attempts = [(term, limit), (cleaned, limit), (cleaned, 5)]
        var lastError: Error?
        for (attemptTerm, attemptLimit) in attempts where !attemptTerm.isEmpty {
            do {
                var request = MusicCatalogSearchRequest(term: attemptTerm, types: [Song.self])
                request.limit = attemptLimit
                return Array(try await request.response().songs)
            } catch {
                lastError = error
            }
        }
        throw lastError ?? MusicServiceError.notAuthorized
    }

    func searchLibrary(term: String, limit: Int = 25) async throws -> [Song] {
        guard await requestAuthorization() else { throw MusicServiceError.notAuthorized }
        var request = MusicLibrarySearchRequest(term: term, types: [Song.self])
        request.limit = limit
        return Array(try await request.response().songs)
    }

    /// The playlists in the user's library, by name.
    func libraryPlaylists() async throws -> [Playlist] {
        guard await requestAuthorization() else { throw MusicServiceError.notAuthorized }
        var request = MusicLibraryRequest<Playlist>()
        request.sort(by: \.name, ascending: true)
        return Array(try await request.response().items)
    }

    /// The songs in a playlist, in playlist order.
    func songs(in playlist: Playlist) async throws -> [Song] {
        guard await requestAuthorization() else { throw MusicServiceError.notAuthorized }
        // Loading a playlist's tracks can fail depending on how the playlist was fetched, so try the
        // other routes (its entries, then a fresh library lookup) before giving up.
        var lastError: Error?
        do {
            let detailed = try await playlist.with([.tracks])
            return (detailed.tracks ?? []).compactMap { track in
                if case .song(let song) = track { song } else { nil }
            }
        } catch { lastError = error }
        do {
            let detailed = try await playlist.with([.entries])
            return (detailed.entries ?? []).compactMap { entry in
                if case .song(let song) = entry.item { song } else { nil }
            }
        } catch { lastError = error }
        do {
            var request = MusicLibraryRequest<Playlist>()
            request.filter(matching: \.id, equalTo: playlist.id)
            if let fresh = try await request.response().items.first {
                let detailed = try await fresh.with([.entries])
                return (detailed.entries ?? []).compactMap { entry in
                    if case .song(let song) = entry.item { song } else { nil }
                }
            }
        } catch { lastError = error }
        throw lastError ?? MusicServiceError.notAuthorized
    }

    func play(_ song: Song) async {
        await play([song], startingAt: song)
    }

    /// Plays the songs the user saved, in order, starting at `first`.
    func play(saved: [DanceMusic], startingAt first: DanceMusic? = nil) async {
        stopPreview()
        let (songs, start) = await songs(for: saved, startingAt: first)
        guard !songs.isEmpty else {
            errorMessage = "Those songs couldn't be found. They may no longer be in Apple Music or your library."
            return
        }
        await play(songs, startingAt: start ?? songs[0])
    }

    private func songs(for saved: [DanceMusic], startingAt first: DanceMusic?) async -> ([Song], Song?) {
        var songs: [Song] = []
        var start: Song?
        for item in saved {
            guard let song = await song(for: item) else { continue }
            songs.append(song)
            if item === first, start == nil { start = song }
        }
        return (songs, start)
    }

    // MARK: Following the dance

    private var followedID: Int?
    /// The player was open when an item with no music came up, so the next item with music brings it back.
    private var reopenForNextItem = false
    private var hasPlayed = false

    /// Keeps an open player in step with the dance being shown: its recordings are loaded, paused.
    /// With none, the player hides but is remembered, so a later item with music can bring it back.
    func follow(danceID id: Int, saved: [DanceMusic]) async {
        guard followedID != id else { return }
        followedID = id
        guard nowPlaying != nil || reopenForNextItem else { return }
        guard !saved.isEmpty else {
            if nowPlaying != nil {
                stop()
                reopenForNextItem = true
            }
            return
        }
        stopPreview()
        player.pause()
        isPlaying = false
        let (songs, start) = await songs(for: saved, startingAt: nil)
        guard followedID == id else { return }
        guard let first = start ?? songs.first else {
            if nowPlaying != nil {
                stop()
                reopenForNextItem = true
            }
            return
        }
        do {
            guard await requestAuthorization() else { throw MusicServiceError.notAuthorized }
            player.queue = ApplicationMusicPlayer.Queue(for: songs, startingAt: first)
            try await player.prepareToPlay()
            guard followedID == id else { return }
            hasPlayed = false
            nowPlaying = first
            isPlaying = false
            playbackTime = 0
            reopenForNextItem = false
            startMonitoring()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func play(_ songs: [Song], startingAt start: Song) async {
        do {
            guard await requestAuthorization() else { throw MusicServiceError.notAuthorized }
            stopPreview()
            player.queue = ApplicationMusicPlayer.Queue(for: songs, startingAt: start)
            try await player.play()
            player.state.playbackRate = Float(playbackRate)
            nowPlaying = start
            isPlaying = true
            hasPlayed = true
            reopenForNextItem = false
            errorMessage = nil
            Telemetry.shared.event("music.play", attributes: ["music.song_count": songs.count])
            startMonitoring()
        } catch {
            Telemetry.shared.error("music.play.failed", error)
            errorMessage = error.localizedDescription
        }
    }

    /// Looks a saved song up again, in the library or the catalog.
    private func song(for saved: DanceMusic) async -> Song? {
        let id = MusicItemID(saved.songID)
        for inLibrary in [saved.isLibrary, !saved.isLibrary] {
            if inLibrary {
                var request = MusicLibraryRequest<Song>()
                request.filter(matching: \.id, equalTo: id)
                if let song = try? await request.response().items.first { return song }
            } else {
                let request = MusicCatalogResourceRequest<Song>(matching: \.id, equalTo: id)
                if let song = try? await request.response().items.first { return song }
            }
        }
        return nil
    }

    // MARK: Previews

    private(set) var previewingID: MusicItemID?
    private var previewPlayer: AVPlayer?

    /// Plays a short clip of the song without disturbing the main queue; library songs have no clip, so they play in full.
    func togglePreview(_ song: Song) async {
        if previewingID == song.id {
            stopPreview()
            return
        }
        stopPreview()
        guard let url = song.previewAssets?.first?.url else {
            await play(song)
            return
        }
        player.pause()
        isPlaying = false
        #if os(iOS)
        try? AVAudioSession.sharedInstance().setCategory(.playback)
        #endif
        let item = AVPlayerItem(url: url)
        let preview = AVPlayer(playerItem: item)
        previewPlayer = preview
        previewingID = song.id
        preview.play()
        Task { [weak self] in
            _ = await NotificationCenter.default.notifications(named: AVPlayerItem.didPlayToEndTimeNotification, object: item).first { _ in true }
            if self?.previewPlayer === preview { self?.stopPreview() }
        }
    }

    func stopPreview() {
        previewPlayer?.pause()
        previewPlayer = nil
        previewingID = nil
    }

    /// Keeps the state in sync with the system player (pauses from elsewhere, next song in the queue, end of the queue).
    private func startMonitoring() {
        monitorTask?.cancel()
        monitorTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(250))
                guard let self, self.nowPlaying != nil else { return }
                if case .song(let current)? = self.player.queue.currentEntry?.item, current.id != self.nowPlaying?.id {
                    self.nowPlaying = current
                }
                self.playbackTime = self.player.playbackTime
                self.duration = self.nowPlaying?.duration ?? 0
                self.queueCount = self.player.queue.entries.count
                switch self.player.state.playbackStatus {
                case .playing:
                    self.isPlaying = true
                    self.hasPlayed = true
                case .paused, .interrupted:
                    // Pauses from a remote or the system never went through togglePlayback.
                    if self.isPlaying, self.rewindOnPause, self.player.state.playbackStatus == .paused {
                        self.seek(to: 0)
                    }
                    self.isPlaying = false
                case .stopped:
                    // A queue loaded but not yet started can read as stopped.
                    if self.hasPlayed {
                        self.stop()
                        return
                    }
                default:
                    break
                }
            }
        }
    }

    func togglePlayback() async {
        do {
            if isPlaying {
                player.pause()
                isPlaying = false
                // When teaching, pausing usually means going back to the top of the piece.
                if rewindOnPause { seek(to: 0) }
            } else {
                try await player.play()
                player.state.playbackRate = Float(playbackRate)
                isPlaying = true
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func seek(to time: TimeInterval) {
        let target = max(0, min(time, duration > 0 ? duration : time))
        player.playbackTime = target
        playbackTime = target
    }

    /// Back to the start of the current song, playing or paused.
    func restart() { seek(to: 0) }

    func skipToNext() async {
        guard !locksSongChanges else { return }
        try? await player.skipToNextEntry()
    }

    /// Restarts the song, or goes to the one before when already near its start.
    func skipToPrevious() async {
        guard !locksSongChanges else { return }
        if playbackTime > 3 || queueCount < 2 {
            restart()
        } else {
            try? await player.skipToPreviousEntry()
        }
    }

    func stop() {
        reopenForNextItem = false
        stopPreview()
        monitorTask?.cancel()
        player.stop()
        nowPlaying = nil
        isPlaying = false
        playbackTime = 0
        duration = 0
        queueCount = 0
    }
}

enum MusicServiceError: LocalizedError {
    case notAuthorized

    var errorDescription: String? {
        "Access to Apple Music wasn't granted. You can allow it in Settings."
    }
}
