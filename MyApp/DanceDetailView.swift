import SwiftUI
import SwiftData

struct DanceDetailView: View {
    let summary: DanceSummary

    @Query(sort: \ClassPlan.date, order: .reverse) private var plans: [ClassPlan]
    @Query(filter: #Predicate<BookCollection> { $0.isActive }) private var activeCollections: [BookCollection]
    @State private var detail: DanceDetail?
    @State private var errorMessage: String?
    @State private var musicRecording: DanceDetail.DanceRecording?

    var body: some View {
        List {
            if let errorMessage {
                Text(errorMessage).foregroundStyle(.red)
            }
            Section {
                let shown = detail?.summary ?? summary
                if !shown.type.isEmpty { LabeledContent("Type", value: shown.type) }
                if shown.bars > 0 { LabeledContent("Bars", value: String(shown.bars)) }
                if !shown.shape.isEmpty { LabeledContent("Formation", value: shown.shape) }
                if let detail {
                    if !detail.couples.isEmpty { LabeledContent("Couples", value: detail.couples) }
                    if !detail.progression.isEmpty { LabeledContent("Progression", value: detail.progression) }
                    if let devised = detail.devised { LabeledContent("Devised", value: devised) }
                }
                if !(detail?.summary ?? summary).devisor.isEmpty { LabeledContent("Devisor", value: (detail?.summary ?? summary).devisor) }
            }
            if let detail {
                if !detail.notes.isEmpty {
                    Section("Notes") { Text(detail.notes) }
                }
                if !detail.publications.isEmpty {
                    Section("Published In") {
                        ForEach(detail.publications) { publication in
                            Label("\(publication.name)\(location(of: publication))",
                                  systemImage: activeCollections.first?.contains(publication.publicationID) == true ? "checkmark.circle.fill" : "book.closed")
                        }
                    }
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
                ForEach(detail.cribs) { crib in
                    Section("Crib – \(crib.source)") {
                        Text(crib.text).font(.callout)
                    }
                }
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

    private func location(of publication: DanceDetail.Publication) -> String {
        var parts: [String] = []
        if publication.number > 0 { parts.append("#\(publication.number)") }
        if publication.page > 0 { parts.append("p. \(publication.page)") }
        return parts.isEmpty ? "" : " (" + parts.joined(separator: ", ") + ")"
    }
}
