import SwiftUI
import SwiftData

/// One typed dance name and the database dances it could mean.
private struct NameMatch: Identifiable {
    let id = UUID()
    let name: String
    var candidates: [DanceSummary]
    var isExact: Bool
    var chosen: DanceSummary?
    var isSkipped = false

    var needsAttention: Bool { chosen == nil }
    var isConfirmed = false
}

/// Creates a list from a single list of dance names, letting the user settle any that are missing or ambiguous.
struct DanceNameImportView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Query private var plans: [ClassPlan]

    let name: String
    let date: Date
    let kind: ListKind

    @State private var namesText = ""
    @State private var matches: [NameMatch] = []
    @State private var isReviewing = false
    @State private var isResolving = false
    @State private var searchingID: UUID?

    var body: some View {
        NavigationStack {
            Group {
                if isReviewing { reviewList } else { entryForm }
            }
            .navigationTitle("Import Dance Names")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    if isReviewing {
                        Button("Create") { create() }.disabled(!matches.contains { $0.chosen != nil && !$0.isSkipped })
                    } else {
                        Button("Review") { Task { await resolve() } }
                            .disabled(names.isEmpty || isResolving)
                    }
                }
            }
            .sheet(item: Binding(
                get: { matches.first { $0.id == searchingID } },
                set: { if $0 == nil { searchingID = nil } }
            )) { match in
                DancePickerView { dance in
                    choose(dance, for: match.id)
                    searchingID = nil
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 460, minHeight: 480)
        #endif
    }

    private var names: [String] {
        namesText.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    private var entryForm: some View {
        Form {
            Section {
                TextEditor(text: $namesText)
                    .frame(minHeight: 220)
                    .autocorrectionDisabled()
            } header: {
                Text("Dance names")
            } footer: {
                Text("One dance per line. You'll be able to fix any that can't be matched, or match more than one dance.")
            }
            if isResolving { ProgressView("Looking up dances…") }
        }
    }

    private var reviewList: some View {
        List {
            Section {
                let matched = matches.filter { $0.chosen != nil && !$0.isSkipped }.count
                let skipped = matches.filter(\.isSkipped).count
                let unresolved = matches.filter { $0.chosen == nil && !$0.isSkipped }.count
                LabeledContent("In list", value: "\(matches.count)")
                LabeledContent("Matched", value: "\(matched)")
                LabeledContent("Needs attention", value: "\(unresolved)")
                if skipped > 0 { LabeledContent("Skipped", value: "\(skipped)") }
            }
            let attention = matches.filter { $0.needsAttention && !$0.isSkipped }
            if !attention.isEmpty {
                Section("Needs Attention") {
                    ForEach(attention) { row(for: $0) }
                }
            }
            Section("Ready") {
                ForEach(matches.filter { !$0.needsAttention && !$0.isSkipped }) { row(for: $0) }
            }
            let skipped = matches.filter(\.isSkipped)
            if !skipped.isEmpty {
                Section("Skipped") {
                    ForEach(skipped) { row(for: $0) }
                }
            }
        }
    }

    private func row(for match: NameMatch) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(match.name).foregroundStyle(match.isSkipped ? .secondary : .primary)
                if let chosen = match.chosen, !match.isSkipped {
                    Text("\(chosen.displayName) · \(chosen.formatCode) · \(chosen.devisor)")
                        .font(.subheadline).foregroundStyle(.secondary)
                } else if !match.isSkipped {
                    Text(match.candidates.isEmpty ? "No match found" : "Choose a match")
                        .font(.subheadline).foregroundStyle(.orange)
                }
            }
            Spacer()
            Menu("Change", systemImage: "ellipsis.circle") {
                ForEach(match.candidates) { dance in
                    Button {
                        choose(dance, for: match.id)
                    } label: {
                        Text("\(dance.displayName) (\(dance.formatCode)) \(dance.devisor)")
                    }
                }
                Button("Search…", systemImage: "magnifyingglass") { searchingID = match.id }
                if match.isSkipped {
                    Button("Include", systemImage: "arrow.uturn.backward") { update(match.id) { $0.isSkipped = false } }
                } else {
                    Button("Skip", systemImage: "xmark", role: .destructive) { update(match.id) { $0.isSkipped = true } }
                }
            }
            .labelStyle(.iconOnly)
            .menuStyle(.borderlessButton)
            .fixedSize()
        }
    }

    private func update(_ id: UUID, _ change: (inout NameMatch) -> Void) {
        guard let index = matches.firstIndex(where: { $0.id == id }) else { return }
        change(&matches[index])
    }

    private func choose(_ dance: DanceSummary, for id: UUID) {
        update(id) {
            $0.chosen = dance
            $0.isConfirmed = true
            $0.isSkipped = false
            if !$0.candidates.contains(dance) { $0.candidates.insert(dance, at: 0) }
        }
    }

    private func resolve() async {
        isResolving = true
        defer { isResolving = false }
        var result: [NameMatch] = []
        for name in names {
            let found = (try? await DanceDatabase.shared.matches(forName: name)) ?? (exact: [], similar: [])
            let candidates = found.exact.isEmpty ? found.similar : found.exact
            // A single exact match is settled; anything else waits for the user.
            let chosen = found.exact.count == 1 ? found.exact.first : nil
            result.append(NameMatch(name: name, candidates: candidates, isExact: !found.exact.isEmpty, chosen: chosen, isConfirmed: chosen != nil))
        }
        matches = result
        isReviewing = true
    }

    private func create() {
        let existing = plans.map(\.name)
        let plan = ClassPlan(
            name: CollectionStore.uniqueName(name.isEmpty ? kind.label : name, existing: existing),
            date: date, kind: kind
        )
        modelContext.insert(plan)
        for match in matches where !match.isSkipped {
            if let dance = match.chosen { plan.append(ClassPlanItem(dance: dance, kind: .dance)) }
        }
        dismiss()
    }
}
