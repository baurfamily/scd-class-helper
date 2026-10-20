import SwiftUI

struct DatabaseSettingsView: View {
    @Environment(DatabaseUpdater.self) private var updater
    @AppStorage(DanceDetailSection.orderKey) private var sectionOrder = DanceDetailSection.defaultOrderStorage
    @AppStorage(DanceDetailSection.visibilityKey) private var visibleSectionStorage = DanceDetailSection.defaultOrderStorage

    private var orderedSections: [DanceDetailSection] {
        DanceDetailSection.ordered(from: sectionOrder)
    }

    private var visibleSections: Set<DanceDetailSection> {
        DanceDetailSection.visible(from: visibleSectionStorage)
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
