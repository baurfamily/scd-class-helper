import SwiftUI

struct DatabaseSettingsView: View {
    @Environment(DatabaseUpdater.self) private var updater
    @AppStorage(DanceDetailSection.orderKey) private var sectionOrder = DanceDetailSection.defaultOrderStorage
    @AppStorage(DanceDetailSection.visibilityKey) private var visibleSectionStorage = DanceDetailSection.defaultOrderStorage
    @AppStorage(DanceCribPreferences.orderKey) private var cribOrder = ""
    @AppStorage(DanceCribPreferences.excludedKey) private var excludedCribSources = ""
    @State private var cribSources: [DanceCribSource] = []
    @State private var showingResetConfirmation = false

    private var orderedSections: [DanceDetailSection] {
        DanceDetailSection.ordered(from: sectionOrder)
    }

    private var visibleSections: Set<DanceDetailSection> {
        DanceDetailSection.visible(from: visibleSectionStorage)
    }

    private var orderedCribSources: [DanceCribSource] {
        DanceCribPreferences.orderedSources(cribSources, from: cribOrder)
    }

    private var excludedCribSourceIDs: Set<Int> {
        DanceCribPreferences.excludedSourceIDs(from: excludedCribSources)
    }

    private var enabledCribSources: [DanceCribSource] {
        orderedCribSources.filter { !excludedCribSourceIDs.contains($0.id) }
    }

    private var disabledCribSources: [DanceCribSource] {
        orderedCribSources.filter { excludedCribSourceIDs.contains($0.id) }
    }

    var body: some View {
        List {
            Section("Dance Details") {
                ForEach(orderedSections) { section in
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
                    var reordered = orderedSections
                    reordered.move(fromOffsets: source, toOffset: destination)
                    sectionOrder = DanceDetailSection.storageValue(for: reordered)
                }
            }
            Section("Enabled (in order of priority)") {
                ForEach(enabledCribSources) { source in
                    sourceToggle(source)
                }
                .onMove { source, destination in
                    var reordered = enabledCribSources
                    reordered.move(fromOffsets: source, toOffset: destination)
                    cribOrder = DanceCribPreferences.storageValue(
                        for: (reordered + disabledCribSources).map(\.id)
                    )
                }
            }
            .headerProminence(.increased)
            Section("Disabled") {
                ForEach(disabledCribSources) { source in
                    sourceToggle(source)
                }
                Button("Reset to Defaults", systemImage: "arrow.counterclockwise") {
                    showingResetConfirmation = true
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
                if updater.state == .downloading { ProgressView("Downloading…") }
                if updater.state == .importing { ProgressView("Importing…") }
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
            ToolbarItem(placement: .primaryAction) {
                EditButton()
            }
        }
        .confirmationDialog(
            "Reset Settings to Defaults?",
            isPresented: $showingResetConfirmation,
            titleVisibility: .visible
        ) {
            Button("Reset to Defaults", role: .destructive, action: resetPreferences)
        } message: {
            Text("This restores dance-detail sections and crib-source preferences to their default order and visibility.")
        }
        .task {
            let sources = (try? await DanceDatabase.shared.cribSources()) ?? []
            cribSources = sources
            let normalizedOrder = DanceCribPreferences.orderedSources(sources, from: cribOrder).map(\.id)
            let storage = DanceCribPreferences.storageValue(for: normalizedOrder)
            if cribOrder != storage { cribOrder = storage }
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

    private func resetPreferences() {
        sectionOrder = DanceDetailSection.defaultOrderStorage
        visibleSectionStorage = DanceDetailSection.defaultOrderStorage
        cribOrder = ""
        excludedCribSources = ""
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
                ProgressView()
                Text("Preparing the dance database…")
            default:
                ProgressView()
                Text("Downloading the dance database (about 40 MB)…")
            }
        }
        .padding()
    }
}
