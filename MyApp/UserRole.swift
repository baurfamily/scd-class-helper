import SwiftUI

/// How the person uses the app, which decides which optional features start out on.
enum UserRole: String, CaseIterable, Identifiable {
    case teacher, dancer

    /// Set once the first-launch question has been answered; the answer itself isn't kept.
    static let answeredKey = "hasChosenUserRole"

    var id: Self { self }

    var title: String {
        switch self {
        case .teacher: "Teacher"
        case .dancer: "Dancer"
        }
    }

    var summary: String {
        switch self {
        case .teacher: "Plan classes, keep teaching notes, attach files and see every feature."
        case .dancer: "Browse dances, books and lists without the teaching tools."
        }
    }

    var systemImage: String {
        switch self {
        case .teacher: "graduationcap"
        case .dancer: "figure.dance"
        }
    }

    /// Dance detail sections hidden for this role.
    private var hiddenSections: Set<DanceDetailSection> {
        self == .dancer ? [.recordings] : []
    }

    /// Turns features on or off to suit the role. Settings can still change them afterwards.
    func apply(to defaults: UserDefaults = .standard) {
        let isTeacher = self == .teacher
        defaults.set(isTeacher, forKey: "showTeachingNotes")
        defaults.set(isTeacher, forKey: "showDanceAttachments")
        defaults.set(
            DanceDetailSection.storageValue(for: DanceDetailSection.allCases.filter { !hiddenSections.contains($0) }),
            forKey: DanceDetailSection.visibilityKey
        )
    }
}

/// Asked on first launch, and again from Settings, where it can be cancelled.
struct UserRolePrompt: View {
    var onCancel: (() -> Void)?
    let onChoose: (UserRole) -> Void

    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "figure.socialdance")
                .font(.system(size: 48))
                .foregroundStyle(.tint)
                .accessibilityHidden(true)
            Text("How will you use SCD Class Helper?")
                .font(.title2.bold())
                .multilineTextAlignment(.center)
            Text("This sets which features are shown by default. You can change them any time in Settings.")
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            VStack(spacing: 12) {
                ForEach(UserRole.allCases) { role in
                    Button { onChoose(role) } label: {
                        HStack(spacing: 12) {
                            Image(systemName: role.systemImage)
                                .font(.title2)
                                .frame(width: 32)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("I'm a \(role.title)").font(.headline)
                                Text(role.summary).font(.subheadline).foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding()
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(.quaternary, in: RoundedRectangle(cornerRadius: 12))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("userRole.\(role.rawValue)")
                }
            }
            if let onCancel {
                Button("Cancel", role: .cancel, action: onCancel)
                    .accessibilityIdentifier("userRole.cancel")
            }
        }
        .padding(24)
        .frame(maxWidth: 480)
    }
}
