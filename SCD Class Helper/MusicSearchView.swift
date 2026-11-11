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
    /// Results of a plain text search, which aren't sorted into categories.
    private(set) var freeResults: [Candidate] = []
    private(set) var isSearching = true
    private(set) var errorMessage: String?

    private let perCategoryLimit = 20

    var hasResults: Bool { !freeResults.isEmpty || results.values.contains { !$0.isEmpty } }

    /// Every candidate currently on screen.
    var shown: [Candidate] { freeResults + results.values.flatMap { $0 } }

    /// Searches the library and Apple Music for whatever the user typed.
    func search(term: String) async {
        let term = term.trimmingCharacters(in: .whitespacesAndNewlines)
        freeResults = []
        errorMessage = nil
        guard !term.isEmpty else { isSearching = false; return }
        isSearching = true
        defer { isSearching = false }
        let music = MusicService.shared
        let library = (try? await music.searchLibrary(term: term)) ?? []
        var catalog: [Song] = []
        do { catalog = try await music.search(term: term, limit: 25) } catch { if library.isEmpty { errorMessage = error.localizedDescription } }
        var seen = Set<String>()
        for (songs, isLibrary) in [(library, true), (catalog, false)] {
            for song in songs where seen.insert("\(MusicMatching.normalized(song.title))|\(MusicMatching.normalized(song.artistName))").inserted {
                freeResults.append(Candidate(song: song, isLibrary: isLibrary))
            }
        }
    }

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
    @State private var filterText = ""
    @State private var libraryOnly = false

    init(detail: DanceDetail, saved: [DanceMusic]) {
        self.detail = detail
        self.saved = saved
        _selected = State(initialValue: Set(saved.map(\.songID)))
    }

    /// Results narrowed by the filter text (title, artist or album) and the library toggle.
    private func filtered(_ candidates: [MusicSearchModel.Candidate]) -> [MusicSearchModel.Candidate] {
        let words = filterText.lowercased().split(separator: " ")
        return candidates.filter { candidate in
            if libraryOnly && !candidate.isLibrary { return false }
            let song = candidate.song
            let haystack = "\(song.title) \(song.artistName) \(song.albumTitle ?? "")".lowercased()
            return words.allSatisfy { haystack.contains($0) }
        }
    }

    private var isFiltering: Bool { libraryOnly || !filterText.trimmingCharacters(in: .whitespaces).isEmpty }

    var body: some View {
        NavigationStack {
            List {
                if let errorMessage = model.errorMessage {
                    Text(errorMessage).foregroundStyle(.red)
                }
                ForEach(MusicMatching.Category.allCases) { category in
                    let candidates = filtered(model.results[category] ?? [])
                    if !candidates.isEmpty {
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
                } else if isFiltering, model.hasResults, MusicMatching.Category.allCases.allSatisfy({ filtered(model.results[$0] ?? []).isEmpty }) {
                    ContentUnavailableView("No Matches", systemImage: "line.3.horizontal.decrease.circle",
                                           description: Text("Nothing in the suggestions matches your filter."))
                }
            }
            .searchable(text: $filterText, prompt: "Filter suggestions")
            .navigationTitle("Suggested Music")
            .trackScreen("Suggested Music")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem {
                    Toggle("My Library Only", systemImage: "music.note.house", isOn: $libraryOnly)
                }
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
        MusicCandidateRow(candidate: candidate, selected: $selected)
    }

    /// Adds newly ticked songs and removes ones that were unticked.
    private func save() {
        MusicSelection.save(
            key: detail.summary.id,
            shown: model.results.values.flatMap { $0 },
            selected: selected,
            saved: saved,
            in: modelContext
        )
    }
}

/// A song in the search results: tap to tick it, with a button to preview it.
struct MusicCandidateRow: View {
    let candidate: MusicSearchModel.Candidate
    @Binding var selected: Set<String>

    @State private var music = MusicService.shared

    var body: some View {
        let song = candidate.song
        let isSelected = selected.contains(song.id.rawValue)
        HStack {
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
}

enum MusicSelection {
    /// Adds newly ticked songs under `key` and removes saved ones that were shown and then unticked.
    static func save(
        key: Int,
        shown: [MusicSearchModel.Candidate],
        selected: Set<String>,
        saved: [DanceMusic],
        removable: Set<String> = [],
        in context: ModelContext
    ) {
        let shownIDs = Set(shown.map(\.song.id.rawValue)).union(removable)
        for item in saved where shownIDs.contains(item.songID) && !selected.contains(item.songID) {
            context.delete(item)
        }
        let existing = Set(saved.map(\.songID))
        for candidate in shown where selected.contains(candidate.song.id.rawValue) && !existing.contains(candidate.song.id.rawValue) {
            let song = candidate.song
            context.insert(DanceMusic(
                danceID: key,
                songID: song.id.rawValue,
                isLibrary: candidate.isLibrary,
                title: song.title,
                artistName: song.artistName,
                albumTitle: song.albumTitle ?? ""
            ))
        }
    }
}

/// Searches for music by whatever the user types, for items that aren't dances (warm-ups, step practice and so on).
struct FreeMusicSearchView: View {
    let key: Int
    let saved: [DanceMusic]

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @State private var model = MusicSearchModel()
    @State private var music = MusicService.shared
    @State private var selected: Set<String>
    @State private var term: String
    /// The term the current results are for, so "no results" isn't shown for text that hasn't been searched yet.
    @State private var searchedTerm = ""

    private func runSearch() async {
        let current = term.trimmingCharacters(in: .whitespacesAndNewlines)
        await model.search(term: current)
        searchedTerm = current
    }

    init(key: Int, initialTerm: String, saved: [DanceMusic]) {
        self.key = key
        self.saved = saved
        _selected = State(initialValue: Set(saved.map(\.songID)))
        _term = State(initialValue: initialTerm)
    }

    /// Saved songs that the current results don't already show.
    private var keptSongs: [DanceMusic] {
        let shown = Set(model.freeResults.map(\.song.id.rawValue))
        return saved.filter { !shown.contains($0.songID) }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    TextField("Search Apple Music and your library", text: $term)
                        .onSubmit { Task { await runSearch() } }
                        #if os(iOS)
                        .submitLabel(.search)
                        #endif
                }
                if !keptSongs.isEmpty {
                    Section("Saved") {
                        ForEach(keptSongs) { song in
                            Button {
                                if selected.contains(song.songID) { selected.remove(song.songID) } else { selected.insert(song.songID) }
                            } label: {
                                HStack {
                                    Image(systemName: selected.contains(song.songID) ? "checkmark.circle.fill" : "circle")
                                        .foregroundStyle(selected.contains(song.songID) ? Color.accentColor : .secondary)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(song.title).foregroundStyle(.primary)
                                        Text(song.subtitle).font(.subheadline).foregroundStyle(.secondary)
                                    }
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                if let errorMessage = model.errorMessage {
                    Text(errorMessage).foregroundStyle(.red)
                }
                if !model.freeResults.isEmpty {
                    Section("Results") {
                        ForEach(model.freeResults) { MusicCandidateRow(candidate: $0, selected: $selected) }
                    }
                }
                if model.isSearching {
                    HStack { Spacer(); ProgressView(); Spacer() }
                } else if model.freeResults.isEmpty, model.errorMessage == nil, !searchedTerm.isEmpty {
                    ContentUnavailableView.search(text: searchedTerm)
                }
            }
            .navigationTitle("Search for Music")
            .trackScreen("Music Search")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { save(); dismiss() } }
            }
            .task { await runSearch() }
            .onDisappear { music.stopPreview() }
        }
        #if os(macOS)
        .frame(minWidth: 480, minHeight: 520)
        #endif
    }

    private func save() {
        MusicSelection.save(
            key: key,
            shown: model.freeResults,
            selected: selected,
            saved: saved,
            removable: Set(saved.map(\.songID)),
            in: modelContext
        )
    }
}
