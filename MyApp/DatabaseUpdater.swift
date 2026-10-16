import Foundation
import Observation

/// Downloads the daily SCDDB dump and imports it into the local database.
@MainActor
@Observable
final class DatabaseUpdater {
    enum State: Equatable {
        case checking
        case missing
        case downloading
        case importing
        case ready
        case failed(String)
    }

    static let dumpURL = URL(string: "https://media.strathspey.org/scddata/scddata-2.0.sql")!

    private(set) var state: State = .checking
    private(set) var dumpVersion: String?
    private(set) var danceCount = 0
    /// Where the current copy came from, for display in Settings.
    private(set) var source: String?

    func start() async {
        guard state == .checking else { return }
        if DanceDatabase.isInstalled {
            await refreshInfo()
            state = .ready
        } else {
            await update()
        }
    }

    func update() async {
        let wasReady = state == .ready
        state = .downloading
        switch await updateFromSharedCopy() {
        case .installed:
            source = "Shared copy"
            await refreshInfo()
            state = .ready
            return
        case .upToDate:
            lastUpdateError = nil
            state = .ready
            return
        case .unavailable:
            break
        }
        do {
            let (tempURL, response) = try await fetchDump()
            defer { try? FileManager.default.removeItem(at: tempURL) }
            if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
                throw URLError(.badServerResponse)
            }
            state = .importing
            try await DanceDatabase.shared.importDump(at: tempURL)
            source = "Strathspey server"
            lastUpdateError = nil
            await refreshInfo()
            state = .ready
        } catch {
            // Keep using the existing copy if an update fails.
            state = wasReady ? .ready : .failed(error.localizedDescription)
            if wasReady { lastUpdateError = error.localizedDescription }
        }
    }

    private(set) var lastUpdateError: String?

    private enum SharedResult { case installed, upToDate, unavailable }

    /// Prefers the shared copy in CloudKit; anything that goes wrong falls back to the server.
    private func updateFromSharedCopy() async -> SharedResult {
        guard SharedSnapshot.isAvailable,
              let info = try? await SharedSnapshot.latest(),
              !SharedSnapshot.isStale(info.version) else { return .unavailable }

        let local = try? await DanceDatabase.shared.dumpVersion()
        if let local, local >= info.version { return .upToDate }

        do {
            let file = try await SharedSnapshot.download(info)
            defer { try? FileManager.default.removeItem(at: file) }
            state = .importing
            try await DanceDatabase.shared.installSnapshot(at: file, expectedVersion: info.version)
            return .installed
        } catch {
            return .unavailable
        }
    }

    /// Downloads the dump. Simulator debug builds share a copy on the Mac, so each
    /// new simulator reuses it instead of hitting the server again.
    private func fetchDump() async throws -> (URL, URLResponse) {
        #if DEBUG && targetEnvironment(simulator)
        if let hostHome = ProcessInfo.processInfo.environment["SIMULATOR_HOST_HOME"] {
            let cacheDir = URL(filePath: hostHome).appending(path: "Library/Caches/SCDClassHelper", directoryHint: .isDirectory)
            let cached = cacheDir.appending(path: "scddata-2.0.sql")
            let maxAge: TimeInterval = 24 * 60 * 60

            if let modified = try? cached.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate,
               Date.now.timeIntervalSince(modified) < maxAge {
                // Copy so the caller can delete its "download" without removing the cache.
                let copy = FileManager.default.temporaryDirectory.appending(path: "dump-\(UUID().uuidString).sql")
                try FileManager.default.copyItem(at: cached, to: copy)
                return (copy, URLResponse())
            }

            let result = try await URLSession.shared.download(from: Self.dumpURL)
            try? FileManager.default.createDirectory(at: cacheDir, withIntermediateDirectories: true)
            try? FileManager.default.removeItem(at: cached)
            try? FileManager.default.copyItem(at: result.0, to: cached)
            return result
        }
        #endif
        return try await URLSession.shared.download(from: Self.dumpURL)
    }

    private func refreshInfo() async {
        dumpVersion = try? await DanceDatabase.shared.dumpVersion()
        danceCount = (try? await DanceDatabase.shared.danceCount()) ?? 0
    }
}
