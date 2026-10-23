import Foundation
import SwiftData

@Model
final class DanceTeachingNote {
    var danceID: Int = 0
    var markdown: String = ""
    var richTextData: Data = Data()

    init(danceID: Int, markdown: String = "", richTextData: Data = Data()) {
        self.danceID = danceID
        self.markdown = markdown
        self.richTextData = richTextData
    }
}
