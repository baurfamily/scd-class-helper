import Foundation
import CloudKit

/// Reads the shared, pre-built copy of the dance database from the app's public CloudKit
/// database, so new installs don't each download the dump from the Strathspey server.
enum SharedSnapshot {
    struct Info {
        let recordID: CKRecord.ID
        let version: String
        let danceCount: Int
    }

    static let recordType = "DatabaseSnapshot"

    /// A human-readable description of the iCloud account state, or nil when it's available.
    /// Reading the public database doesn't require an account, so this is diagnostic only.
    static func accountProblem() async -> String? {
        do {
            switch try await CKContainer.default().accountStatus() {
            case .available: return nil
            case .noAccount: return "No iCloud account is signed in for this app."
            case .restricted: return "iCloud is restricted on this device."
            case .temporarilyUnavailable: return "iCloud is temporarily unavailable."
            case .couldNotDetermine: return "iCloud account status couldn't be determined."
            @unknown default: return "iCloud account status is unknown."
            }
        } catch {
            return "iCloud account check failed: \(error.localizedDescription)"
        }
    }

    /// Copies older than this are ignored in favour of the official server.
    static let maxAgeDays = 30

    private static var database: CKDatabase { CKContainer.default().publicCloudDatabase }

    /// The newest published snapshot, without downloading its file.
    static func latest() async throws -> Info? {
        let query = CKQuery(recordType: recordType, predicate: NSPredicate(value: true))
        query.sortDescriptors = [NSSortDescriptor(key: "version", ascending: false)]
        let (results, _) = try await database.records(matching: query, desiredKeys: ["version", "danceCount"], resultsLimit: 1)
        guard let record = try results.first?.1.get(), let version = record["version"] as? String else { return nil }
        return Info(recordID: record.recordID, version: version, danceCount: record["danceCount"] as? Int ?? 0)
    }

    /// Downloads the snapshot's database file to a temporary location the caller must delete.
    /// `progress` receives the fraction of the file downloaded so far.
    static func download(_ info: Info, progress: (@Sendable (Double) -> Void)? = nil) async throws -> URL {
        let record = try await fetchRecord(info.recordID, progress: progress)
        guard let source = (record["file"] as? CKAsset)?.fileURL else { throw URLError(.cannotDecodeContentData) }
        let copy = FileManager.default.temporaryDirectory.appending(path: "snapshot-\(UUID().uuidString).sqlite")
        try FileManager.default.copyItem(at: source, to: copy)
        return copy
    }

    private final class RecordBox: @unchecked Sendable {
        var record: CKRecord?
    }

    /// Fetches a record with its assets, reporting asset download progress.
    private static func fetchRecord(_ id: CKRecord.ID, progress: (@Sendable (Double) -> Void)?) async throws -> CKRecord {
        let box = RecordBox()
        return try await withCheckedThrowingContinuation { continuation in
            let operation = CKFetchRecordsOperation(recordIDs: [id])
            operation.perRecordProgressBlock = { _, fraction in progress?(fraction) }
            operation.perRecordResultBlock = { _, result in
                if case .success(let record) = result { box.record = record }
            }
            operation.fetchRecordsResultBlock = { result in
                switch result {
                case .success:
                    if let record = box.record {
                        continuation.resume(returning: record)
                    } else {
                        continuation.resume(throwing: URLError(.cannotDecodeContentData))
                    }
                case .failure(let error):
                    continuation.resume(throwing: error)
                }
            }
            database.add(operation)
        }
    }

    /// Whether a `yyyyMMdd` version is too old to prefer over the official server.
    static func isStale(_ version: String, now: Date = .now) -> Bool {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd"
        formatter.locale = Locale(identifier: "en_US_POSIX")
        guard let date = formatter.date(from: version) else { return false }
        return now.timeIntervalSince(date) > Double(maxAgeDays) * 24 * 60 * 60
    }
}
