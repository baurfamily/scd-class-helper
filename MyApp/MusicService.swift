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
    private(set) var errorMessage: String?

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

    func play(_ song: Song) async {
        do {
            guard await requestAuthorization() else { throw MusicServiceError.notAuthorized }
            player.queue = [song]
            try await player.play()
            nowPlaying = song
            isPlaying = true
            errorMessage = nil
            startMonitoring()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Keeps `isPlaying` in sync with the system player (pauses from elsewhere, end of song).
    private func startMonitoring() {
        monitorTask?.cancel()
        monitorTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(500))
                guard let self, self.nowPlaying != nil else { return }
                switch self.player.state.playbackStatus {
                case .playing:
                    self.isPlaying = true
                case .paused, .interrupted:
                    self.isPlaying = false
                case .stopped:
                    self.stop()
                    return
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
            } else {
                try await player.play()
                isPlaying = true
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func stop() {
        monitorTask?.cancel()
        player.stop()
        nowPlaying = nil
        isPlaying = false
    }
}

enum MusicServiceError: LocalizedError {
    case notAuthorized

    var errorDescription: String? {
        "Access to Apple Music wasn't granted. You can allow it in Settings."
    }
}
