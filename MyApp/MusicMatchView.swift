import SwiftUI
import MusicKit

/// Finds Apple Music matches for a database recording so the user can pick one and play it.
struct MusicMatchView: View {
    let recording: DanceDetail.DanceRecording

    @Environment(\.dismiss) private var dismiss
    @State private var music = MusicService.shared
    @State private var songs: [Song] = []
    @State private var isSearching = true
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            List {
                Section("Recording in database") {
                    Text(recording.name)
                    Text([recording.artist, recording.album].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                Section("Apple Music") {
                    if let errorMessage {
                        Text(errorMessage).foregroundStyle(.red)
                    } else if isSearching {
                        ProgressView()
                    } else if songs.isEmpty {
                        Text("No matches found").foregroundStyle(.secondary)
                    }
                    ForEach(songs) { song in
                        Button {
                            Task { await music.play(song) }
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(song.title).foregroundStyle(.primary)
                                    Text([song.artistName, song.albumTitle].compactMap { $0 }.joined(separator: " · "))
                                        .font(.subheadline).foregroundStyle(.secondary)
                                }
                                Spacer()
                                if music.nowPlaying?.id == song.id {
                                    Image(systemName: "speaker.wave.2.fill")
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Find Music")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .task { await search() }
        }
    }

    private func search() async {
        defer { isSearching = false }
        let term = [recording.name, recording.artist].filter { !$0.isEmpty }.joined(separator: " ")
        do {
            songs = try await music.search(term: term)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

/// Compact now-playing bar shown above the tab bar while something is playing.
struct NowPlayingBar: View {
    @State private var music = MusicService.shared

    var body: some View {
        if let song = music.nowPlaying {
            HStack {
                VStack(alignment: .leading) {
                    Text(song.title).font(.subheadline.bold()).lineLimit(1)
                    Text(song.artistName).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer()
                Button(music.isPlaying ? "Pause" : "Play", systemImage: music.isPlaying ? "pause.fill" : "play.fill") {
                    Task { await music.togglePlayback() }
                }
                Button("Stop", systemImage: "stop.fill") { music.stop() }
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
            .padding(.horizontal)
            .padding(.vertical, 8)
            .background(.bar)
        }
    }
}
