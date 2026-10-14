import SwiftUI
import SwiftData

struct SavedListsView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \SavedList.savedAt, order: .reverse) private var lists: [SavedList]
    @State private var selection: SavedList?

    var body: some View {
        NavigationSplitView {
            sidebar
        } detail: {
            if let selection {
                DanceListDetailView(listID: selection.listID, title: selection.name, saved: selection).id(selection.listID)
            } else {
                ContentUnavailableView("Select a List", systemImage: "bookmark")
            }
        }
    }

    private var sidebar: some View {
        List(selection: $selection) {
            ForEach(lists) { saved in
                NavigationLink(value: saved) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(saved.name.decodingHTMLEntities).font(.headline)
                        Text([saved.owner, saved.date].compactMap { $0 }.joined(separator: " · "))
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                }
            }
            .onDelete { offsets in
                for index in offsets { modelContext.delete(lists[index]) }
            }
        }
        .navigationTitle("Saved Lists")
        .overlay {
            if lists.isEmpty {
                ContentUnavailableView("No Saved Lists", systemImage: "bookmark", description: Text("Save a list from the Find tab to keep it for class."))
            }
        }
    }
}
