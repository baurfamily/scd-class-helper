import Foundation
import SwiftData

@Model
final class DanceAttachment {
    var danceID: Int = 0
    var filename: String = ""
    @Attribute(.externalStorage) var pdfData: Data = Data()
    @Attribute(.externalStorage) var markupData: Data = Data()
    var contentTypeIdentifier: String = "com.adobe.pdf"
    var createdAt: Date = Date.now

    init(
        danceID: Int,
        filename: String,
        pdfData: Data,
        contentTypeIdentifier: String = "com.adobe.pdf",
        markupData: Data = Data()
    ) {
        self.danceID = danceID
        self.filename = filename
        self.pdfData = pdfData
        self.contentTypeIdentifier = contentTypeIdentifier
        self.markupData = markupData
        self.createdAt = .now
    }
}
