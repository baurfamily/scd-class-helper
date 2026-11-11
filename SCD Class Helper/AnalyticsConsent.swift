import Foundation

#if os(iOS) || os(visionOS)
import NewRelic
#endif

/// The user's answer to the first-launch analytics question. Nothing is collected until it is `.granted`.
enum AnalyticsConsent: String {
    case unanswered = ""
    case granted
    case denied

    static let key = "analyticsConsent"

    static var current: AnalyticsConsent {
        AnalyticsConsent(rawValue: UserDefaults.standard.string(forKey: key) ?? "") ?? .unanswered
    }

    @MainActor private static var started = false

    /// Starts New Relic (iOS/visionOS) or OpenTelemetry (macOS) if the user has consented. Safe to call repeatedly.
    /// Withdrawing consent takes effect the next time the app launches, since neither SDK can be fully stopped.
    @MainActor static func startIfGranted() {
        guard current == .granted, !started else { return }
        started = true
        #if os(iOS) || os(visionOS)
        // The token comes from Secrets.xcconfig (git-ignored) via the Info.plist; skip analytics if it's missing.
        if let token = Bundle.main.object(forInfoDictionaryKey: "NewRelicToken") as? String, !token.isEmpty {
            NewRelic.start(withApplicationToken: token)
            Telemetry.shared.start()
        }
        #elseif os(macOS)
        Telemetry.shared.start()
        #endif
    }
}
