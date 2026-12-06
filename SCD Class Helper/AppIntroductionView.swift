import SwiftUI

struct AppIntroductionView: View {
    var role: UserRole? = nil
    var onDone: (() -> Void)? = nil
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        List {
            if role == nil || role == .dancer {
                dancerFeatures
            }
            if role == nil || role == .teacher {
                teacherFeatures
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
            Label(.helpTeachingNotes, systemImage: "note.text")
            Label(.helpMusic, systemImage: "music.note")
            Label(.helpTextCribs, systemImage: "scribble.variable")
            
        }
    }
}
