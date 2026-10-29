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
        #if os(macOS)
        // One window per area, opened from the Window menu (or the shortcuts below) instead of a tab bar.
        areaWindow(.lists)
        areaWindow(.dances)
        areaWindow(.books)
        areaWindow(.publicLists)
        Window("Now Playing", id: NowPlayingWindow.id) {
            NowPlayingWindow()
        }
        .windowResizability(.contentSize)
        .defaultSize(width: 480, height: 120)
        Settings {
            DatabaseSettingsView()
                .environment(updater)
                .frame(width: 480, height: 440)
        }
        .commands { AreaCommands() }
        #else
        WindowGroup {
            ContentView()
                .environment(updater)
        }
        .modelContainer(PersonalData.container)
        #endif
    }

    #if os(macOS)
    private func areaWindow(_ tab: AppTab) -> some Scene {
        Window(tab.title, id: tab.rawValue) {
            ContentView(window: tab)
                .environment(updater)
                .frame(minWidth: 700, minHeight: 500)
        }
        .defaultSize(width: tab == .dances || tab == .publicLists ? 1200 : 1350, height: 900)
        .modelContainer(PersonalData.container)
    }
    #endif
}

#if os(macOS)
/// Menu items that open each area's window.
private struct AreaCommands: Commands {
    @Environment(\.openWindow) private var openWindow
    @AppStorage(BookTracking.key) private var trackBooks = true

    var body: some Commands {
        CommandGroup(after: .newItem) {
            ForEach(Array(AppTab.allCases.enumerated()), id: \.element) { index, tab in
                if tab != .books || trackBooks {
                    Button("Open \(tab.title)") { openWindow(id: tab.rawValue) }
                        .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")), modifiers: [.command, .option])
                }
            }
            Button("Show Now Playing") { openWindow(id: NowPlayingWindow.id) }
                .keyboardShortcut("0", modifiers: [.command, .option])
        }
    }
}
#endif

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
