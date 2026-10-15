import Foundation
import SwiftData

/// Legacy single owned-books list. Kept only so existing data can be migrated
/// into a `BookCollection` (see `CollectionStore.prepare`).
@Model
final class OwnedPublication {
    @Attribute(.unique) var publicationID: Int
    var name: String

    init(publicationID: Int, name: String) {
        self.publicationID = publicationID
        self.name = name
    }
}
