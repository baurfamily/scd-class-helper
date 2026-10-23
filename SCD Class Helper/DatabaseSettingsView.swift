import SwiftUI

struct DatabaseSettingsView: View {
    @Environment(DatabaseUpdater.self) private var updater
    @AppStorage(DanceDetailSection.orderKey) private var sectionOrder = DanceDetailSection.defaultOrderStorage
    @AppStorage(DanceDetailSection.visibilityKey) private var visibleSectionStorage = DanceDetailSection.defaultVisibleStorage
    @AppStorage(DanceCribPreferences.orderKey) private var cribOrder = ""
    @AppStorage(DanceCribPreferences.excludedKey) private var excludedCribSources = ""
    @AppStorage(DanceDiagramPreferences.orderKey) private var diagramOrder = ""
    @AppStorage(DanceDiagramPreferences.excludedKey) private var excludedDiagramSources = ""
    @State private var cribSources: [DanceCribSource] = []
    @State private var diagramSources: [DanceDiagramSource] = []
    @State private var showingRolePrompt = false
    @AppStorage(BookTracking.key) private var trackBooks = true
    @AppStorage(UserRole.itemDetailsKey) private var showsItemDetails = true

    private var orderedSections: [DanceDetailSection] {
        DanceDetailSection.ordered(from: sectionOrder)
    }

    private var visibleSections: Set<DanceDetailSection> {
        DanceDetailSection.visible(from: visibleSectionStorage)
    }

    private var summaryParts: [DanceDetailSection] { orderedSections.filter(\.isSummaryPart) }
    private var detailParts: [DanceDetailSection] { orderedSections.filter { !$0.isSummaryPart } }

    /// Toggles that reorder within their own group; the two groups never mix on the dance page.
    private func sectionToggles(_ sections: [DanceDetailSection]) -> some View {
        ForEach(sections) { section in
            Toggle(section.title, isOn: Binding(
                get: { visibleSections.contains(section) },
                set: { isVisible in
                    var visible = visibleSections
                    if isVisible {
                        visible.insert(section)
                    } else {
                        visible.remove(section)
                    }
                    visibleSectionStorage = DanceDetailSection.storageValue(
                        for: DanceDetailSection.allCases.filter { visible.contains($0) }
                    )
                }
            ))
            .accessibilityIdentifier("danceDetailSection.\(section.rawValue)")
        }
        .onMove { source, destination in
            var reordered = sections
            reordered.move(fromOffsets: source, toOffset: destination)
            let isSummary = sections.first?.isSummaryPart ?? true
            sectionOrder = DanceDetailSection.storageValue(for: isSummary ? reordered + detailParts : summaryParts + reordered)
        }
    }

    private var orderedCribSources: [DanceCribSource] {
        DanceCribPreferences.orderedSources(cribSources, from: cribOrder)
    }

    private var orderedDiagramSources: [DanceDiagramSource] {
        DanceDiagramPreferences.orderedSources(diagramSources, from: diagramOrder)
    }

    private var excludedCribSourceIDs: Set<Int> {
        DanceCribPreferences.excludedSourceIDs(from: excludedCribSources)
    }

    private var excludedDiagramSourceIDs: Set<Int> {
        DanceDiagramPreferences.excludedSourceIDs(from: excludedDiagramSources)
    }

