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
    static let reloadOnNextLaunchKey = "databaseReloadOnNextLaunch"

    private(set) var state: State = .checking {
        didSet { if state == .ready { hasBeenReady = true } }
    }

    /// Stays true once the database has been usable, so later updates don't tear down the app UI.
    private(set) var hasBeenReady = false
    /// Whether views can safely query the local dance database.
    var isReady: Bool { state == .ready || hasBeenReady }
    /// Fraction (0...1) of the current download or import, or nil when it can't be measured.
    private(set) var progress: Double?
    private(set) var dumpVersion: String?
    private(set) var danceCount = 0
    private(set) var publicationCount = 0
    private(set) var rscdsPublicationCount = 0
    /// Where the current copy came from, for display in Settings.
    /// Where the installed copy came from; remembered across launches.
    private(set) var source: String? = UserDefaults.standard.string(forKey: "databaseSource") {
        didSet { UserDefaults.standard.set(source, forKey: "databaseSource") }
    }
    /// Result of the last "Update Now", e.g. that the copy was already current.
    private(set) var updateStatus: String?
    /// Why the shared copy wasn't used on the last update, if it wasn't.
    private(set) var sharedCopyNote: String?
    @ObservationIgnored private var retryForceReload = false

    func start() async {
        guard state == .checking else { return }
        let forceReload = UserDefaults.standard.bool(forKey: Self.reloadOnNextLaunchKey)
        if forceReload {
            UserDefaults.standard.removeObject(forKey: Self.reloadOnNextLaunchKey)
        }
        #if DEBUG
        if TestMode.isUITesting {
            if TestMode.isSimulatingDatabaseDownload {
                state = .downloading
                progress = 0.42
                return
            }
            do {
                try await TestFixture.install(into: DanceDatabase.shared)
                await refreshInfo()
                state = .ready
            } catch {
                state = .failed(error.localizedDescription)
            }
            return
        }
        #endif
        if DanceDatabase.shared.isInstalled && !forceReload {
            await refreshInfo()
            state = .ready
        } else if DanceDatabase.shared.isInstalled {
            await refreshInfo()
            hasBeenReady = true
            state = .ready
            await update(forceReload: true)
        } else {
            await update(forceReload: forceReload)
        }
    }

    func update(forceReload: Bool = false) async {
        let wasReady = state == .ready || hasBeenReady
        retryForceReload = forceReload
        updateStatus = nil
        state = .downloading
        progress = nil
        switch await updateFromSharedCopy(forceReload: forceReload) {
        case .installed:
            source = "Shared copy"
            updateStatus = "Updated from the shared copy."
            retryForceReload = false
            await refreshInfo()
            state = .ready
            return
        case .upToDate:
            lastUpdateError = nil
            updateStatus = "Already up to date with the shared copy."
            retryForceReload = false
            state = .ready
            return
        case .unavailable:
            if !forceReload && sharedCopyIsStale && DanceDatabase.shared.isInstalled {
                state = .ready
                let download = await askAboutStaleSharedCopy()
                if !download {
                    updateStatus = "Kept the existing copy; the shared copy is out of date."
                    return
                }
                state = .downloading
            }
            #if DEBUG
            // Keep test builds off the volunteers' server. Opt in with the
            // `allowServerDownload` user default when a real download is needed.
            if !UserDefaults.standard.bool(forKey: "allowServerDownload") {
                let message = (sharedCopyNote ?? "The shared copy isn't available.") + "\nServer downloads are turned off in debug builds."
                lastUpdateError = message
                state = wasReady ? .ready : .failed(message)
                return
            }
            #endif
            break
        }
        do {
            let (tempURL, response) = try await fetchDump()
            defer { try? FileManager.default.removeItem(at: tempURL) }
            if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
                throw URLError(.badServerResponse)
            }
            progress = nil
            state = .importing
            try await DanceDatabase.shared.importDump(at: tempURL) { fraction in
                Task { @MainActor in self.progress = fraction }
            }
            progress = nil
            source = "Strathspey server"
            updateStatus = "Updated from the Strathspey server."
            lastUpdateError = nil
            retryForceReload = false
            await refreshInfo()
            state = .ready
            Telemetry.shared.event("database.update", attributes: ["database.source": "server"])
        } catch {
            Telemetry.shared.error("database.update.failed", error, attributes: ["database.source": "server"])
            progress = nil
            // Keep using the existing copy if an update fails.
            state = wasReady ? .ready : .failed(error.localizedDescription)
            if wasReady { lastUpdateError = error.localizedDescription }
        }
    }

    func retry() async {
        await update(forceReload: retryForceReload)
    }

    private(set) var lastUpdateError: String?

    /// True while waiting for the user to decide what to do about an out-of-date shared copy.
    private(set) var isAskingAboutStaleCopy = false
    private var sharedCopyIsStale = false
    @ObservationIgnored private var staleCopyContinuation: CheckedContinuation<Bool, Never>?

    private func askAboutStaleSharedCopy() async -> Bool {
        await withCheckedContinuation { continuation in
            staleCopyContinuation = continuation
            isAskingAboutStaleCopy = true
        }
    }

    /// Answers the out-of-date prompt: true downloads from the Strathspey server.
    func answerStaleCopyPrompt(download: Bool) {
        isAskingAboutStaleCopy = false
        staleCopyContinuation?.resume(returning: download)
        staleCopyContinuation = nil
    }

    private enum SharedResult { case installed, upToDate, unavailable }

    /// Prefers the shared copy in CloudKit; anything that goes wrong falls back to the server.
    private func updateFromSharedCopy(forceReload: Bool) async -> SharedResult {
        sharedCopyNote = nil
        sharedCopyIsStale = false
        let accountProblem = await SharedSnapshot.accountProblem()
        let info: SharedSnapshot.Info
        do {
            guard let latest = try await SharedSnapshot.latest() else {
                sharedCopyNote = "No shared copy has been published yet."
                return .unavailable
            }
            info = latest
        } catch {
            Telemetry.shared.error("database.shared_copy.failed", error, attributes: ["database.step": "check"])
            let reason = accountProblem.map { " \($0)" } ?? ""
            sharedCopyNote = "Couldn't reach the shared copy: \(error.localizedDescription)\(reason)"
            return .unavailable
        }
        guard !SharedSnapshot.isStale(info.version) else {
            sharedCopyNote = "The shared copy (\(info.version)) is out of date."
            sharedCopyIsStale = true
            return .unavailable
        }

        let local = try? await DanceDatabase.shared.dumpVersion()
        if !forceReload, let local, local >= info.version { return .upToDate }

        do {
            let file = try await SharedSnapshot.download(info) { fraction in
                Task { @MainActor in self.progress = fraction }
            }
            defer { try? FileManager.default.removeItem(at: file) }
            progress = nil
            state = .importing
            try await DanceDatabase.shared.installSnapshot(at: file, expectedVersion: info.version)
            Telemetry.shared.event("database.update", attributes: ["database.source": "shared copy"])
            return .installed
        } catch {
            Telemetry.shared.error("database.shared_copy.failed", error, attributes: ["database.step": "install"])
            sharedCopyNote = "Couldn't use the shared copy: \(error.localizedDescription)"
            return .unavailable
        }
    }

    /// Reports download progress from the URL session's background queue.
    private nonisolated final class DownloadObserver: NSObject, URLSessionDownloadDelegate, Sendable {
        let onProgress: @Sendable (Double) -> Void

        init(onProgress: @escaping @Sendable (Double) -> Void) {
            self.onProgress = onProgress
        }

        func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64,
                        totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
            guard totalBytesExpectedToWrite > 0 else { return }
            onProgress(min(Double(totalBytesWritten) / Double(totalBytesExpectedToWrite), 1))
        }

        // The async download API hands back the file itself.
        func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {}
    }

    private func downloadDump() async throws -> (URL, URLResponse) {
        let observer = DownloadObserver { fraction in
            Task { @MainActor in self.progress = fraction }
        }
        return try await Telemetry.shared.http(Self.dumpURL) {
            try await URLSession.shared.download(from: Self.dumpURL, delegate: observer)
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

            let result = try await downloadDump()
            try? FileManager.default.createDirectory(at: cacheDir, withIntermediateDirectories: true)
            try? FileManager.default.removeItem(at: cached)
            try? FileManager.default.copyItem(at: result.0, to: cached)
            return result
        }
        #endif
        return try await downloadDump()
    }

    private func refreshInfo() async {
        dumpVersion = try? await DanceDatabase.shared.dumpVersion()
        danceCount = (try? await DanceDatabase.shared.danceCount()) ?? 0
        let publications = try? await DanceDatabase.shared.publicationCounts()
        publicationCount = publications?.total ?? 0
        rscdsPublicationCount = publications?.rscds ?? 0
    }
}
