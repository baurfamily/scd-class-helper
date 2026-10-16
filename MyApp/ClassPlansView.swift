import SwiftUI
import SwiftData

struct ClassPlansView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \ClassPlan.date, order: .reverse) private var plans: [ClassPlan]
    @State private var showingNew = false
    @State private var newName = ""
    @State private var newDate = Date.now
    @State private var newKind: ListKind = .class
    @State private var filterKind: ListKind?
    @State private var selectedPlan: ClassPlan?
    @State private var selectedDance: DanceSummary?
    @State private var showingImporter = false
    @State private var exportDocument: ExportDocument?
    @State private var exportName = "Lists"

    private var visiblePlans: [ClassPlan] {
        guard let filterKind else { return plans }
        return plans.filter { $0.kind == filterKind }
    }

    var body: some View {
        NavigationSplitView {
            sidebar
        } content: {
            if let selectedPlan {
                ClassPlanView(plan: selectedPlan, selectedDance: $selectedDance).id(selectedPlan.persistentModelID)
            } else {
                ContentUnavailableView("Select a List", systemImage: "list.bullet.clipboard")
            }
        } detail: {
            if let selectedDance {
                DanceDetailView(summary: selectedDance).id(selectedDance.id)
            } else {
                ContentUnavailableView("Select a Dance", systemImage: "figure.dance")
            }
        }
        .onChange(of: selectedPlan) { selectedDance = nil }
    }

    private var sidebar: some View {
        List(selection: $selectedPlan) {
            if !plans.isEmpty {
                Picker("Type", selection: $filterKind) {
                    Text("All Types").tag(ListKind?.none)
                    ForEach(ListKind.allCases) { Text($0.label).tag(Optional($0)) }
                }
            }
            ForEach(visiblePlans) { plan in
                NavigationLink(value: plan) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(plan.name).font(.headline)
                        Text("\(plan.kind.label) · \(plan.date.formatted(date: .abbreviated, time: .omitted)) · \(plan.itemList.count) items")
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                .contextMenu {
                    Button("Export List…", systemImage: "square.and.arrow.up") {
                        exportName = plan.name
                        exportDocument = ExportDocument(file: DataTransfer.makeFile(classes: [plan]))
                    }
                }
            }
            .onDelete { offsets in
                let visible = visiblePlans
                for index in offsets { modelContext.delete(visible[index]) }
            }
        }
        .navigationTitle("My Lists")
        .toolbar {
            ToolbarItem {
                Menu("More", systemImage: "ellipsis.circle") {
                    Button("Export All Lists…", systemImage: "square.and.arrow.up") {
                        exportName = "Lists"
                        exportDocument = ExportDocument(file: DataTransfer.makeFile(classes: plans))
                    }
                    .disabled(plans.isEmpty)
                    Button("Import…", systemImage: "square.and.arrow.down") { showingImporter = true }
                }
            }
            ToolbarItem {
                Button("New List", systemImage: "plus") {
                    newName = ""
                    newDate = .now
                    newKind = .class
                    showingNew = true
                }
            }
        }
        .overlay {
            if !plans.isEmpty && visiblePlans.isEmpty {
                ContentUnavailableView("No \(filterKind?.label ?? "") Lists", systemImage: "line.3.horizontal.decrease.circle")
            }
            if plans.isEmpty {
                ContentUnavailableView("No Lists Yet", systemImage: "list.bullet.clipboard", description: Text("Tap + to plan a class, function or other list."))
            }
        }
        .importDataFile(isPresented: $showingImporter)
        .exportDataFile(document: $exportDocument, filename: exportName)
        .sheet(isPresented: $showingNew) {
            NavigationStack {
                Form {
                    TextField("Name", text: $newName)
                    Picker("Type", selection: $newKind) {
                        ForEach(ListKind.allCases) { Text($0.label).tag($0) }
                    }
                    DatePicker("Date", selection: $newDate, displayedComponents: .date)
                }
                .navigationTitle("New List")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { showingNew = false }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Create") {
                            let name = newName.trimmingCharacters(in: .whitespaces)
                            modelContext.insert(ClassPlan(name: name.isEmpty ? newKind.label : name, date: newDate, kind: newKind))
                            if let filterKind, filterKind != newKind { self.filterKind = nil }
                            showingNew = false
                        }
                    }
                }
            }
            .presentationDetents([.medium])
        }
    }
}

struct ClassPlanView: View {
    @Bindable var plan: ClassPlan
    @Binding var selectedDance: DanceSummary?
    @Environment(\.modelContext) private var modelContext
    @State private var showingDancePicker = false
    @State private var textEntry: ClassPlanItem.Kind?
    @State private var enteredText = ""
    @Query(sort: \BookCollection.createdAt) private var collections: [BookCollection]
    @State private var useAllBooks = false
    @State private var needed: BooksNeeded?

    private var active: BookCollection? { collections.first(where: \.isActive) }
    private var planDances: [DanceSummary] { plan.sortedItems.compactMap(\.danceSummary) }

