import SwiftUI
import SwiftData

@main struct SCDClassHelperApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .modelContainer(for: [SavedList.self, ClassPlan.self, ClassPlanItem.self, OwnedPublication.self, BookCollection.self, CollectionBook.self])
    }
}
