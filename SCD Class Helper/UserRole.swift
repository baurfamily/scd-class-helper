import SwiftUI

/// How the person uses the app, which decides which optional features start out on.
enum UserRole: String, CaseIterable, Identifiable {
    case teacher, dancer

    /// Set once the first-launch question has been answered; the answer itself isn't kept.
    static let answeredKey = "hasChosenUserRole"

    /// Whether non-dance plan items open their own page.
    static let itemDetailsKey = "showsItemDetails"
    /// Whether the teacher-facing list presentation action appears in list summaries.
    static let listPresentationKey = "showsListPresentation"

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

    /// Dancers keep only intensity on the main page and don't see recordings.
    private var enabledSections: Set<DanceDetailSection> {
        self == .dancer
            ? DanceDetailSection.teacherDefault.subtracting([.notes, .teachingNotes, .attachments, .recordings])
            : DanceDetailSection.teacherDefault
    }

    /// Chooses the dance detail layout to suit the role. Settings can still change it afterwards.
    func apply(to defaults: UserDefaults = .standard) {
        defaults.set(self == .teacher, forKey: BookTracking.key)
        defaults.set(self == .teacher, forKey: Self.itemDetailsKey)
        defaults.set(self == .teacher, forKey: Self.listPresentationKey)
        defaults.set(
            DanceDetailSection.storageValue(for: DanceDetailSection.allCases.filter(enabledSections.contains)),
            forKey: DanceDetailSection.visibilityKey
        )
    }
}

/// Asked on first launch, and again from Settings, where it can be cancelled.
struct UserRolePrompt: View {
    var onCancel: (() -> Void)?
    let onChoose: (UserRole) -> Void

    var body: some View {
        ScrollView {
            content
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    private var content: some View {
        VStack(spacing: 20) {
            Image(systemName: "figure.socialdance")
                .font(.system(size: 48))
                .foregroundStyle(.tint)
                .accessibilityHidden(true)
            Text(.userPersonaQuestion)
                .font(.title2.bold())
                .multilineTextAlignment(.center)
            Text(.helpRoleReset)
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
                                Text(.userPersonaPrompt(role.title)).font(.headline)
                                Text(role.summary)
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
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
                Button(.cancel, role: .cancel, action: onCancel)
                    .accessibilityIdentifier("userRole.cancel")
            }
        }
        .padding(24)
        .frame(maxWidth: 480)
        .frame(maxWidth: .infinity)
    }
}
