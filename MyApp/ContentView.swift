import SwiftUI
import SwiftData

struct ContentView: View {
    @Environment(DatabaseUpdater.self) private var updater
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
                        PublicListsView()
                    }
                }
                .tabViewStyle(.sidebarAdaptable)
                .background { SubscriptionAutoRefresh() }
            } else {
                DatabaseGateView()
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { NowPlayingBar() }
        .task {
            CollectionStore.prepare(modelContext)
            await updater.start()
        }
    }
}

#Preview {
    ContentView()
        .environment(DatabaseUpdater())
        .modelContainer(for: [SavedList.self, ClassPlan.self, ClassPlanItem.self, DanceTeachingNote.self, OwnedPublication.self, BookCollection.self, CollectionBook.self, ListSubscription.self, SubscribedList.self, DanceAttachment.self], inMemory: true)
}
