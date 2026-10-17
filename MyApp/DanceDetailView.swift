import SwiftUI
import SwiftData

struct DanceDetailView: View {
    let summary: DanceSummary

    @Query(sort: \ClassPlan.date, order: .reverse) private var plans: [ClassPlan]
    @Query(filter: #Predicate<BookCollection> { $0.isActive }) private var activeCollections: [BookCollection]
    @State private var detail: DanceDetail?
    @State private var errorMessage: String?
    @State private var musicRecording: DanceDetail.DanceRecording?
    @State private var summaryExpanded = false
    @State private var notesExpanded = false
    @State private var showAllPublications = false

    private var shown: DanceSummary { detail?.summary ?? summary }
    private var active: BookCollection? { activeCollections.first }

    private func inActive(_ publication: DanceDetail.Publication) -> Bool {
        active?.contains(publication.publicationID) == true
    }

    /// The publication to quote in the summary: one from the active collection if possible.
    private var primaryPublication: DanceDetail.Publication? {
        detail?.publications.first(where: inActive) ?? detail?.publications.first
    }

    var body: some View {
        List {
            if let errorMessage {
                Text(errorMessage).foregroundStyle(.red)
            }
            summarySection
            if let detail {
                if !detail.notes.isEmpty {
                    Section {
                        DisclosureGroup(isExpanded: $notesExpanded) {
                            Text(detail.notes)
                        } label: {
                            Label("Notes", systemImage: "note.text")
                        }
                    }
                }
                ForEach(Array(detail.cribs.enumerated()), id: \.element.id) { index, crib in
                    CribSection(crib: crib, bars: shown.bars, startsExpanded: index == 0)
                }
                if !detail.recordings.isEmpty {
                    Section("Recordings") {
                        ForEach(detail.recordings) { recording in
                            Button {
                                musicRecording = recording
                            } label: {
                                HStack {
                                    VStack(alignment: .leading) {
                                        Text(recording.name).foregroundStyle(.primary)
                                        Text([recording.artist, recording.album].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
                                            .font(.subheadline).foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Image(systemName: "play.circle")
                                }
                            }
                        }
                    }
                }
                publicationsSection(detail)
            } else if errorMessage == nil {
                ProgressView()
            }
        }
        .navigationTitle(summary.displayName)
        .sheet(item: $musicRecording) { MusicMatchView(recording: $0) }
        .toolbar {
            ToolbarItem {
                Menu("Add to Class", systemImage: "plus") {
                    if plans.isEmpty {
                        Text("Create a class first")
                    }
                    ForEach(plans) { plan in
                        Button(plan.name) { plan.append(ClassPlanItem(dance: summary)) }
                    }
                }
            }
        }
        .task {
            do {
                detail = try await DanceDatabase.shared.detail(id: summary.id)
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    @ViewBuilder
    private var summarySection: some View {
        Section {
            Button {
                withAnimation { summaryExpanded.toggle() }
            } label: {
                HStack(spacing: 16) {
                    ViewThatFits(in: .horizontal) {
                        descriptionText(abbreviated: false)
                        descriptionText(abbreviated: true)
                    }
                    Spacer()
                    if let primaryPublication {
                        Text(primaryPublication.shortName.isEmpty ? primaryPublication.name : primaryPublication.shortName)
                            .foregroundStyle(.secondary).lineLimit(1)
                    }
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                        .rotationEffect(.degrees(summaryExpanded ? 90 : 0))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if summaryExpanded {
                if shown.bars > 0 { LabeledContent("Bars", value: String(shown.bars)) }
                if let detail {
                    if !detail.couples.isEmpty { LabeledContent("Couples", value: detail.couples) }
                    if !detail.progression.isEmpty { LabeledContent("Progression", value: detail.progression) }
                    if let devised = detail.devised { LabeledContent("Devised", value: devised) }
                }
                if !shown.devisor.isEmpty { LabeledContent("Devisor", value: shown.devisor) }
                if let detail {
                    if !detail.formations.isEmpty { listedRow("Formations", detail.formations) }
                    if !detail.steps.isEmpty { listedRow("Steps", detail.steps) }
                }
            }
        }
    }

    /// e.g. "Strathspey 32B 3C L4", or "S32 3C L4" when space is tight.
    private func descriptionText(abbreviated: Bool) -> some View {
        let type = shown.type == "(unknown)" ? "" : shown.type
        let couples = detail.flatMap { $0.couples.firstMatch(of: #/^(\d+)\s*couple/#)?.output.1 }.map { "\($0)C" }
        var parts: [String] = []
        if abbreviated {
            parts.append(String(type.prefix(1)) + (shown.bars > 0 ? String(shown.bars) : ""))
        } else {
            if !type.isEmpty { parts.append(type) }
            if shown.bars > 0 { parts.append("\(shown.bars)B") }
        }
        if let couples { parts.append(couples) }
        if !shown.shape.isEmpty { parts.append(shown.shape) }
        return Text(parts.joined(separator: " ")).font(.headline).lineLimit(1)
    }

    private func listedRow(_ title: String, _ values: [String]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).foregroundStyle(.secondary)
            ForEach(values, id: \.self) { Text($0) }
        }
    }

    @ViewBuilder
    private func publicationsSection(_ detail: DanceDetail) -> some View {
        if !detail.publications.isEmpty {
            let mine = detail.publications.filter(inActive)
            let showing = (showAllPublications || active == nil) ? detail.publications : mine
            Section("Published In") {
                ForEach(showing) { publication in
                    Label("\(publication.name)\(location(of: publication))",
                          systemImage: inActive(publication) ? "checkmark.circle.fill" : "book.closed")
                }
                if active != nil && mine.count < detail.publications.count {
                    Button(showAllPublications ? "Show Only My Collection" : "Show All \(detail.publications.count) Publications") {
                        withAnimation { showAllPublications.toggle() }
                    }
                }
            }
        }
    }

    private func location(of publication: DanceDetail.Publication) -> String {
        var parts: [String] = []
        if publication.number > 0 { parts.append("#\(publication.number)") }
        if publication.page > 0 { parts.append("p. \(publication.page)") }
        return parts.isEmpty ? "" : " (" + parts.joined(separator: ", ") + ")"
    }
}

/// A crib as a table of bars and instructions, collapsible.
private struct CribSection: View {
    let crib: DanceDetail.Crib
    let bars: Int
    let startsExpanded: Bool

    @State private var expanded: Bool?

    private var isExpanded: Bool { expanded ?? startsExpanded }

    var body: some View {
        let parsed = ParsedCrib(text: crib.text, totalBars: bars)
        Section {
            if isExpanded {
                if let parsed {
                    ForEach(parsed.rows) { row in
                        HStack(alignment: .firstTextBaseline, spacing: 12) {
                            Text(row.bars)
                                .font(.body.monospacedDigit().weight(.semibold))
                                .frame(width: 64, alignment: .leading)
                            VStack(alignment: .leading, spacing: 4) {
                                ForEach(Array(row.lines.enumerated()), id: \.offset) { _, line in
                                    Text(line)
                                }
                            }
                        }
                        .listRowBackground(row.id.isMultiple(of: 2) ? Color.clear : Color.secondary.opacity(0.1))
                    }
                    if !parsed.footnote.isEmpty {
                        Text(parsed.footnote).font(.footnote).foregroundStyle(.secondary)
                    }
                } else {
                    Text(crib.text).font(.callout)
                }
            }
        } header: {
            Button {
                withAnimation { expanded = !isExpanded }
            } label: {
                HStack {
                    Text("Crib – \(crib.source)")
                    Spacer()
                    Image(systemName: "chevron.right")
                        .rotationEffect(.degrees(isExpanded ? 90 : 0))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }
}
