import SwiftUI
import SwiftData

struct ContentView: View {
    @State private var updater = DatabaseUpdater()
    @Environment(\.modelContext) private var modelContext

    var body: some View {
        Group {
            if updater.state == .ready {
                TabView {
                    Tab("Dances", systemImage: "figure.dance") {
                        DanceSearchView()
                    }
                    Tab("Books", systemImage: "books.vertical") {
                        PublicationsView()
                    }
                    Tab("Classes", systemImage: "list.bullet.clipboard") {
                        ClassPlansView()
                    }
                    Tab("Lists", systemImage: "magnifyingglass") {
                        ListSearchView()
                    }
                    Tab("Saved", systemImage: "bookmark") {
                        SavedListsView()
                    }
                    Tab("Settings", systemImage: "gearshape") {
                        NavigationStack { DatabaseSettingsView() }
                    }
                }
            } else {
                DatabaseGateView()
            }
        }
        .environment(updater)
        .safeAreaInset(edge: .bottom, spacing: 0) { NowPlayingBar() }
        .task {
            CollectionStore.prepare(modelContext)
            await updater.start()
        }
    }
}

#Preview {
    ContentView()
        .modelContainer(for: [SavedList.self, ClassPlan.self, ClassPlanItem.self, OwnedPublication.self, BookCollection.self, CollectionBook.self], inMemory: true)
}
