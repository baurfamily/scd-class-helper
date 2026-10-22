import SwiftUI
import MusicKit

/// Finds Apple Music matches for a database recording so the user can pick one and play it.
struct MusicMatchView: View {
    let recording: DanceDetail.DanceRecording

    @Environment(\.dismiss) private var dismiss
    @State private var music = MusicService.shared
    @State private var songs: [Song] = []
    @State private var libraryIDs: Set<MusicItemID> = []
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
                                if libraryIDs.contains(song.id) {
                                    Image(systemName: "music.note.house").foregroundStyle(.secondary)
                                        .accessibilityLabel("In your library")
                                }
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
        let title = recording.name
        let artist = Self.searchableArtist(recording.artist)
        var terms = [title]
        if !artist.isEmpty { terms.insert("\(title) \(artist)", at: 0) }

        var results: [Song] = []
        var libraryIDs: Set<MusicItemID> = []
        var firstError: Error?
        func isDuplicate(_ song: Song) -> Bool {
            results.contains { $0.id == song.id || (Self.normalized($0.title) == Self.normalized(song.title)
                && Self.normalized($0.artistName) == Self.normalized(song.artistName)) }
        }

        // Library first, so the user's own copies come before catalog versions of the same song.
        for term in terms {
            if let found = try? await music.searchLibrary(term: term) {
                for song in found where !isDuplicate(song) {
                    results.append(song)
                    libraryIDs.insert(song.id)
                }
            }
        }
        for term in terms {
            do {
                for song in try await music.search(term: term, limit: 25) where !isDuplicate(song) {
                    results.append(song)
                }
            } catch {
                firstError = firstError ?? error
            }
        }
        if results.isEmpty, let firstError {
            errorMessage = firstError.localizedDescription
            return
        }
        self.libraryIDs = libraryIDs

        // Keep only songs with a matching title, and of those only ones by a matching artist.
        let wantedTitle = Self.normalized(title)
        let titleMatches = results.filter { Self.normalized($0.title).contains(wantedTitle) }
        let ignoredWords: Set<String> = ["and", "his", "her", "the", "with", "band", "orchestra", "ceilidh", "scottish", "country", "dance"]
        let artistWords = Set(Self.normalized(recording.artist).split(separator: " ").map(String.init))
            .subtracting(ignoredWords)
        let required = min(2, artistWords.count)
        let artistMatches = titleMatches.filter { song in
            let songWords = Set(Self.normalized(song.artistName).split(separator: " ").map(String.init))
            return artistWords.intersection(songWords).count >= required
        }
        let exactFirst = { (song: Song) in Self.normalized(song.title) == wantedTitle ? 0 : 1 }
        // Fall back to a few title matches so the user still has something to try.
        let chosen = artistMatches.isEmpty ? Array(titleMatches.prefix(5)) : artistMatches
        songs = chosen.enumerated()
            .sorted { (exactFirst($0.element), $0.offset) < (exactFirst($1.element), $1.offset) }
            .map(\.element)
    }

    /// Turns "Hunter, Alastair & his Caledonian Ceilidh Band" into "Alastair Hunter".
    private static func searchableArtist(_ artist: String) -> String {
        var name = artist
        for separator in [" & ", " and his ", " and her ", " with "] {
            if let range = name.range(of: separator, options: .caseInsensitive) {
                name = String(name[..<range.lowerBound])
            }
        }
        let parts = name.split(separator: ",", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
        if parts.count == 2 { name = "\(parts[1]) \(parts[0])" }
        return name.trimmingCharacters(in: .whitespaces)
    }

    private static func normalized(_ text: String) -> String {
        text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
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
