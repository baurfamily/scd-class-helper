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

    /// CloudKit raises an uncatchable exception if the app has no iCloud entitlement, so only
    /// touch it when iCloud is signed in (which implies the capability is present).
    static var isAvailable: Bool { FileManager.default.ubiquityIdentityToken != nil }

    /// Copies older than this are ignored in favour of the official server.
    static let maxAgeDays = 7

    private static var database: CKDatabase { CKContainer.default().publicCloudDatabase }

    /// The newest published snapshot, without downloading its file.
    static func latest() async throws -> Info? {
        let query = CKQuery(recordType: recordType, predicate: NSPredicate(format: "version > %@", "0"))
        query.sortDescriptors = [NSSortDescriptor(key: "version", ascending: false)]
        let (results, _) = try await database.records(matching: query, desiredKeys: ["version", "danceCount"], resultsLimit: 1)
        guard let record = try results.first?.1.get(), let version = record["version"] as? String else { return nil }
        return Info(recordID: record.recordID, version: version, danceCount: record["danceCount"] as? Int ?? 0)
    }

    /// Downloads the snapshot's database file to a temporary location the caller must delete.
    static func download(_ info: Info) async throws -> URL {
        let record = try await database.record(for: info.recordID)
        guard let source = (record["file"] as? CKAsset)?.fileURL else { throw URLError(.cannotDecodeContentData) }
        let copy = FileManager.default.temporaryDirectory.appending(path: "snapshot-\(UUID().uuidString).sqlite")
        try FileManager.default.copyItem(at: source, to: copy)
        return copy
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
