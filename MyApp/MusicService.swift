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
        var request = MusicCatalogSearchRequest(term: term, types: [Song.self])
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
        } catch {
            errorMessage = error.localizedDescription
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
