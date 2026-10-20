import Foundation
import SwiftData

@Model
final class DanceAttachment {
    var danceID: Int = 0
    var filename: String = ""
    @Attribute(.externalStorage) var pdfData: Data = Data()
    var createdAt: Date = .now

    init(danceID: Int, filename: String, pdfData: Data) {
        self.danceID = danceID
        self.filename = filename
        self.pdfData = pdfData
        self.createdAt = .now
    }
}
