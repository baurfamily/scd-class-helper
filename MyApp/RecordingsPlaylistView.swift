import SwiftUI
import MusicKit

/// A list's chosen music as one playlist, in the order of the dances.
struct RecordingsPlaylistView: View {
    struct Entry: Identifiable {
        let id: Int
        let title: String
        let isDance: Bool
        let songs: [DanceMusic]
    }

    let listName: String
    let entries: [Entry]

    @State private var music = MusicService.shared

    private var allSongs: [DanceMusic] { entries.flatMap(\.songs) }

    private var summary: String {
        let dances = entries.filter(\.isDance).count
        let others = entries.count - dances
        var parts: [String] = []
        if dances > 0 { parts.append("\(dances) \(dances == 1 ? "dance" : "dances")") }
        if others > 0 { parts.append("\(others) \(others == 1 ? "other item" : "other items")") }
        return "\(allSongs.count) \(allSongs.count == 1 ? "song" : "songs") from " + parts.joined(separator: " and ")
    }

    var body: some View {
        List {
            Section {
                Button("Play All", systemImage: "play.fill") {
                    Task { await music.play(saved: allSongs) }
                }
            } footer: {
                Text(summary)
            }
            ForEach(entries) { entry in
                Section(entry.title) {
                    ForEach(entry.songs) { song in
                        Button {
                            Task { await music.play(saved: allSongs, startingAt: song) }
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(song.title).foregroundStyle(.primary)
                                    Text(song.subtitle).font(.subheadline).foregroundStyle(.secondary)
                                }
                                Spacer()
                                if music.nowPlaying?.id.rawValue == song.songID {
                                    Image(systemName: "speaker.wave.2.fill")
                                }
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("Recordings")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }
}
