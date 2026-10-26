import SwiftUI
import SwiftData

#if os(iOS) || os(visionOS)
import NewRelic
#endif

@main struct SCDClassHelperApp: App {
    @State private var updater = DatabaseUpdater()

    init() {
        // The token comes from Secrets.xcconfig (git-ignored) via the Info.plist; skip analytics if it's missing.
        // The NewRelic package ships no macOS slice, so analytics are iOS/visionOS only.
        #if os(iOS) || os(visionOS)
        if let token = Bundle.main.object(forInfoDictionaryKey: "NewRelicToken") as? String, !token.isEmpty {
            NewRelic.start(withApplicationToken: token)
        }
        #endif

        #if DEBUG
        if TestMode.isUITesting {
            UserRole.teacher.apply()
            UserDefaults.standard.set(true, forKey: UserRole.answeredKey)
            for key in UserDefaults.standard.dictionaryRepresentation().keys where key.hasPrefix("last.") {
                UserDefaults.standard.removeObject(forKey: key)
            }
        }
        #endif
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(updater)
        }
        .modelContainer(PersonalData.container)
        #if os(macOS)
        Settings {
            DatabaseSettingsView()
                .environment(updater)
                .frame(width: 480, height: 440)
        }
        #endif
    }
}

/// Personal data (lists, collections, saved lists, dance attachments) lives in SwiftData and syncs through the
/// user's private iCloud database once the iCloud/CloudKit capability is enabled. The dance
/// database is public and is downloaded separately on each device, so it isn't synced.
enum PersonalData {
    static let container: ModelContainer = {
        let schema = Schema([SavedList.self, ClassPlan.self, ClassPlanItem.self, DanceTeachingNote.self, OwnedPublication.self, BookCollection.self, CollectionBook.self, ListSubscription.self, SubscribedList.self, DanceAttachment.self, DanceMusic.self])
        #if DEBUG
        if TestMode.isUITesting {
            do {
                let container = try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none))
                TestFixture.seedPersonalData(container.mainContext)
                return container
            } catch {
                fatalError("Could not create the test data store: \(error)")
            }
        }
        #endif
        do {
            // `.automatic` syncs when the app has a CloudKit container, and stays local otherwise.
            return try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, cloudKitDatabase: .automatic))
        } catch {
            fatalError("Could not create the data store: \(error)")
        }
    }()
}
