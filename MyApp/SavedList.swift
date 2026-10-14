import Foundation
import SwiftData

/// A dance list saved locally for class use. Keeps the full API JSON so it works offline.
@Model
final class SavedList {
    @Attribute(.unique) var listID: Int
    var name: String
    var owner: String
    var type: String
    var date: String?
    var savedAt: Date
    var detailData: Data

    init(list: DanceList, detailData: Data) {
        self.listID = list.id
        self.name = list.name
        self.owner = list.owner
        self.type = list.type
        self.date = list.date
        self.savedAt = .now
        self.detailData = detailData
    }

    var detail: DanceList? {
        try? JSONDecoder().decode(DanceList.self, from: detailData)
    }
}
