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
        Section(.recordings) {
            Menu(String(localized:"button.choose-music", defaultValue: "Choose Music"), systemImage: "music.note.list") {
                if case .dance = source {
                    Button(.suggestedForThisDance, systemImage: "wand.and.stars") { showingSearch = true }
                }
                Button(.searchMusic, systemImage: "magnifyingglass") {
                    if case .dance = source { showingFreeSearch = true } else { showingSearch = true }
                }
                Button(.fromAPlaylist, systemImage: "music.note.list") { showingPlaylists = true }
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
                    Button(.remove, systemImage: "trash", role: .destructive) { modelContext.delete(song) }
                }
            }
        }
    }
}

/// Rows with swipe actions register where they are on screen, so the dance switcher can ignore touches that
/// start on them. This doesn't depend on the row's own gesture firing, which it doesn't on a physical device
/// once the list's swipe recognizer takes the touch.
@MainActor
enum RowSwipe {
    private static var rowFrames: [UUID: CGRect] = [:]

    static func set(_ frame: CGRect, for id: UUID) { rowFrames[id] = frame }
    static func remove(_ id: UUID) { rowFrames[id] = nil }

    /// `drag` must be measured in the global coordinate space. Rows span the full width, so only the vertical position matters.
    static func claims(_ drag: DragGesture.Value) -> Bool {
        rowFrames.values.contains { $0.minY...$0.maxY ~= drag.startLocation.y }
    }
}

private struct ClaimsRowSwipes: ViewModifier {
    @State private var id = UUID()

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { RowSwipe.set($0, for: id) }
            .onDisappear { RowSwipe.remove(id) }
    }
}

extension View {
    func claimsRowSwipes() -> some View {
        modifier(ClaimsRowSwipes())
    }
}
