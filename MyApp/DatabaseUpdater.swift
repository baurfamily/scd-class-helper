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
        do {
            let (tempURL, response) = try await URLSession.shared.download(from: Self.dumpURL)
            defer { try? FileManager.default.removeItem(at: tempURL) }
            if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
                throw URLError(.badServerResponse)
            }
            state = .importing
            try await DanceDatabase.shared.importDump(at: tempURL)
            await refreshInfo()
            state = .ready
        } catch {
            // Keep using the existing copy if an update fails.
            state = wasReady ? .ready : .failed(error.localizedDescription)
            if wasReady { lastUpdateError = error.localizedDescription }
        }
    }

    private(set) var lastUpdateError: String?

    private func refreshInfo() async {
        dumpVersion = try? await DanceDatabase.shared.dumpVersion()
        danceCount = (try? await DanceDatabase.shared.danceCount()) ?? 0
    }
}
