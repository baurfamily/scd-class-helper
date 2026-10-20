import SwiftUI
import SwiftData

struct ContentView: View {
    @Environment(DatabaseUpdater.self) private var updater
    @Environment(\.modelContext) private var modelContext

    private enum AppTab: String {
        case lists, books, dances, publicLists
    }

    /// The tab the user last had open; the first launch opens My Lists.
    @AppStorage("last.tab") private var selectedTab = AppTab.lists.rawValue

    private var tabSelection: Binding<AppTab> {
        Binding(
            get: { AppTab(rawValue: selectedTab) ?? .lists },
            set: { selectedTab = $0.rawValue }
        )
    }

    var body: some View {
        Group {
            if updater.state == .ready {
                TabView(selection: tabSelection) {
                    Tab("My Lists", systemImage: "list.bullet.clipboard", value: AppTab.lists) {
                        ClassPlansView()
                    }
                    Tab("Books", systemImage: "books.vertical", value: AppTab.books) {
                        PublicationsView()
                    }
                    Tab("Dances", systemImage: "figure.dance", value: AppTab.dances) {
                        DanceSearchView()
                    }
                    Tab("Public Lists", systemImage: "magnifyingglass", value: AppTab.publicLists) {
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
