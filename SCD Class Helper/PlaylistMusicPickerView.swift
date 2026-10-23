import SwiftUI
import SwiftData
import MusicKit

/// Lets the user pick songs from one of their library playlists to keep with a dance or plan item.
struct PlaylistMusicPickerView: View {
    let key: Int
    let saved: [DanceMusic]

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @State private var music = MusicService.shared
    @State private var playlists: [Playlist] = []
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var selected: Set<String>
    /// Every song shown so far, across the playlists opened, so ticks survive moving between them.
    @State private var seen: [MusicItemID: MusicSearchModel.Candidate] = [:]
    @State private var filter = ""

    private var shownPlaylists: [Playlist] {
        let term = filter.trimmingCharacters(in: .whitespaces)
        return term.isEmpty ? playlists : playlists.filter { $0.name.localizedStandardContains(term) }
    }

    init(key: Int, saved: [DanceMusic]) {
        self.key = key
        self.saved = saved
        _selected = State(initialValue: Set(saved.map(\.songID)))
    }

    var body: some View {
        NavigationStack {
            List {
                if let errorMessage {
                    Text(errorMessage).foregroundStyle(.red)
                }
                ForEach(shownPlaylists) { playlist in
                    NavigationLink(playlist.name) {
                        PlaylistSongsList(playlist: playlist, selected: $selected, seen: $seen)
                    }
                }
                if isLoading {
                    HStack { Spacer(); ProgressView(); Spacer() }
                } else if playlists.isEmpty, errorMessage == nil {
                    ContentUnavailableView("No Playlists", systemImage: "music.note.list",
                                           description: Text("Your library doesn't have any playlists."))
                } else if !playlists.isEmpty, shownPlaylists.isEmpty {
                    ContentUnavailableView.search(text: filter)
                }
            }
            .searchable(text: $filter, prompt: "Filter Playlists")
            .navigationTitle("Choose a Playlist")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { save(); dismiss() } }
            }
            .task {
                defer { isLoading = false }
                do { playlists = try await music.libraryPlaylists() } catch { errorMessage = error.localizedDescription }
            }
            .onDisappear { music.stopPreview() }
        }
        #if os(macOS)
        .frame(minWidth: 480, minHeight: 520)
        #endif
    }

    private func save() {
        MusicSelection.save(
            key: key,
            shown: Array(seen.values),
            selected: selected,
            saved: saved,
            in: modelContext
        )
    }
}

private struct PlaylistSongsList: View {
    let playlist: Playlist
    @Binding var selected: Set<String>
    @Binding var seen: [MusicItemID: MusicSearchModel.Candidate]

    @State private var music = MusicService.shared
    @State private var songs: [MusicSearchModel.Candidate] = []
    @State private var isLoading = true
    @State private var errorMessage: String?

    var body: some View {
        List {
            if let errorMessage {
                Text(errorMessage).foregroundStyle(.red)
            }
            ForEach(songs) { MusicCandidateRow(candidate: $0, selected: $selected) }
            if isLoading {
                HStack { Spacer(); ProgressView(); Spacer() }
            } else if songs.isEmpty, errorMessage == nil {
                ContentUnavailableView("No Songs", systemImage: "music.note.slash",
                                       description: Text("This playlist doesn't have any songs."))
            }
        }
        .navigationTitle(playlist.name)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .task {
            defer { isLoading = false }
            do {
                songs = try await music.songs(in: playlist).map { MusicSearchModel.Candidate(song: $0, isLibrary: true) }
                for candidate in songs { seen[candidate.id] = candidate }
            } catch {
                errorMessage = "\(error.localizedDescription) (\(String(describing: error)))"
            }
        }
    }
}
