import SwiftUI
import SwiftData

/// Browse publications, mark the ones you own, and see the dances in each.
struct PublicationsView: View {
    @Environment(DatabaseUpdater.self) private var updater
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \BookCollection.createdAt) private var collections: [BookCollection]

    private enum NameEntry { case new, rename }

    /// True while browsing the virtual "All Books" collection; the active collection still receives adds and removes.
    /// Remembered across launches, unless the active collection is still empty.
    @AppStorage("booksBrowsingAll") private var browsingAll = false
    @State private var text = ""
    @State private var publications: [PublicationSummary] = []
    @State private var selectedBook: PublicationSummary?
    @State private var selectedDance: DanceSummary?
    @State private var bookDances: [DanceSummary] = []
    @State private var detailPage: DanceDetailView.Page?
    @State private var nameEntry: NameEntry?
    @State private var enteredName = ""
    @State private var showingImporter = false
    @State private var exportDocument: ExportDocument?
    @State private var bookToRemove: PublicationSummary?
    @State private var restoredDance: DanceSummary?
    @AppStorage("last.books.book") private var lastBookID = 0
    @AppStorage("last.books.dance") private var lastDanceID = 0

    private var active: BookCollection? { collections.first(where: \.isActive) }
    private var ownedIDs: Set<Int> { active?.publicationIDs ?? [] }

    var body: some View {
        NavigationSplitView {
            sidebar
                .wideListColumn(ideal: 330)
        } content: {
            Group {
                if let selectedBook {
                    BookDancesView(
                        book: selectedBook,
                        isOwned: ownedIDs.contains(selectedBook.id),
                        selectedDance: $selectedDance,
                        dances: $bookDances,
                        toggleOwned: { requestToggle(selectedBook) }
                    ).id(selectedBook.id)
                } else {
                    ContentUnavailableView(.selectABook, systemImage: "books.vertical")
                }
            }
            .wideListColumn(ideal: 330)
        } detail: {
            if let selectedBook {
                Group {
                    if let selectedDance {
                        NavigationStack {
                            DanceDetailView(summary: selectedDance, page: $detailPage, siblings: bookDances, onSelect: { self.selectedDance = $0 })
                        }
                    } else {
                        BookInfoView(book: selectedBook).id(selectedBook.id)
                    }
                }
                .toolbar {
                    if selectedDance != nil {
                        ToolbarItem {
                            Button("Book Info", systemImage: "info.circle") { selectedDance = nil }
                        }
                    }
                    ToolbarItem { ownershipToolbarButton(for: selectedBook) }
                }
            } else {
                ContentUnavailableView(.selectABook, systemImage: "books.vertical")
            }
        }
        .onChange(of: selectedBook) {
            selectedDance = restoredDance
            restoredDance = nil
            lastBookID = selectedBook?.id ?? 0
        }
        .onChange(of: selectedDance) {
            if selectedDance == nil { detailPage = nil }
            lastDanceID = selectedDance?.id ?? 0
        }
        .onChange(of: ownedIDs.count, initial: true) {
            if ownedIDs.isEmpty { browsingAll = true }
        }
        .onChange(of: active?.persistentModelID) {
            if ownedIDs.isEmpty { browsingAll = true }
        }
        .task(id: updater.isReady) {
            guard updater.isReady, selectedBook == nil, lastBookID != 0 else { return }
            guard let book = try? await DanceDatabase.shared.searchPublications(text: "", ids: [lastBookID]).first else { return }
            if lastDanceID != 0 {
                restoredDance = try? await DanceDatabase.shared.danceSummary(id: lastDanceID)
            }
            selectedBook = book
        }
    }

    private var sidebar: some View {
        List(selection: $selectedBook) {
            if publications.isEmpty {
                Text(.noBooksPrompt)
                    .foregroundStyle(.secondary)
            }
            ForEach(publications) { book in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(book.name).font(.headline)
                        Text(subtitle(for: book)).font(.subheadline).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if ownedIDs.contains(book.id) {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(.tint)
                            .accessibilityLabel("In this collection")
                    }
                }
                .tag(book)
                .swipeActions(edge: .trailing) { ownershipButton(for: book) }
                .contextMenu { ownershipButton(for: book) }
            }
        }
        .overlay { if !updater.isReady { DatabaseReadinessView() } }
        .confirmationDialog(
            .removeBookQuestion(bookToRemove?.name ?? "book", active?.name ?? "this collection"),
            isPresented: Binding(get: { bookToRemove != nil }, set: { if !$0 { bookToRemove = nil } }),
            titleVisibility: .visible
        ) {
            Button(.remove, role: .destructive) {
                if let bookToRemove { toggleOwned(bookToRemove) }
                bookToRemove = nil
            }
        }
        .navigationTitle(browsingAll ? "All Books" : (active?.name ?? "Books"))
        .trackScreen("Books")
        .navigationSubtitle(subtitle)
        .searchable(text: $text, prompt: "Book title")
        .toolbar {
            ToolbarItem { collectionFilterMenu }
            ToolbarItem { collectionsMenu }
        }
        .alert(nameEntry == .new ? .newCollection : .renameCollection, isPresented: Binding(
            get: { nameEntry != nil },
            set: { if !$0 { nameEntry = nil } }
        )) {
            TextField("Name", text: $enteredName)
            Button(nameEntry == .new ? "Create" : .renameCollection) { commitName() }
            Button("Cancel", role: .cancel) { nameEntry = nil }
        }
        .importDataFile(isPresented: $showingImporter)
        .exportDataFile(document: $exportDocument, filename: active?.name ?? "Collection")
        .task(id: SearchKey(text: text, browsingAll: browsingAll, ownedIDs: ownedIDs, isDatabaseReady: updater.isReady)) {
            guard updater.isReady else { return }
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled else { return }
            let ids: [Int]? = browsingAll ? nil : Array(ownedIDs)
            publications = (try? await DanceDatabase.shared.searchPublications(text: text, ids: ids)) ?? []
        }
    }

    /// Chooses which collection the list shows, or every book.
    private var collectionFilterMenu: some View {
        FilterMenu(isActive: !browsingAll) {
            Picker("Collection", selection: Binding(
                get: { browsingAll ? nil : active?.persistentModelID },
                set: { id in
                    if let collection = collections.first(where: { $0.persistentModelID == id }) {
                        CollectionStore.activate(collection, among: collections)
                        browsingAll = false
                    } else {
                        browsingAll = true
                    }
                }
            )) {
                Text("All Books").tag(PersistentIdentifier?.none)
                ForEach(collections) { Text($0.name).tag(Optional($0.persistentModelID)) }
            }
        }
    }

    private var collectionsMenu: some View {
        Menu("Collections", systemImage: "ellipsis.circle") {
            Button("New Collection…", systemImage: "plus") { enteredName = ""; nameEntry = .new }
            Button(.rename, systemImage: "pencil") { enteredName = active?.name ?? ""; nameEntry = .rename }
                .disabled(browsingAll)
            Button("Duplicate", systemImage: "plus.square.on.square") { duplicateActive() }
                .disabled(browsingAll)
            Button("Delete Collection", systemImage: "trash", role: .destructive) { deleteActive() }
                .disabled(browsingAll || collections.count <= 1)
            Divider()
            Button("Export Collection…", systemImage: "square.and.arrow.up") {
                if let active { exportDocument = ExportDocument(file: DataTransfer.makeFile(collections: [active])) }
            }
            .disabled(browsingAll)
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
            browsingAll = false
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
        copy.books = active.bookList.map { CollectionBook(publicationID: $0.publicationID, name: $0.name) }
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
        let browsingAll: Bool
        let ownedIDs: Set<Int>
        let isDatabaseReady: Bool
    }

    private var subtitle: String {
        var parts = ["\(publications.count.formatted()) books"]
        if browsingAll, let active {
            parts.append("adding to \(active.name)")
        }
        return parts.joined(separator: " · ")
    }

    private func subtitle(for book: PublicationSummary) -> String {
        [book.year > 0 ? String(book.year) : "", "\(book.danceCount) dances", book.isRSCDS ? "RSCDS" : ""]
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
    }

    private func toggleOwned(_ book: PublicationSummary) {
        active?.toggle(publicationID: book.id, name: book.name, in: modelContext)
    }

    /// Adding is immediate; removing asks for confirmation.
    private func requestToggle(_ book: PublicationSummary) {
        if ownedIDs.contains(book.id) {
            bookToRemove = book
        } else {
            toggleOwned(book)
        }
    }

    private func ownershipToolbarButton(for book: PublicationSummary) -> some View {
        let owned = ownedIDs.contains(book.id)
        return Button(owned ? "In Collection" : "Add to Collection",
                      systemImage: owned ? "checkmark.circle.fill" : "plus.circle") {
            requestToggle(book)
        }
        .help(owned ? .removeFromCollection : "Add to Collection")
    }

    private func ownershipButton(for book: PublicationSummary) -> some View {
        let owned = ownedIDs.contains(book.id)
        return Button(owned ? .removeFromCollection : "Add to Collection",
                      systemImage: owned ? "minus.circle" : "plus.circle") {
            requestToggle(book)
        }
        .tint(owned ? .red : .green)
    }
}

