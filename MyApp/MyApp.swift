import SwiftUI
import SwiftData

@main struct SCDClassHelperApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .modelContainer(PersonalData.container)
    }
}

/// Personal data (lists, collections, saved lists) lives in SwiftData and syncs through the
/// user's private iCloud database once the iCloud/CloudKit capability is enabled. The dance
/// database is public and is downloaded separately on each device, so it isn't synced.
enum PersonalData {
    static let container: ModelContainer = {
        let schema = Schema([SavedList.self, ClassPlan.self, ClassPlanItem.self, OwnedPublication.self, BookCollection.self, CollectionBook.self])
        do {
            // `.automatic` syncs when the app has a CloudKit container, and stays local otherwise.
            return try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, cloudKitDatabase: .automatic))
        } catch {
            fatalError("Could not create the data store: \(error)")
        }
    }()
}
