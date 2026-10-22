import SwiftUI
import SwiftData
import MusicKit

/// Looks for music that suits a dance and lets the user pick any number of songs to keep with it.
@MainActor
@Observable
final class MusicSearchModel {
    struct Candidate: Identifiable {
        let song: Song
        let isLibrary: Bool
        var id: MusicItemID { song.id }
    }

    private(set) var results: [MusicMatching.Category: [Candidate]] = [:]
    private(set) var isSearching = true
    private(set) var errorMessage: String?

    private let perCategoryLimit = 20

    var hasResults: Bool { results.values.contains { !$0.isEmpty } }

    static func target(for detail: DanceDetail) -> MusicMatching.Target {
        let dance = detail.summary
        return MusicMatching.Target(
            recordings: detail.recordings.map { ($0.name, $0.artist) },
            kind: dance.kind,
            bars: dance.bars,
            firstNumbers: MusicMatching.firstNumbers(shape: dance.shape, couples: dance.couples)
        )
    }

    func search(detail: DanceDetail) async {
        isSearching = true
        errorMessage = nil
        defer { isSearching = false }
        let music = MusicService.shared
        let target = Self.target(for: detail)

        var queries: [String] = []
        var seenNames = Set<String>()
        for recording in detail.recordings where seenNames.insert(MusicMatching.normalized(recording.name)).inserted && seenNames.count <= 8 {
            let artist = MusicMatching.searchableArtist(recording.artist)
            if !artist.isEmpty { queries.append("\(recording.name) \(artist)") }
            queries.append(recording.name)
        }
        queries += MusicMatching.typeQueries(target: target)
        guard !queries.isEmpty else { return }

        var library: [Song] = []
        var catalog: [Song] = []
        var firstError: Error?
        await withTaskGroup(of: (isLibrary: Bool, songs: [Song], error: Error?).self) { group in
            for query in queries {
                group.addTask {
                    let songs = try? await music.searchLibrary(term: query)
                    return (true, songs ?? [], nil)
                }
                group.addTask {
                    do { return (false, try await music.search(term: query, limit: 25), nil) } catch { return (false, [], error) }
                }
            }
            for await result in group {
                if result.isLibrary { library += result.songs } else { catalog += result.songs }
                firstError = firstError ?? result.error
            }
        }

        var seen = Set<String>()
        func isNew(_ song: Song) -> Bool {
            seen.insert("\(MusicMatching.normalized(song.title))|\(MusicMatching.normalized(song.artistName))").inserted
        }
        var grouped: [MusicMatching.Category: [Candidate]] = [:]
        for (songs, isLibrary) in [(library, true), (catalog, false)] {
            for song in songs where isNew(song) {
                guard let category = MusicMatching.category(title: song.title, artist: song.artistName, target: target) else { continue }
                grouped[category, default: []].append(Candidate(song: song, isLibrary: isLibrary))
            }
        }
        results = grouped.mapValues { Array($0.prefix(perCategoryLimit)) }
        if !hasResults, let firstError { errorMessage = firstError.localizedDescription }
    }
}

struct MusicSearchView: View {
    let detail: DanceDetail
    let saved: [DanceMusic]

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @State private var model = MusicSearchModel()
    @State private var music = MusicService.shared
    @State private var selected: Set<String>

    init(detail: DanceDetail, saved: [DanceMusic]) {
        self.detail = detail
        self.saved = saved
        _selected = State(initialValue: Set(saved.map(\.songID)))
    }

    var body: some View {
        NavigationStack {
            List {
                if let errorMessage = model.errorMessage {
                    Text(errorMessage).foregroundStyle(.red)
                }
                ForEach(MusicMatching.Category.allCases) { category in
                    if let candidates = model.results[category], !candidates.isEmpty {
                        Section {
                            ForEach(candidates) { row($0) }
                        } header: {
                            Text(category.title)
                        } footer: {
                            Text(category.footer)
                        }
                    }
                }
                if model.isSearching {
                    HStack { Spacer(); ProgressView(); Spacer() }
                } else if !model.hasResults, model.errorMessage == nil {
                    ContentUnavailableView("No Music Found", systemImage: "music.note.slash",
                                           description: Text("Nothing in Apple Music or your library matched this dance."))
                }
            }
            .navigationTitle("Search for Music")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { save(); dismiss() } }
            }
            .task { await model.search(detail: detail) }
            .onDisappear { music.stopPreview() }
        }
        #if os(macOS)
        .frame(minWidth: 480, minHeight: 520)
        #endif
    }

    private func row(_ candidate: MusicSearchModel.Candidate) -> some View {
        let song = candidate.song
        let isSelected = selected.contains(song.id.rawValue)
        return HStack {
            Button {
                if isSelected { selected.remove(song.id.rawValue) } else { selected.insert(song.id.rawValue) }
            } label: {
                HStack {
                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(isSelected ? Color.accentColor : .secondary)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(song.title).foregroundStyle(.primary)
                        Text([song.artistName, song.albumTitle].compactMap { $0 }.joined(separator: " · "))
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                    if candidate.isLibrary {
                        Image(systemName: "music.note.house").foregroundStyle(.secondary)
                            .accessibilityLabel("In your library")
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Button(music.previewingID == song.id ? "Stop" : "Preview",
                   systemImage: music.previewingID == song.id ? "stop.circle" : "play.circle") {
                Task { await music.togglePreview(song) }
            }
            .labelStyle(.iconOnly)
            .font(.title2)
            .buttonStyle(.borderless)
        }
    }

    /// Adds newly ticked songs and removes ones that were unticked.
    private func save() {
        let shown = model.results.values.flatMap { $0 }
        let shownIDs = Set(shown.map(\.song.id.rawValue))
        for item in saved where shownIDs.contains(item.songID) && !selected.contains(item.songID) {
            modelContext.delete(item)
        }
        let existing = Set(saved.map(\.songID))
        for candidate in shown where selected.contains(candidate.song.id.rawValue) && !existing.contains(candidate.song.id.rawValue) {
            let song = candidate.song
            modelContext.insert(DanceMusic(
                danceID: detail.summary.id,
                songID: song.id.rawValue,
                isLibrary: candidate.isLibrary,
                title: song.title,
                artistName: song.artistName,
                albumTitle: song.albumTitle ?? ""
            ))
        }
    }
}