private struct BookDancesView: View {
    let book: PublicationSummary
    let isOwned: Bool
    @Binding var selectedDance: DanceSummary?
    @Binding var dances: [DanceSummary]
    let toggleOwned: () -> Void
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var detail: PublicationDetail?

    /// On iPhone the detail column isn't shown alongside, so the book info goes above the dances.
    private var showsInfo: Bool { sizeClass == .compact }

    var body: some View {
        List(selection: $selectedDance) {
            if showsInfo {
                BookInfoSections(detail: detail)
            }
            Section(showsInfo ? "Dances" : "") {
                ForEach(dances) { dance in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(dance.displayName).font(.headline)
                        Text([dance.type, dance.bars > 0 ? "\(dance.bars) bars" : ""].filter { !$0.isEmpty }.joined(separator: " · "))
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                    .danceTypeStripe(dance)
                    .tag(dance)
                    .selectionHighlight(selectedDance == dance)
                }
            }
        }
        #if os(iOS)
        .listStyle(.insetGrouped)
        #endif
        .navigationTitle(book.name)
        .trackScreen("Book Dances")
        .toolbar {
            if showsInfo {
                ToolbarItem {
                    Button(isOwned ? "In Collection" : "Add to Collection",
                           systemImage: isOwned ? "checkmark.circle.fill" : "plus.circle") {
                        toggleOwned()
                    }
                }
            }
        }
        .task {
            dances = (try? await DanceDatabase.shared.dances(inPublication: book.id)) ?? []
            detail = try? await DanceDatabase.shared.publicationDetail(id: book.id)
        }
    }
}

