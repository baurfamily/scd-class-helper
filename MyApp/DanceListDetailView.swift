import SwiftUI
import SwiftData

/// Shows a list fetched from the API (or, if `saved` is given, from local storage).
struct DanceListDetailView: View {
    let listID: Int
    let title: String
    var saved: SavedList?

    @Environment(\.modelContext) private var modelContext
    @Query private var savedMatches: [SavedList]

    @State private var list: DanceList?
    @State private var rawData: Data?
    @State private var errorMessage: String?

    init(listID: Int, title: String, saved: SavedList? = nil) {
        self.listID = listID
        self.title = title
        self.saved = saved
        _savedMatches = Query(filter: #Predicate<SavedList> { $0.listID == listID })
    }

    private var existingSave: SavedList? { savedMatches.first }

    var body: some View {
        Group {
            if let list {
                content(for: list)
            } else if let errorMessage {
                ContentUnavailableView("Couldn't Load List", systemImage: "wifi.exclamationmark", description: Text(errorMessage))
            } else {
                ProgressView()
            }
        }
        .navigationTitle(title.decodingHTMLEntities)
        .toolbar {
            ToolbarItem {
                Button(existingSave == nil ? "Save" : "Saved", systemImage: existingSave == nil ? "bookmark" : "bookmark.fill") {
                    toggleSaved()
                }
                .disabled(list == nil)
            }
        }
        .task { await load() }
    }

    private func content(for list: DanceList) -> some View {
        List {
            if let notes = list.notes, !notes.isEmpty {
                Section("Notes") { Text(notes.decodingHTMLEntities) }
            }
            Section {
                ForEach(list.listItems) { item in
                    ItemRow(item: item)
                }
            }
        }
    }

    private func load() async {
        if let saved, let detail = saved.detail {
            list = detail
            rawData = saved.detailData
            return
        }
        do {
            let data = try await StrathspeyClient.shared.listData(id: listID)
            rawData = data
            list = try JSONDecoder().decode(DanceList.self, from: data)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func toggleSaved() {
        if let existingSave {
            modelContext.delete(existingSave)
        } else if let list, let rawData {
            modelContext.insert(SavedList(list: list, detailData: rawData))
        }
    }
}

struct ItemRow: View {
    let item: DanceListItem

    var body: some View {
        switch item.kind {
        case .heading:
            Text(item.title).font(.headline)
        case .dance, .extra:
            VStack(alignment: .leading, spacing: 2) {
                Text(item.title)
                if let detail = danceDetail { Text(detail).font(.subheadline).foregroundStyle(.secondary) }
                if let recording = item.recordings.first {
                    Label(recordingText(recording), systemImage: "music.note")
                        .font(.caption).foregroundStyle(.secondary)
                }
                if let notes = item.notes, !notes.isEmpty {
                    Text(notes.decodingHTMLEntities).font(.caption).foregroundStyle(.secondary)
                }
            }
        default:
            VStack(alignment: .leading, spacing: 2) {
                Text(item.title)
                Text(item.kind.label).font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private var danceDetail: String? {
        guard let dance = item.dance else { return nil }
        let parts = [dance.type, dance.set].compactMap { $0 }.filter { !$0.isEmpty }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    private func recordingText(_ recording: Recording) -> String {
        [recording.name, recording.artist].compactMap { $0 }.joined(separator: " – ").decodingHTMLEntities
    }
}
