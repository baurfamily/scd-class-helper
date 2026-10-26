import SwiftUI
import SwiftData

struct ContentView: View {
    @Environment(DatabaseUpdater.self) private var updater
    @Environment(\.modelContext) private var modelContext

    private enum AppTab: String {
        case lists, dances, books, publicLists
    }

    /// The tab the user last had open; the first launch opens My Lists.
    @AppStorage("last.tab") private var selectedTab = AppTab.lists.rawValue
    /// Empty until the user answers the first-launch question.
    @AppStorage(BookTracking.key) private var trackBooks = true
    @AppStorage(UserRole.answeredKey) private var hasChosenRole = false
    @State private var introductionRole: UserRole?

    private var firstLaunchSheet: Binding<Bool> {
        Binding(
            get: { !hasChosenRole || introductionRole != nil },
            set: { if !$0 { introductionRole = nil } }
        )
    }

    private var tabSelection: Binding<AppTab> {
        Binding(
            get: {
                let tab = AppTab(rawValue: selectedTab) ?? .lists
                return tab == .books && !trackBooks ? .lists : tab
            },
            set: { selectedTab = $0.rawValue }
        )
    }

    var body: some View {
        NowPlayingContainer { mainContent }
    }

    private var mainContent: some View {
        Group {
            if updater.state == .ready || updater.hasBeenReady {
                TabView(selection: tabSelection) {
                    Tab("My Lists", systemImage: "list.bullet.clipboard", value: AppTab.lists) {
                        ClassPlansView()
                    }
                    Tab("Dances", systemImage: "figure.dance", value: AppTab.dances) {
                        DanceSearchView()
                    }
                    if trackBooks {
                        Tab("Books", systemImage: "books.vertical", value: AppTab.books) {
                            PublicationsView()
                        }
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
        .alert("Shared Copy Is Out of Date", isPresented: Binding(
            get: { updater.isAskingAboutStaleCopy },
            set: { if !$0, updater.isAskingAboutStaleCopy { updater.answerStaleCopyPrompt(download: false) } }
        )) {
            Button("Download from Strathspey") { updater.answerStaleCopyPrompt(download: true) }
            Button("Use Existing Copy", role: .cancel) { updater.answerStaleCopyPrompt(download: false) }
        } message: {
            Text("The shared copy of the dance database is out of date. Keep using the copy on this device, or download a fresh one from the Strathspey server (about 40 MB)?")
        }
        .sheet(isPresented: firstLaunchSheet) {
            Group {
                if let introductionRole {
                    NavigationStack {
                        AppIntroductionView(role: introductionRole) { self.introductionRole = nil }
                    }
                } else {
                    UserRolePrompt { role in
                        role.apply()
                        hasChosenRole = true
                        introductionRole = role
                    }
                }
            }
            .interactiveDismissDisabled(introductionRole == nil)
        }
        .task {
            CollectionStore.prepare(modelContext)
            await updater.start()
        }
    }
}

#Preview {
    ContentView()
        .environment(DatabaseUpdater())
        .modelContainer(for: [SavedList.self, ClassPlan.self, ClassPlanItem.self, DanceTeachingNote.self, OwnedPublication.self, BookCollection.self, CollectionBook.self, ListSubscription.self, SubscribedList.self, DanceAttachment.self, DanceMusic.self], inMemory: true)
}
