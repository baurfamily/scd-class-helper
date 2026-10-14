import SwiftUI
import SwiftData

/// Browse publications, mark the ones you own, and see the dances in each.
struct PublicationsView: View {
    private enum Scope: String, CaseIterable, Identifiable {
        case mine = "My Books", all = "All Books"
        var id: String { rawValue }
    }

    @Environment(\.modelContext) private var modelContext
    @Query(sort: \OwnedPublication.name) private var owned: [OwnedPublication]

    @State private var scope: Scope = .all
    @State private var text = ""
    @State private var publications: [PublicationSummary] = []
    @State private var selectedBook: PublicationSummary?
    @State private var selectedDance: DanceSummary?

    private var ownedIDs: Set<Int> { Set(owned.map(\.publicationID)) }

    var body: some View {
        NavigationSplitView {
            sidebar
        } content: {
            if let selectedBook {
                BookDancesView(book: selectedBook, selectedDance: $selectedDance).id(selectedBook.id)
            } else {
                ContentUnavailableView("Select a Book", systemImage: "books.vertical")
            }
        } detail: {
            if let selectedDance {
                DanceDetailView(summary: selectedDance).id(selectedDance.id)
            } else {
                ContentUnavailableView("Select a Dance", systemImage: "figure.dance")
            }
        }
        .onChange(of: selectedBook) { selectedDance = nil }
    }

    private var sidebar: some View {
        List(selection: $selectedBook) {
            Picker("Show", selection: $scope) {
                ForEach(Scope.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            if publications.isEmpty {
                Text(scope == .mine ? "Mark books you own from All Books." : "No books found")
                    .foregroundStyle(.secondary)
            }
            ForEach(publications) { book in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(book.name).font(.headline)
                        Text(subtitle(for: book)).font(.subheadline).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button(ownedIDs.contains(book.id) ? "Owned" : "Mark as Owned",
                           systemImage: ownedIDs.contains(book.id) ? "checkmark.circle.fill" : "circle") {
                        toggleOwned(book)
                    }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                }
                .tag(book)
            }
        }
        .navigationTitle("Books")
        .searchable(text: $text, prompt: "Book title")
        .task(id: SearchKey(text: text, scope: scope, ownedIDs: ownedIDs)) {
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled else { return }
            let ids: [Int]? = scope == .mine ? Array(ownedIDs) : nil
            publications = (try? await DanceDatabase.shared.searchPublications(text: text, ids: ids)) ?? []
        }
    }

    private struct SearchKey: Hashable {
        let text: String
        let scope: Scope
        let ownedIDs: Set<Int>
    }

    private func subtitle(for book: PublicationSummary) -> String {
        [book.year > 0 ? String(book.year) : "", "\(book.danceCount) dances", book.isRSCDS ? "RSCDS" : ""]
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
    }

    private func toggleOwned(_ book: PublicationSummary) {
        if let existing = owned.first(where: { $0.publicationID == book.id }) {
            modelContext.delete(existing)
        } else {
            modelContext.insert(OwnedPublication(publicationID: book.id, name: book.name))
        }
    }
}

private struct BookDancesView: View {
    let book: PublicationSummary
    @Binding var selectedDance: DanceSummary?
    @State private var dances: [DanceSummary] = []

    var body: some View {
        List(dances, selection: $selectedDance) { dance in
            VStack(alignment: .leading, spacing: 2) {
                Text(dance.displayName).font(.headline)
                Text([dance.type, dance.bars > 0 ? "\(dance.bars) bars" : ""].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            .tag(dance)
        }
        .navigationTitle(book.name)
        .task { dances = (try? await DanceDatabase.shared.dances(inPublication: book.id)) ?? [] }
    }
}
