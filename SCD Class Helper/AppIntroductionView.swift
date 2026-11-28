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
        .navigationTitle(.infoHowToTitle)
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
            Label("Look up dances, including their cribs, diagrams and videos.", systemImage: "figure.dance")
            Label("Follow list publishers to see the lists they share.", systemImage: "person.crop.circle.badge.checkmark")
        }
    }

    private var teacherFeatures: some View {
        Section("For Teachers") {
            Label("Track the books you own and see which books are needed for a class.", systemImage: "books.vertical")
            Label("Add teaching notes and PDF attachments to dances.", systemImage: "note.text")
            Label("Assign music to a class and open cribs full screen with notes and the music player.", systemImage: "music.note")
        }
    }
}