    var body: some View {
        List {
            Section {
                Button("Reset defaults", systemImage: "arrow.counterclockwise") {
                    showingRolePrompt = true
                }
            }
            Section {
                sectionToggles(summaryParts)
            } header: {
                Text("Dance Summary")
            } footer: {
                Text("On shows it in the Summary section of the dance's page; off moves it to the Summary page.")
            }
            Section {
                sectionToggles(detailParts)
            } header: {
                Text("Dance Info")
            } footer: {
                Text("Off hides it.")
            }
            Section {
                Toggle("Details for Non-Dance Items", isOn: $showsItemDetails)
                    .accessibilityIdentifier("showsItemDetails")
            } footer: {
                Text("Lets headings, notes, steps and other class items open their own page with music, teaching notes and an attachment. Off hides the arrow and skips them when stepping.")
            }
            Section {
                Toggle("Track Books", isOn: $trackBooks)
                    .accessibilityIdentifier("trackBooks")
            } footer: {
                Text("Shows the Books tab, the My Books Only filter and Books Needed. Your collections are kept when this is off.")
            }
            Section("Crib order") {
                ForEach(orderedCribSources) { source in
                    sourceToggle(source)
                }
                .onMove { source, destination in
                    var reordered = orderedCribSources
                    reordered.move(fromOffsets: source, toOffset: destination)
                    cribOrder = DanceCribPreferences.storageValue(for: reordered.map(\.id))
                }
            }
            .headerProminence(.increased)
            Section("Diagram order") {
                ForEach(orderedDiagramSources) { source in
                    diagramSourceToggle(source)
                }
                .onMove { source, destination in
                    var reordered = orderedDiagramSources
                    reordered.move(fromOffsets: source, toOffset: destination)
                    diagramOrder = DanceDiagramPreferences.storageValue(for: reordered.map(\.id))
                }
            }
            .headerProminence(.increased)
            Section("Dance Database") {
                if let version = updater.dumpVersion {
                    LabeledContent("Data from", value: formatted(version))
                }
                LabeledContent("Dances", value: updater.danceCount.formatted())
                LabeledContent("Publications", value: updater.publicationCount.formatted())
                LabeledContent("RSCDS Publications", value: updater.rscdsPublicationCount.formatted())
                if let source = updater.source {
                    LabeledContent("Downloaded from", value: source)
                }
                if let status = updater.updateStatus {
                    Text(status).font(.footnote).foregroundStyle(.secondary)
                }
                if let note = updater.sharedCopyNote, updater.source == "Strathspey server" {
                    Text(note).font(.footnote).foregroundStyle(.secondary)
                }
                Button("Update Now", systemImage: "arrow.down.circle") {
                    Task { await updater.update() }
                }
                .disabled(updater.state == .downloading || updater.state == .importing)
                if updater.state == .downloading { ProgressView("Downloading…", value: updater.progress) }
                if updater.state == .importing { ProgressView("Importing…", value: updater.progress) }
                if let error = updater.lastUpdateError {
                    Text("Last update failed: \(error)").foregroundStyle(.red).textSelection(.enabled)
                }
            }
            Section("Attribution") {
                Text("Dance data from the Strathspey Scottish Country Dance Database (my.strathspey.org), licensed under Creative Commons Attribution 3.0 Germany.")
                    .font(.footnote)
            }
        }
        .navigationTitle("Settings")
        .toolbar {
            #if os(iOS)
            ToolbarItem(placement: .primaryAction) {
                EditButton()
            }
            #endif
        }
        .sheet(isPresented: $showingRolePrompt) {
            UserRolePrompt(onCancel: { showingRolePrompt = false }) { role in
                resetPreferences()
                role.apply()
                showingRolePrompt = false
            }
        }
        .task {
            let sources = (try? await DanceDatabase.shared.cribSources()) ?? []
            cribSources = sources
            let normalizedOrder = DanceCribPreferences.orderedSources(sources, from: cribOrder).map(\.id)
            let storage = DanceCribPreferences.storageValue(for: normalizedOrder)
            if cribOrder != storage { cribOrder = storage }

            let diagrams = (try? await DanceDatabase.shared.diagramSources()) ?? []
            diagramSources = diagrams
            let normalizedDiagramOrder = DanceDiagramPreferences.orderedSources(diagrams, from: diagramOrder).map(\.id)
            let diagramStorage = DanceDiagramPreferences.storageValue(for: normalizedDiagramOrder)
            if diagramOrder != diagramStorage { diagramOrder = diagramStorage }
        }
    }

    private func sourceToggle(_ source: DanceCribSource) -> some View {
        Toggle(isOn: Binding(
            get: { !excludedCribSourceIDs.contains(source.id) },
            set: { enabled in
                var excluded = excludedCribSourceIDs
                if enabled {
                    excluded.remove(source.id)
                } else {
                    excluded.insert(source.id)
                }
                excludedCribSources = DanceCribPreferences.storageValue(for: excluded.sorted())
            }
        )) {
            Text("\(source.name) [\(source.cribCount)]")
        }
        .accessibilityIdentifier("cribSource.\(source.id)")
    }

    private func diagramSourceToggle(_ source: DanceDiagramSource) -> some View {
        Toggle(isOn: Binding(
            get: { !excludedDiagramSourceIDs.contains(source.id) },
            set: { enabled in
                var excluded = excludedDiagramSourceIDs
                if enabled {
                    excluded.remove(source.id)
                } else {
                    excluded.insert(source.id)
                }
                excludedDiagramSources = DanceDiagramPreferences.storageValue(for: excluded.sorted())
            }
        )) {
            Text("\(source.name) [\(source.diagramCount)]")
        }
        .accessibilityIdentifier("diagramSource.\(source.id)")
    }

    private func resetPreferences() {
        sectionOrder = DanceDetailSection.defaultOrderStorage
        visibleSectionStorage = DanceDetailSection.defaultVisibleStorage
        trackBooks = true
        showsItemDetails = true
        excludedCribSources = ""
        diagramOrder = ""
        excludedDiagramSources = ""
    }

    private func formatted(_ version: String) -> String {
        guard version.count == 8 else { return version }
        return "\(version.prefix(4))-\(version.dropFirst(4).prefix(2))-\(version.suffix(2))"
    }
}

/// Shown instead of the app until the dance database is available.
struct DatabaseGateView: View {
    @Environment(DatabaseUpdater.self) private var updater

    var body: some View {
        VStack(spacing: 16) {
            switch updater.state {
            case .failed(let message):
                ContentUnavailableView("Couldn't Download Dances", systemImage: "wifi.exclamationmark", description: Text(message))
                Button("Try Again") { Task { await updater.update() } }
                    .buttonStyle(.borderedProminent)
            case .importing:
                progressBar(value: updater.progress)
                Text("Preparing the dance database…")
            default:
                progressBar(value: updater.progress)
                Text("Downloading the dance database (about 40 MB)…")
            }
        }
        .padding()
    }

    @ViewBuilder
    private func progressBar(value: Double?) -> some View {
        if let value {
            ProgressView(value: value) {
                EmptyView()
            } currentValueLabel: {
                Text(value, format: .percent.precision(.fractionLength(0)))
            }
            .frame(maxWidth: 280)
        } else {
            ProgressView()
        }
    }
}