private struct BookInfoView: View {
    let book: PublicationSummary
    @State private var detail: PublicationDetail?

    var body: some View {
        Form { BookInfoSections(detail: detail) }
            .formStyle(.grouped)
            .navigationTitle(book.name)
            .task { detail = try? await DanceDatabase.shared.publicationDetail(id: book.id) }
    }
}

/// The book's metadata as list sections, shared by the detail pane and the iPhone dance list.
private struct BookInfoSections: View {
    let detail: PublicationDetail?

    var body: some View {
        Group {
            Section {
                if let detail {
                    if !detail.author.isEmpty { LabeledContent("Author", value: detail.author) }
                    if detail.year > 0 { LabeledContent(.year, value: String(detail.year)) }
                    if !detail.shortName.isEmpty, detail.shortName != detail.name {
                        LabeledContent(.shortName, value: detail.shortName)
                    }
                    LabeledContent("Dances", value: detail.danceCount.formatted())
                    if detail.isRSCDS { LabeledContent(.publisher, value: "RSCDS") }
                    LabeledContent("Format", value: formats(detail))
                }
            }
            if let detail {
                if !detail.notes.isEmpty {
                    Section("Notes") { Text(Self.cleaned(detail.notes)) }
                }
                if !detail.urls.isEmpty {
                    Section("Links") {
                        ForEach(detail.urls, id: \.self) { link in
                            if let url = URL(string: link) { Link(link, destination: url) }
                        }
                    }
                }
            }
        }
    }

    private func formats(_ detail: PublicationDetail) -> String {
        [detail.onPaper ? "Print" : "Online", detail.hasTunes ? "Includes tunes" : ""]
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
    }

    /// Turns the database's `<<url|label>>` markup into plain text.
    private static func cleaned(_ notes: String) -> String {
        notes.replacingOccurrences(of: "<<[^|>]*\\|([^>]*)>>", with: "$1", options: .regularExpression)
    }
}
