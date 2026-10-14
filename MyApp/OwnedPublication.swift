import Foundation
import SwiftData

/// A book (publication) the user owns; used to filter dances to those they can teach from.
@Model
final class OwnedPublication {
    @Attribute(.unique) var publicationID: Int
    var name: String

    init(publicationID: Int, name: String) {
        self.publicationID = publicationID
        self.name = name
    }
}
