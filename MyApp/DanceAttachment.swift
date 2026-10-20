import Foundation
import SwiftData

@Model
final class DanceAttachment {
    var danceID: Int = 0
    var filename: String = ""
    @Attribute(.externalStorage) var pdfData: Data = Data()
    @Attribute(.externalStorage) var markupData: Data = Data()
    var createdAt: Date = Date.now

    init(danceID: Int, filename: String, pdfData: Data, markupData: Data = Data()) {
        self.danceID = danceID
        self.filename = filename
        self.pdfData = pdfData
        self.markupData = markupData
        self.createdAt = .now
    }
}
