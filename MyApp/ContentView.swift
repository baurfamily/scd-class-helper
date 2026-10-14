import SwiftUI
import SwiftData

struct ContentView: View {
    @State private var updater = DatabaseUpdater()

    var body: some View {
        Group {
            if updater.state == .ready {
                TabView {
                    Tab("Dances", systemImage: "figure.dance") {
                        NavigationStack { DanceSearchView() }
                    }
                    Tab("Lists", systemImage: "magnifyingglass") {
                        NavigationStack { ListSearchView() }
                    }
                    Tab("Saved", systemImage: "bookmark") {
                        NavigationStack { SavedListsView() }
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
        .task { await updater.start() }
    }
}

#Preview {
    ContentView()
        .modelContainer(for: SavedList.self, inMemory: true)
}
