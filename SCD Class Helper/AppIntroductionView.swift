import SwiftUI

struct AppIntroductionView: View {
    var role: UserRole? = nil
    var onDone: (() -> Void)? = nil
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        List {
            if role == .dancer {
                dancerFeatures
                teacherFeatures
            } else {
                teacherFeatures
                dancerFeatures
            }
        }
        .navigationTitle(.howToTitle)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Done") {
                    if let onDone {
                        onDone()
                    } else {
                        dismiss()
                    }
                }
            }
        }
    }

    private var dancerFeatures: some View {
        Section("For Dancers") {
            Label(.helpDanceInfo, systemImage: "figure.dance")
            Label(.followPublisherTitle, systemImage: "person.crop.circle.badge.checkmark")
        }
    }

    private var teacherFeatures: some View {
        Section("For Teachers") {
            Label(.helpBooks, systemImage: "books.vertical")
            Label(.teachingNotesInfoText, systemImage: "note.text")
            Label("Help Text Cribs", systemImage: "music.note")
            Label(.helpMusic, systemImage: "music.note")
        }
    }
}