    var body: some View {
        List(selection: $selectedDance) {
            Section {
                TextField("Name", text: $plan.name)
                Picker("Type", selection: $plan.kind) {
                    ForEach(ListKind.allCases) { Text($0.label).tag($0) }
                }
                DatePicker("Date", selection: $plan.date, displayedComponents: .date)
                TextField("Notes", text: $plan.notes, axis: .vertical)
            }
            Section {
                ForEach(plan.sortedItems) { item in
                    ItemView(item: item)
                }
                .onMove { plan.move(from: $0, to: $1) }
                .onDelete { plan.delete(at: $0, in: modelContext) }
            }
            booksNeededSections
        }
        .task(id: NeededKey(danceIDs: planDances.map(\.id), allowed: useAllBooks ? nil : active?.publicationIDs)) {
            let allowed = useAllBooks ? nil : active?.publicationIDs
            needed = try? await DanceDatabase.shared.booksNeeded(for: planDances, allowedBooks: allowed)
        }
        .navigationTitle(plan.name)
        .toolbar {
            ToolbarItem {
                Menu("Add", systemImage: "plus") {
                    Button("Dance", systemImage: "figure.dance") { showingDancePicker = true }
                    Button("Heading", systemImage: "textformat") { textEntry = .heading }
                    Button("Note", systemImage: "note.text") { textEntry = .note }
                }
            }
            #if os(iOS)
            ToolbarItem { EditButton() }
            #endif
        }
        .sheet(isPresented: $showingDancePicker) {
            DancePickerView { plan.append(ClassPlanItem(dance: $0)) }
        }
        .alert(textEntry == .heading ? "New Heading" : "New Note", isPresented: Binding(
            get: { textEntry != nil },
            set: { if !$0 { textEntry = nil } }
        )) {
            TextField("Text", text: $enteredText)
            Button("Add") {
                if let kind = textEntry, !enteredText.isEmpty {
                    plan.append(ClassPlanItem(kind: kind, text: enteredText))
                }
                enteredText = ""
                textEntry = nil
            }
            Button("Cancel", role: .cancel) { enteredText = ""; textEntry = nil }
        }
    }
}

extension ClassPlanView {
    fileprivate struct NeededKey: Hashable {
        let danceIDs: [Int]
        let allowed: Set<Int>?
    }

    @ViewBuilder
    fileprivate var booksNeededSections: some View {
        if !planDances.isEmpty {
            Section {
                Picker("Books From", selection: $useAllBooks) {
                    Text(active.map { "My Collection: \($0.name)" } ?? "My Collection").tag(false)
                    Text("All Books").tag(true)
                }
                if let needed {
                    ForEach(needed.books) { book in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(book.name).font(.headline)
                            ForEach(book.entries) { entry in
                                Text(entryText(entry)).font(.subheadline).foregroundStyle(.secondary)
                            }
                        }
                    }
                    if needed.books.isEmpty {
                        Text("None of these dances are in the selected books.").foregroundStyle(.secondary)
                    }
                }
            } header: {
                Text("Books Needed")
            }
            if let needed, !needed.missing.isEmpty {
                Section(useAllBooks ? "Not in Any Book" : "Not in My Collection") {
                    ForEach(needed.missing) { missing in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(missing.danceName)
                            if !missing.otherBooks.isEmpty {
                                Text("In: " + missing.otherBooks.prefix(4).joined(separator: ", ") + (missing.otherBooks.count > 4 ? ", …" : ""))
                                    .font(.subheadline).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
        }
    }

    fileprivate func entryText(_ entry: BooksNeeded.Entry) -> String {
        let location = [entry.number > 0 ? "No. \(entry.number)" : "", entry.page > 0 ? "p. \(entry.page)" : ""]
            .filter { !$0.isEmpty }
            .joined(separator: ", ")
        return location.isEmpty ? entry.danceName : "\(entry.danceName) · \(location)"
    }
}

private struct ItemView: View {
    let item: ClassPlanItem

    var body: some View {
        switch item.kind {
        case .heading:
            Text(item.text).font(.headline)
        case .note:
            Text(item.text).foregroundStyle(.secondary).italic()
        case .dance:
            if let summary = item.danceSummary {
                VStack(alignment: .leading, spacing: 2) {
                    Text(summary.displayName)
                    Text([summary.type, summary.bars > 0 ? "\(summary.bars) bars" : ""].filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                .tag(summary)
            }
        }
    }
}

/// Search the dance database and pick dances; stays open so several can be added.
struct DancePickerView: View {
    let onPick: (DanceSummary) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var results: [DanceSummary] = []
    @State private var added: Set<Int> = []

    var body: some View {
        NavigationStack {
            List(results) { dance in
                Button {
                    onPick(dance)
                    added.insert(dance.id)
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(dance.displayName).foregroundStyle(.primary)
                            Text([dance.type, dance.bars > 0 ? "\(dance.bars) bars" : "", dance.devisor].filter { !$0.isEmpty }.joined(separator: " · "))
                                .font(.subheadline).foregroundStyle(.secondary)
                        }
                        Spacer()
                        if added.contains(dance.id) { Image(systemName: "checkmark.circle.fill").foregroundStyle(.green) }
                    }
                }
            }
            .navigationTitle("Add Dance")
            .searchable(text: $text, prompt: "Dance name")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .task(id: text) {
                try? await Task.sleep(for: .milliseconds(250))
                guard !Task.isCancelled else { return }
                results = (try? await DanceDatabase.shared.search(text: text, type: nil)) ?? []
            }
        }
    }
}
