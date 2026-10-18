import SwiftUI
import SwiftData

struct DanceSearchView: View {
    @State private var text = ""
    @State private var type: String?
    @State private var types: [String] = []
    @State private var results: [DanceSummary] = []
    @State private var errorMessage: String?
    @State private var selection: DanceSummary?
    @State private var detailPage: DanceDetailView.Page?
    @Query(filter: #Predicate<BookCollection> { $0.isActive }) private var activeCollections: [BookCollection]
    @AppStorage("onlyMyBooks") private var onlyMyBooks = false

    var body: some View {
        NavigationSplitView {
            sidebar
        } detail: {
            if let selection {
                NavigationStack {
                    DanceDetailView(summary: selection, page: $detailPage, siblings: results, onSelect: { self.selection = $0 })
                }
            } else {
                ContentUnavailableView("Select a Dance", systemImage: "figure.dance")
            }
        }
    }

    private var sidebar: some View {
        List(selection: $selection) {
            if let errorMessage {
                Text(errorMessage).foregroundStyle(.red)
            } else if results.isEmpty {
                Text("No dances found").foregroundStyle(.secondary)
            }
            ForEach(results) { dance in
                NavigationLink(value: dance) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(dance.displayName).font(.headline)
                        Text(subtitle(for: dance)).font(.subheadline).foregroundStyle(.secondary)
                    }
                    .danceTypeStripe(dance)
                }
            }
        }
        .navigationTitle("Dances")
        .navigationSubtitle("\(results.count.formatted()) dances")
        .searchable(text: $text, prompt: "Dance name")
        .toolbar {
            ToolbarItem {
                Toggle("My Books Only", systemImage: "books.vertical", isOn: $onlyMyBooks)
            }
            ToolbarItem {
                Picker("Type", selection: $type) {
                    Text("Any Type").tag(String?.none)
                    ForEach(types, id: \.self) { Text($0).tag(Optional($0)) }
                }
            }
        }
        .task { types = (try? await DanceDatabase.shared.danceTypes()) ?? [] }
        .task(id: SearchKey(text: text, type: type, publicationIDs: publicationFilter)) {
            // Debounce typing; the task is cancelled when the key changes.
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled else { return }
            do {
                results = try await DanceDatabase.shared.search(text: text, type: type, publicationIDs: publicationFilter)
                errorMessage = nil
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    private var publicationFilter: [Int]? {
        onlyMyBooks ? activeCollections.first.map { $0.publicationIDs.sorted() } ?? [] : nil
    }

    private struct SearchKey: Hashable {
        let text: String
        let type: String?
        let publicationIDs: [Int]?
    }

    private func subtitle(for dance: DanceSummary) -> String {
        let format = dance.bars > 0 ? "\(dance.shape.isEmpty ? "" : dance.shape + " ")\(dance.bars)" : dance.shape
        return [dance.type, format, dance.devisor].filter { !$0.isEmpty }.joined(separator: " · ")
    }
}
