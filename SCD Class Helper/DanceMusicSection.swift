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
    @State private var showingFreeSearch = false
    @State private var showingPlaylists = false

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
            Menu("Choose Music", systemImage: "music.note.list") {
                if case .dance = source {
                    Button("Suggested for This Dance", systemImage: "wand.and.stars") { showingSearch = true }
                }
                Button("Search Music", systemImage: "magnifyingglass") {
                    if case .dance = source { showingFreeSearch = true } else { showingSearch = true }
                }
                Button("From a Playlist", systemImage: "music.note.list") { showingPlaylists = true }
            }
            .sheet(isPresented: $showingSearch) {
                switch source {
                case .dance(let detail): MusicSearchView(detail: detail, saved: songs)
                case .item(let key, let title): FreeMusicSearchView(key: key, initialTerm: title, saved: songs)
                }
            }
            .sheet(isPresented: $showingFreeSearch) {
                FreeMusicSearchView(key: source.key, initialTerm: "", saved: songs)
            }
            .sheet(isPresented: $showingPlaylists) {
                PlaylistMusicPickerView(key: source.key, saved: songs)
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
                .claimsRowSwipes()
                .swipeActions {
                    Button("Remove", systemImage: "trash", role: .destructive) { modelContext.delete(song) }
                }
            }
        }
    }
}

/// Rows with swipe actions claim the touch they start, so the dance switcher doesn't also act on it.
@MainActor
enum RowSwipe {
    private static var lastClaim = Date.distantPast

    static func claims(_ drag: DragGesture.Value) -> Bool {
        abs(drag.time.timeIntervalSince(lastClaim)) < 0.6
    }

    static func claim(_ drag: DragGesture.Value) { lastClaim = drag.time }
}

extension View {
    func claimsRowSwipes() -> some View {
        simultaneousGesture(
            DragGesture(minimumDistance: 5)
                .onChanged { RowSwipe.claim($0) }
                .onEnded { RowSwipe.claim($0) }
        )
    }
}
