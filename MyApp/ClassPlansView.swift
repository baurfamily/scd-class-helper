import SwiftUI
import SwiftData

struct ClassPlansView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \ClassPlan.date, order: .reverse) private var plans: [ClassPlan]
    @State private var showingNew = false
    @State private var newName = ""
    @State private var newDate = Date.now
    @State private var selectedPlan: ClassPlan?
    @State private var selectedDance: DanceSummary?
    @State private var showingImporter = false
    @State private var exportDocument: ExportDocument?
    @State private var exportName = "Classes"

    var body: some View {
        NavigationSplitView {
            sidebar
        } content: {
            if let selectedPlan {
                ClassPlanView(plan: selectedPlan, selectedDance: $selectedDance).id(selectedPlan.persistentModelID)
            } else {
                ContentUnavailableView("Select a Class", systemImage: "list.bullet.clipboard")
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
            ForEach(plans) { plan in
                NavigationLink(value: plan) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(plan.name).font(.headline)
                        Text("\(plan.date.formatted(date: .abbreviated, time: .omitted)) · \(plan.items.count) items")
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                .contextMenu {
                    Button("Export Class…", systemImage: "square.and.arrow.up") {
                        exportName = plan.name
                        exportDocument = ExportDocument(file: DataTransfer.makeFile(classes: [plan]))
                    }
                }
            }
            .onDelete { offsets in
                for index in offsets { modelContext.delete(plans[index]) }
            }
        }
        .navigationTitle("Classes")
        .toolbar {
            ToolbarItem {
                Menu("More", systemImage: "ellipsis.circle") {
                    Button("Export All Classes…", systemImage: "square.and.arrow.up") {
                        exportName = "Classes"
                        exportDocument = ExportDocument(file: DataTransfer.makeFile(classes: plans))
                    }
                    .disabled(plans.isEmpty)
                    Button("Import…", systemImage: "square.and.arrow.down") { showingImporter = true }
                }
            }
            ToolbarItem {
                Button("New Class", systemImage: "plus") {
                    newName = ""
                    newDate = .now
                    showingNew = true
                }
            }
        }
        .overlay {
            if plans.isEmpty {
                ContentUnavailableView("No Classes Yet", systemImage: "list.bullet.clipboard", description: Text("Tap + to plan a class."))
            }
        }
        .importDataFile(isPresented: $showingImporter)
        .exportDataFile(document: $exportDocument, filename: exportName)
        .sheet(isPresented: $showingNew) {
            NavigationStack {
                Form {
                    TextField("Name", text: $newName)
                    DatePicker("Date", selection: $newDate, displayedComponents: .date)
                }
                .navigationTitle("New Class")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { showingNew = false }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Create") {
                            let name = newName.trimmingCharacters(in: .whitespaces)
                            modelContext.insert(ClassPlan(name: name.isEmpty ? "Class" : name, date: newDate))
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

    var body: some View {
        List(selection: $selectedDance) {
            Section {
                TextField("Name", text: $plan.name)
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
