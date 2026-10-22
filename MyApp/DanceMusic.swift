import Foundation
import SwiftData

/// A song the user picked to go with a dance.
@Model
final class DanceMusic {
    var danceID: Int = 0
    /// The MusicKit item ID, from the user's library or the Apple Music catalog.
    var songID: String = ""
    var isLibrary: Bool = false
    var title: String = ""
    var artistName: String = ""
    var albumTitle: String = ""
    var createdAt: Date = Date.now

    init(danceID: Int, songID: String, isLibrary: Bool, title: String, artistName: String, albumTitle: String) {
        self.danceID = danceID
        self.songID = songID
        self.isLibrary = isLibrary
        self.title = title
        self.artistName = artistName
        self.albumTitle = albumTitle
        self.createdAt = .now
    }

    var subtitle: String { [artistName, albumTitle].filter { !$0.isEmpty }.joined(separator: " · ") }
}
