import Foundation
import SwiftData

/// A dance list saved locally for class use. Keeps the full API JSON so it works offline.
@Model
final class SavedList {
    // CloudKit sync needs defaults on every property and no unique constraints.
    var listID: Int = 0
    var name: String = ""
    var owner: String = ""
    var ownerName: String = ""
    var type: String = ""
    var date: String?
    var savedAt: Date = Date.now
    var detailData: Data = Data()

    init(list: DanceList, detailData: Data, ownerName: String? = nil) {
        self.listID = list.id
        self.name = list.name
        self.owner = list.owner
        self.ownerName = ownerName ?? list.ownerFullname ?? ""
        self.type = list.type
        self.date = list.date
        self.savedAt = .now
        self.detailData = detailData
    }

    /// Replaces the stored copy with a freshly fetched one.
    func update(list: DanceList, detailData: Data) {
        name = list.name
        owner = list.owner
        if let ownerFullname = list.ownerFullname, !ownerFullname.isEmpty { ownerName = ownerFullname }
        type = list.type
        date = list.date
        self.detailData = detailData
    }

    var detail: DanceList? {
        try? JSONDecoder().decode(DanceList.self, from: detailData)
    }

    var displayOwner: String { ownerName.isEmpty ? owner : ownerName }

    /// Number of entries in the list.
    var itemCount: Int {
        detail?.listItems.count ?? 0
    }
}
