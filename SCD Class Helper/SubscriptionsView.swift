import SwiftUI
import SwiftData

/// Checks that an owner has published lists, then asks whether to bring in their past lists
/// before subscribing. Set `owner` to start; it is cleared when the flow ends.
private struct SubscribeFlow: ViewModifier {
    @Binding var owner: String?
    @Environment(\.modelContext) private var modelContext
    @Query private var subscriptions: [ListSubscription]

    private struct Pending: Identifiable {
        let id = UUID()
        let owner: String
        let name: String
        let lists: [DanceListSummary]
    }

    @State private var pending: Pending?
    @State private var message: String?
    @State private var isChecking = false

    func body(content: Content) -> some View {
        content
            .task(id: owner) {
                guard let name = owner?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty else {
                    owner = nil
                    return
                }
                await check(name)
            }
            .overlay { if isChecking { ProgressView().controlSize(.large) } }
            .confirmationDialog(
                "Subscribe to \(pending?.name ?? "")?",
                isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } }),
                titleVisibility: .visible,
                presenting: pending
            ) { pending in
                Button("Subscribe and Add \(pending.lists.count) Existing") {
                    SubscriptionService.subscribe(owner: pending.owner, lists: pending.lists, includePast: true, in: modelContext)
                }
                Button("Subscribe to New Lists Only") {
                    SubscriptionService.subscribe(owner: pending.owner, lists: pending.lists, includePast: false, in: modelContext)
                }
                Button("Cancel", role: .cancel) {}
            } message: { pending in
                Text("\(pending.name) has \(pending.lists.count) published \(pending.lists.count == 1 ? "list" : "lists"). Lists they publish from now on will appear in My Lists.")
            }
            .alert("Subscriptions", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("OK") {}
            } message: {
                Text(message ?? "")
            }
    }

    private func check(_ name: String) async {
        defer { owner = nil }
        if subscriptions.contains(where: { $0.owner.caseInsensitiveCompare(name) == .orderedSame }) {
            message = "You're already subscribed to \(name)."
            return
        }
        isChecking = true
        defer { isChecking = false }
        do {
            let lists = try await SubscriptionService.publishedLists(owner: name)
            guard let first = lists.first else {
                message = "No public lists were found for “\(name)”. Check the username."
                return
            }
            pending = Pending(owner: first.owner, name: first.ownerFullname ?? first.owner, lists: lists)
        } catch {
            Telemetry.shared.error("list.subscription.lookup.failed", error)
            message = "Couldn't look up \(name): \(error.localizedDescription)"
        }
    }
}

extension View {
    /// Subscribes to the owner named by the binding, after confirming with the user.
    func subscribeFlow(owner: Binding<String?>) -> some View {
        modifier(SubscribeFlow(owner: owner))
    }
}

extension SubscribedList {
    var kind: ListKind { ListKind(apiType: type) }

    var subtitle: String {
        [kind.label, date, "\(itemCount) items", ownerName.isEmpty ? owner : ownerName]
            .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
    }

    /// The list's date, or when it arrived if it has none.
    var sortDate: Date {
        date.flatMap { try? Date($0, strategy: .iso8601.year().month().day()) } ?? addedAt
    }
}

/// Checks subscriptions for new lists when the app opens, so they show up in My Lists.
struct SubscriptionAutoRefresh: View {
    @Environment(\.modelContext) private var modelContext
    @Query private var subscriptions: [ListSubscription]
    @Query private var lists: [SubscribedList]

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .task { _ = await SubscriptionService.refreshDue(subscriptions, known: lists, force: false, in: modelContext) }
    }
}

/// The Public Lists tab shows either the search or the people you follow. Both stay alive so
/// switching doesn't lose search results.
enum PublicListsMode: String, CaseIterable, Identifiable {
    case search = "Search"
    case following = "Following"

    var id: String { rawValue }
}

struct PublicListsView: View {
    @AppStorage("last.publicLists.mode") private var mode: PublicListsMode = .search

    var body: some View {
        ZStack {
            ListSearchView(mode: $mode)
                .opacity(mode == .search ? 1 : 0)
                .allowsHitTesting(mode == .search)
                .accessibilityHidden(mode != .search)
            SubscriptionsView(mode: $mode)
                .opacity(mode == .following ? 1 : 0)
                .allowsHitTesting(mode == .following)
                .accessibilityHidden(mode != .following)
        }
    }
}

struct PublicListsModePicker: View {
    @Binding var mode: PublicListsMode

    var body: some View {
        Picker("Show", selection: $mode) {
            ForEach(PublicListsMode.allCases) { Text($0.rawValue).tag($0) }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .listRowBackground(Color.clear)
    }
}

/// The people you follow. Opening one shows the lists that came from them.
struct SubscriptionsView: View {
    @Binding var mode: PublicListsMode
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \ListSubscription.owner) private var subscriptions: [ListSubscription]
    @Query private var allLists: [SubscribedList]

