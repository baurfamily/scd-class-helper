import SwiftUI
import SwiftData

/// The detail page for a plan item that isn't a dance (a warm-up, step practice, heading and so on):
/// its own music, teaching notes and attachment. It's shown in place of a dance by `DanceDetailView`,
/// so stepping and swiping between items work the same as between dances.
struct PlanItemPage: View {
    let summary: DanceSummary
    @Binding var notesExpanded: Bool
    let onEditNotes: () -> Void
    let onFullScreenNotes: () -> Void

    @Query private var items: [ClassPlanItem]

    init(summary: DanceSummary, notesExpanded: Binding<Bool>, onEditNotes: @escaping () -> Void, onFullScreenNotes: @escaping () -> Void) {
        self.summary = summary
        _notesExpanded = notesExpanded
        self.onEditNotes = onEditNotes
        self.onFullScreenNotes = onFullScreenNotes
        let key = summary.id
        _items = Query(filter: #Predicate<ClassPlanItem> { $0.itemKey == key })
    }

    var body: some View {
        List {
            Section {
                if let kind = items.first?.kind {
                    Label(kind.label, systemImage: kind.symbol).foregroundStyle(.secondary)
                }
                Text(summary.name).font(.title3.bold())
            }
            Section("Teaching Notes") {
                DanceTeachingNotesSection(
                    danceID: summary.id,
                    isExpanded: $notesExpanded,
                    onEdit: onEditNotes,
                    onFullScreen: onFullScreenNotes
                )
                .id(summary.id)
            }
            Section("Attachment") {
                DanceAttachmentRow(danceID: summary.id)
                    .id(summary.id)
            }
            DanceMusicSection(source: .item(key: summary.id, title: summary.name))
                .id(summary.id)
        }
        .navigationTitle(summary.displayName)
        .trackScreen("Plan Item")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }
}
