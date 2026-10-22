import SwiftUI
import SwiftData
import MusicKit

/// The music the user picked for a dance (or a plan item), with a button to search for more.
struct DanceMusicSection: View {
    enum Source {
        case dance(DanceDetail)
        /// An item that isn't a dance, stored under its own key and searched for by typed text.
        case item(key: Int, title: String)

        var key: Int {
            switch self {
            case .dance(let detail): detail.summary.id
            case .item(let key, _): key
            }
        }
    }

    let source: Source

    @Environment(\.modelContext) private var modelContext
    @Query private var songs: [DanceMusic]
    @State private var music = MusicService.shared
    @State private var showingSearch = false

    init(detail: DanceDetail) {
        self.init(source: .dance(detail))
    }

    init(source: Source) {
        self.source = source
        let id = source.key
        _songs = Query(filter: #Predicate<DanceMusic> { $0.danceID == id }, sort: \.createdAt)
    }

    var body: some View {
        Section("Recordings") {
            Button("Search for Music", systemImage: "magnifyingglass") { showingSearch = true }
                .sheet(isPresented: $showingSearch) {
                    switch source {
                    case .dance(let detail): MusicSearchView(detail: detail, saved: songs)
                    case .item(let key, let title): FreeMusicSearchView(key: key, initialTerm: title, saved: songs)
                    }
                }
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
