import SwiftUI
import SwiftData

extension View {
    /// Wider list columns on macOS, where there's room; other platforms keep the system default.
    func wideListColumn(ideal: CGFloat = 440) -> some View {
        #if os(macOS)
        navigationSplitViewColumnWidth(min: 250, ideal: ideal, max: 800)
        #else
        self
        #endif
    }
}

/// The top-level areas of the app: tabs on iOS and visionOS, separate windows on macOS.
enum AppTab: String, CaseIterable, Identifiable {
    case lists, dances, books, publicLists

    var id: String { rawValue }

    var title: String {
        switch self {
        case .lists: "My Lists"
        case .dances: "Dances"
        case .books: "Books"
        case .publicLists: "Public Lists"
        }
    }

    var systemImage: String {
        switch self {
        case .lists: "list.bullet.clipboard"
        case .dances: "figure.dance"
        case .books: "books.vertical"
        case .publicLists: "magnifyingglass"
        }
    }

    @MainActor @ViewBuilder var content: some View {
        switch self {
        case .lists: ClassPlansView()
        case .dances: DanceSearchView().trackScreen("Dances")
        case .books: PublicationsView()
        case .publicLists: PublicListsView()
        }
    }
}

struct ContentView: View {
    @Environment(DatabaseUpdater.self) private var updater
    @Environment(\.modelContext) private var modelContext

    /// When set (macOS), the view shows just this area instead of a tab bar.
    var window: AppTab?

    /// The tab the user last had open; the first launch opens My Lists.
    @AppStorage("last.tab") private var selectedTab = AppTab.lists.rawValue
    /// Empty until the user answers the first-launch question.
    @AppStorage(BookTracking.key) private var trackBooks = true
    @AppStorage(UserRole.answeredKey) private var hasChosenRole = false
    @AppStorage(AnalyticsConsent.key) private var analyticsConsent = AnalyticsConsent.unanswered.rawValue
    @State private var introductionRole: UserRole?

    /// Asked once, after the role prompt and introduction are out of the way.
    private var isAskingAboutAnalytics: Binding<Bool> {
        Binding(
            get: { hasChosenRole && introductionRole == nil && analyticsConsent == AnalyticsConsent.unanswered.rawValue },
            set: { _ in }
        )
    }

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
                Group {
                    if let window {
                        window.content
                    } else {
                        TabView(selection: tabSelection) {
                            ForEach(AppTab.allCases.filter { $0 != .books || trackBooks }) { tab in
                                Tab(tab.title, systemImage: tab.systemImage, value: tab) {
                                    tab.content
                                }
                            }
                        }
                        .tabViewStyle(.sidebarAdaptable)
                    }
                }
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
        .alert("Share Anonymous Usage Data?", isPresented: isAskingAboutAnalytics) {
            Button("Share") {
                analyticsConsent = AnalyticsConsent.granted.rawValue
                AnalyticsConsent.startIfGranted()
            }
            Button("Don't Share", role: .cancel) { analyticsConsent = AnalyticsConsent.denied.rawValue }
        } message: {
            Text("SCD Class Helper can send anonymous usage, performance, and crash information to help improve the app. It never includes your data or personal info. You can change this any time in Settings.")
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