    @State private var showingAdd = false
    @State private var newOwner = ""
    @State private var ownerToSubscribe: String?
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            List {
                PublicListsModePicker(mode: $mode)
                if subscriptions.isEmpty {
                    ContentUnavailableView {
                        Label("No Subscriptions", systemImage: "bookmark")
                    } description: {
                        Text("Subscribe to a user and the lists they publish will show up in My Lists. You can also subscribe from a public list.")
                    } actions: {
                        Button("Subscribe to a User") { showingAdd = true }
                    }
                    .listRowBackground(Color.clear)
                }
                if let errorMessage {
                    Text(errorMessage).foregroundStyle(.red)
                }
                ForEach(subscriptions) { subscription in
                    NavigationLink(value: subscription) {
                        Label {
                            VStack(alignment: .leading) {
                                Text(subscription.displayName)
                                if !subscription.ownerName.isEmpty {
                                    Text(subscription.owner).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        } icon: {
                            Image(systemName: "person.crop.circle")
                        }
                    }
                    .swipeActions {
                        Button("Unsubscribe", role: .destructive) { unsubscribe(subscription) }
                    }
                    .contextMenu {
                        Button("Unsubscribe", systemImage: "person.badge.minus", role: .destructive) { unsubscribe(subscription) }
                    }
                }
            }
            .navigationTitle("Subscriptions")
            .trackScreen("Subscriptions")
            .navigationDestination(for: ListSubscription.self) { subscription in
                SubscriptionListsView(subscription: subscription)
            }
            .refreshable { errorMessage = await SubscriptionService.refreshDue(subscriptions, known: allLists, force: true, in: modelContext) }
            .toolbar {
                ToolbarItem {
                    Button("Subscribe", systemImage: "person.badge.plus") {
                        newOwner = ""
                        showingAdd = true
                    }
                }
            }
            .sheet(isPresented: $showingAdd) { addSheet }
        }
        .subscribeFlow(owner: $ownerToSubscribe)
    }

    private var addSheet: some View {
        NavigationStack {
            Form {
                TextField("Username", text: $newOwner)
                    .autocorrectionDisabled()
                    #if os(iOS)
                    .textInputAutocapitalization(.never)
                    #endif
                    .onSubmit(submitNewOwner)
                Text("Use the username shown on Strathspey, for example “by …” on a list.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            .formStyle(.grouped)
            .navigationTitle("Subscribe")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { showingAdd = false }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Subscribe", action: submitNewOwner)
                        .disabled(newOwner.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
        .presentationDetents([.medium])
    }

    private func submitNewOwner() {
        let name = newOwner.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return }
        showingAdd = false
        ownerToSubscribe = name
    }

    private func unsubscribe(_ subscription: ListSubscription) {
        SubscriptionService.unsubscribe(subscription, lists: allLists, in: modelContext)
    }
}

/// The lists from one subscription, including ones removed from My Lists (which can be restored).
struct SubscriptionListsView: View {
    let subscription: ListSubscription
    @Environment(\.modelContext) private var modelContext
    @Query private var allLists: [SubscribedList]
    @Query private var savedLists: [SavedList]
    @State private var showRemoved = false
    @State private var refreshError: String?

    private var ownerLists: [SubscribedList] {
        var seen = Set<Int>()
        return allLists.filter { $0.owner.caseInsensitiveCompare(subscription.owner) == .orderedSame && seen.insert($0.listID).inserted }
    }

    private var removedCount: Int { ownerLists.filter(\.isDismissed).count }

    private var lists: [SubscribedList] {
        ownerLists
            .filter { showRemoved || !$0.isDismissed }
            .sorted { $0.sortDate > $1.sortDate }
    }

    private var summaryNote: String {
        let total = ownerLists.count
        return showRemoved
            ? "Showing all \(total) lists, including \(removedCount) removed"
            : "Showing \(total - removedCount) of \(total) lists. \(removedCount) removed."
    }

    private var savedIDs: Set<Int> { Set(savedLists.map(\.listID)) }

    var body: some View {
        List {
            if let refreshError {
                Text(refreshError).foregroundStyle(.red)
            }
            if removedCount > 0 {
                Text(summaryNote)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .listRowBackground(Color.clear)
            }
            ForEach(lists) { list in
                NavigationLink(value: list) {
                    HStack(spacing: 10) {
                        Image(systemName: list.kind.symbol).foregroundStyle(.secondary).frame(width: 24)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(list.name.decodingHTMLEntities).font(.headline)
                            Text(list.subtitle).font(.subheadline).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                        if list.isDismissed {
                            Image(systemName: "bookmark.slash")
                                .foregroundStyle(.secondary)
                                .accessibilityLabel("Removed")
                        } else {
                            BookmarkBadge(isSaved: savedIDs.contains(list.listID))
                        }
                    }
                    .opacity(list.isDismissed ? 0.5 : 1)
                }
                .swipeActions {
                    if list.isDismissed {
                        Button("Restore") { list.isDismissed = false }.tint(.accentColor)
                    } else {
                        Button("Remove", role: .destructive) { list.isDismissed = true }
                    }
                }
                .contextMenu {
                    if list.isDismissed {
                        Button("Restore to My Lists", systemImage: "arrow.uturn.backward") { list.isDismissed = false }
                    } else {
                        Button("Remove from My Lists", systemImage: "minus.circle", role: .destructive) { list.isDismissed = true }
                    }
                }
            }
        }
        .navigationTitle(subscription.displayName)
        .trackScreen("Subscribed Lists")
        .navigationDestination(for: SubscribedList.self) { list in
            DanceListDetailView(listID: list.listID, title: list.name, ownerName: subscription.ownerName)
        }
        .refreshable {
            refreshError = await SubscriptionService.refresh([subscription], known: allLists, in: modelContext)
        }
        .toolbar {
            if removedCount > 0 || showRemoved {
                ToolbarItem {
                    Toggle("Show Removed", systemImage: "eye", isOn: $showRemoved)
                }
            }
        }
        .overlay {
            if lists.isEmpty {
                ContentUnavailableView("No Lists", systemImage: "bookmark", description: Text("Lists \(subscription.displayName) publishes will appear here and in My Lists."))
            }
        }
    }
}

/// Filled when the user saved the list, outline when it only arrived through a subscription.
struct BookmarkBadge: View {
    let isSaved: Bool

    var body: some View {
        Image(systemName: isSaved ? "bookmark.fill" : "bookmark")
            .foregroundStyle(isSaved ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
            .accessibilityLabel(isSaved ? "Saved" : "From subscription")
    }
}
