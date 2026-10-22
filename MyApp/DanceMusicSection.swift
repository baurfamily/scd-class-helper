import SwiftUI
import SwiftData
import MusicKit

/// The music the user picked for a dance, with a button to search for more.
struct DanceMusicSection: View {
    let detail: DanceDetail

    @Environment(\.modelContext) private var modelContext
    @Query private var songs: [DanceMusic]
    @State private var music = MusicService.shared
    @State private var showingSearch = false

    init(detail: DanceDetail) {
        self.detail = detail
        let id = detail.summary.id
        _songs = Query(filter: #Predicate<DanceMusic> { $0.danceID == id }, sort: \.createdAt)
    }

    var body: some View {
        Section("Recordings") {
            Button("Search for Music", systemImage: "magnifyingglass") { showingSearch = true }
                .sheet(isPresented: $showingSearch) { MusicSearchView(detail: detail, saved: songs) }
            ForEach(songs) { song in
                Button {
                    Task { await music.play(saved: songs, startingAt: song) }
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(song.title).foregroundStyle(.primary)
                            Text(song.subtitle).font(.subheadline).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName: music.nowPlaying?.id.rawValue == song.songID ? "speaker.wave.2.fill" : "play.circle")
                    }
                }
                .swipeActions {
                    Button("Remove", systemImage: "trash", role: .destructive) { modelContext.delete(song) }
                }
            }
        }
    }
}
