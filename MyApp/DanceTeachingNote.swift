import SwiftData

@Model
final class DanceTeachingNote {
    var danceID: Int = 0
    var markdown: String = ""

    init(danceID: Int, markdown: String = "") {
        self.danceID = danceID
        self.markdown = markdown
    }
}
