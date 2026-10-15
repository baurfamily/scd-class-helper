import SwiftUI
import SwiftData

/// Browse publications, mark the ones you own, and see the dances in each.
struct PublicationsView: View {
    private enum Scope: String, CaseIterable, Identifiable {
        case mine = "My Books", all = "All Books"
        var id: String { rawValue }
    }

    @Environment(\.modelContext) private var modelContext
    @Query(sort: \BookCollection.createdAt) private var collections: [BookCollection]

    private enum NameEntry { case new, rename }

    @State private var scope: Scope = .all
    @State private var text = ""
    @State private var publications: [PublicationSummary] = []
    @State private var selectedBook: PublicationSummary?
    @State private var selectedDance: DanceSummary?
    @State private var nameEntry: NameEntry?
    @State private var enteredName = ""
    @State private var showingImporter = false
    @State private var exportDocument: ExportDocument?

    private var active: BookCollection? { collections.first(where: \.isActive) }
    private var ownedIDs: Set<Int> { active?.publicationIDs ?? [] }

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
        .navigationTitle(active.map { "Books – \($0.name)" } ?? "Books")
        .searchable(text: $text, prompt: "Book title")
        .toolbar {
            ToolbarItem { collectionsMenu }
        }
        .alert(nameEntry == .new ? "New Collection" : "Rename Collection", isPresented: Binding(
            get: { nameEntry != nil },
            set: { if !$0 { nameEntry = nil } }
        )) {
            TextField("Name", text: $enteredName)
            Button(nameEntry == .new ? "Create" : "Rename") { commitName() }
            Button("Cancel", role: .cancel) { nameEntry = nil }
        }
        .importDataFile(isPresented: $showingImporter)
        .exportDataFile(document: $exportDocument, filename: active?.name ?? "Collection")
        .task(id: SearchKey(text: text, scope: scope, ownedIDs: ownedIDs)) {
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled else { return }
            let ids: [Int]? = scope == .mine ? Array(ownedIDs) : nil
            publications = (try? await DanceDatabase.shared.searchPublications(text: text, ids: ids)) ?? []
        }
    }

    private var collectionsMenu: some View {
        Menu("Collections", systemImage: "ellipsis.circle") {
            Picker("Active Collection", selection: Binding(
                get: { active?.persistentModelID },
                set: { id in
                    if let collection = collections.first(where: { $0.persistentModelID == id }) {
                        CollectionStore.activate(collection, among: collections)
                    }
                }
            )) {
                ForEach(collections) { Text($0.name).tag(Optional($0.persistentModelID)) }
            }
            Divider()
            Button("New Collection…", systemImage: "plus") { enteredName = ""; nameEntry = .new }
            Button("Rename…", systemImage: "pencil") { enteredName = active?.name ?? ""; nameEntry = .rename }
            Button("Duplicate", systemImage: "plus.square.on.square") { duplicateActive() }
            Button("Delete Collection", systemImage: "trash", role: .destructive) { deleteActive() }
                .disabled(collections.count <= 1)
            Divider()
            Button("Export Collection…", systemImage: "square.and.arrow.up") {
                if let active { exportDocument = ExportDocument(file: DataTransfer.makeFile(collections: [active])) }
            }
            Button("Import…", systemImage: "square.and.arrow.down") { showingImporter = true }
        }
    }

    private func commitName() {
        let name = enteredName.trimmingCharacters(in: .whitespaces)
        defer { nameEntry = nil }
        guard !name.isEmpty else { return }
        switch nameEntry {
        case .new:
            let collection = BookCollection(name: CollectionStore.uniqueName(name, existing: collections.map(\.name)))
            modelContext.insert(collection)
            CollectionStore.activate(collection, among: collections + [collection])
        case .rename:
            active?.name = CollectionStore.uniqueName(name, existing: collections.filter { $0 !== active }.map(\.name))
        case nil:
            break
        }
    }

    private func duplicateActive() {
        guard let active else { return }
        let copy = BookCollection(name: CollectionStore.uniqueName("\(active.name) copy", existing: collections.map(\.name)))
        modelContext.insert(copy)
        for book in active.books { copy.books.append(CollectionBook(publicationID: book.publicationID, name: book.name)) }
        CollectionStore.activate(copy, among: collections + [copy])
    }

    private func deleteActive() {
        guard let active, collections.count > 1 else { return }
        let remaining = collections.filter { $0 !== active }
        modelContext.delete(active)
        CollectionStore.activate(remaining[0], among: remaining)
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
        active?.toggle(publicationID: book.id, name: book.name, in: modelContext)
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
