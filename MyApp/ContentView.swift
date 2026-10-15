import SwiftUI
import SwiftData

struct ContentView: View {
    @State private var updater = DatabaseUpdater()
    @Environment(\.modelContext) private var modelContext

    var body: some View {
        Group {
            if updater.state == .ready {
                TabView {
                    Tab("My Lists", systemImage: "list.bullet.clipboard") {
                        ClassPlansView()
                    }
                    Tab("Books", systemImage: "books.vertical") {
                        PublicationsView()
                    }
                    Tab("Dances", systemImage: "figure.dance") {
                        DanceSearchView()
                    }
                    Tab("Public Lists", systemImage: "magnifyingglass") {
                        ListSearchView()
                    }
                    Tab("Saved", systemImage: "bookmark") {
                        SavedListsView()
                    }
                    Tab("Settings", systemImage: "gearshape") {
                        NavigationStack { DatabaseSettingsView() }
                    }
                }
                .tabViewStyle(.sidebarAdaptable)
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
