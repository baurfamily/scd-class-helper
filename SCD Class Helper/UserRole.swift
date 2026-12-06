import SwiftUI

/// How the person uses the app, which decides which optional features start out on.
enum UserRole: String, CaseIterable, Identifiable {
    case teacher, dancer

    /// Set once the first-launch question has been answered.
    static let answeredKey = "hasChosenUserRole"
    static let selectedRoleKey = "selectedUserRole"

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
        defaults.set(rawValue, forKey: Self.selectedRoleKey)
        defaults.set(self == .teacher, forKey: BookTracking.key)
        defaults.set(self == .teacher, forKey: Self.itemDetailsKey)
        defaults.set(self == .teacher, forKey: Self.listPresentationKey)
        defaults.set(
            DanceDetailSection.storageValue(for: DanceDetailSection.allCases.filter(enabledSections.contains)),
            forKey: DanceDetailSection.visibilityKey
        )
    }

    static var current: UserRole? {
        UserDefaults.standard.string(forKey: selectedRoleKey).flatMap(UserRole.init(rawValue:))
    }
}

enum Onboarding {
    static let completedKey = "hasCompletedOnboarding"
    static let publicListsTipPendingKey = "publicListsWelcomeTipPending"

    static let privacyURL = URL(string: "https://github.com/baurfamily/scd-class-helper/blob/main/PRIVACY.md")!
    static let strathspeyURL = URL(string: "https://my.strathspey.org")!
    static let aboutSCDURL = URL(string: "https://rscds.org/start-dancing/what-is-scottish-country-dancing/")!

    #if DEBUG
    static let resetOnNextLaunchKey = "resetAppOnNextLaunch"

    static func consumeLaunchReset() {
        let defaults = UserDefaults.standard
        guard defaults.bool(forKey: resetOnNextLaunchKey) else { return }
        defaults.removeObject(forKey: resetOnNextLaunchKey)
        for key in defaults.dictionaryRepresentation().keys where key.hasPrefix("last.") {
            defaults.removeObject(forKey: key)
        }
        for key in [
            UserRole.answeredKey,
            UserRole.selectedRoleKey,
            AnalyticsConsent.key,
            completedKey,
            publicListsTipPendingKey
        ] {
            defaults.removeObject(forKey: key)
        }
        defaults.set(true, forKey: DatabaseUpdater.reloadOnNextLaunchKey)
    }
    #endif
}

/// Asked on first launch, and again from Settings, where it can be cancelled.
struct UserRolePrompt: View {
    var onCancel: (() -> Void)?
    var showsAnalyticsConsent = false
    let onChoose: (UserRole) -> Void
    @AppStorage(AnalyticsConsent.key) private var analyticsConsent = AnalyticsConsent.unanswered.rawValue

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
            if showsAnalyticsConsent {
                Text(LocalizedStringResource("Welcome!"))
                    .font(.largeTitle.bold())
                    .multilineTextAlignment(.center)
            }
            Text(.userPersonaQuestion)
                .font(.title2.bold())
                .multilineTextAlignment(.center)
            if showsAnalyticsConsent {
                DisclosureGroup(LocalizedStringResource("What is SCD?")) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(LocalizedStringResource("SCD stands for Scottish Country Dancing. There are classes all over the world!"))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Link(destination: Onboarding.aboutSCDURL) {
                            Label(LocalizedStringResource("Learn more from the RSCDS"), systemImage: "arrow.up.right")
                        }
                        .font(.subheadline.weight(.medium))
                    }
                    .padding(.top, 6)
                }
                .font(.subheadline.weight(.medium))
                .frame(maxWidth: 420)
            }
            Text(LocalizedStringResource("Choose one to get started"))
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            VStack(spacing: 12) {
                ForEach(UserRole.allCases) { role in
                    Button { choose(role) } label: {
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
            Text(.helpRoleReset)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            if showsAnalyticsConsent {
                VStack(alignment: .leading, spacing: 10) {
                    Toggle(
                        LocalizedStringResource("Share anonymous usage data"),
                        isOn: Binding(
                            get: { analyticsConsent == AnalyticsConsent.granted.rawValue },
                            set: { analyticsConsent = ($0 ? AnalyticsConsent.granted : .denied).rawValue }
                        )
                    )
                    Text(LocalizedStringResource("Optional analytics are used only to improve app performance, diagnose crashes and errors, and understand app usage. No personal user data is tracked. You can change this later in Settings > About."))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Link(LocalizedStringResource("Privacy Policy"), destination: Onboarding.privacyURL)
                        .font(.footnote.weight(.medium))
                }
                .padding(.top, 8)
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

    private func choose(_ role: UserRole) {
        if showsAnalyticsConsent && analyticsConsent == AnalyticsConsent.unanswered.rawValue {
            analyticsConsent = AnalyticsConsent.denied.rawValue
        }
        onChoose(role)
        if showsAnalyticsConsent {
            AnalyticsConsent.startIfGranted()
        }
    }
}
