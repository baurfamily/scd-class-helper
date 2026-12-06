import SwiftUI

struct ListSearchView: View {
    @Environment(DatabaseUpdater.self) private var updater
    @Binding var mode: PublicListsMode
    var onSearchDances: () -> Void = {}
    var onFollowSomeone: () -> Void = {}
    @AppStorage(Onboarding.completedKey) private var hasCompletedOnboarding = false
    @AppStorage(Onboarding.publicListsTipPendingKey) private var publicListsTipPending = false
    @State private var name = ""
    @State private var owner = ""
    @State private var type: DanceListType = .any
    @State private var results: [DanceListSummary] = []
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var searchTask: Task<Void, Never>?
    @State private var hasSearched = false
    @State private var selection: DanceListSummary?
    @State private var subscribeOwner: String?
    @State private var showingWelcomeTip = false

    var body: some View {
        NavigationSplitView {
            sidebar
                .wideListColumn()
        } detail: {
            if let selection {
                DanceListDetailView(listID: selection.id, title: selection.name, ownerName: selection.ownerFullname).id(selection.id)
            } else if !updater.isReady {
                DatabaseReadinessView()
            } else {
                ContentUnavailableView(.selectAList, systemImage: "list.bullet")
            }
        }
        .subscribeFlow(owner: $subscribeOwner)
        .task(id: WelcomeTipState(hasCompletedOnboarding: hasCompletedOnboarding, isPending: publicListsTipPending)) {
            guard hasCompletedOnboarding, publicListsTipPending else { return }
            showingWelcomeTip = true
            publicListsTipPending = false
        }
    }

    private var sidebar: some View {
        List(selection: $selection) {
            PublicListsModePicker(mode: $mode)
            if showingWelcomeTip {
                Section {
                    PublicListsWelcomeTip(
                        role: UserRole.current,
                        onSearchDances: {
                            showingWelcomeTip = false
                            onSearchDances()
                        },
                        onFollowSomeone: {
                            showingWelcomeTip = false
                            onFollowSomeone()
                        },
                        onDismiss: { showingWelcomeTip = false }
                    )
                }
                .listRowBackground(Color.clear)
            }
            Section(.search) {
                TextField("List name", text: $name)
                    .onSubmit { runSearch() }
                TextField("Owner (username)", text: $owner)
                    .autocorrectionDisabled()
                    #if os(iOS)
                    .textInputAutocapitalization(.never)
                    #endif
                    .onSubmit { runSearch() }
                Picker(.typeLabel, selection: $type) {
                    ForEach(DanceListType.allCases) { Text($0.label).tag($0) }
                }
                Button(.search, systemImage: "magnifyingglass") { runSearch() }
                    .disabled(isLoading)
            }
            if hasSearched {
                Section(.results) {
                    if let errorMessage {
                        Text(errorMessage).foregroundStyle(.red)
                    } else if results.isEmpty && !isLoading {
                        Text("No lists found").foregroundStyle(.secondary)
                    }
                    ForEach(results) { summary in
                        NavigationLink(value: summary) {
                            ListRow(summary: summary)
                        }
                        .contextMenu {
                            Button(.subscribeTo(summary.ownerFullname ?? summary.owner), systemImage: "person.badge.plus") {
                                subscribeOwner = summary.owner
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle(.publicLists)
        .trackScreen("Public Lists Search")
        .overlay { if isLoading { ProgressView() } }
    }

    private func runSearch() {
        searchTask?.cancel()
        searchTask = Task {
            hasSearched = true
            await search()
        }
    }

    private func search() async {
        isLoading = true
        defer { isLoading = false }
        do {
            let page = try await StrathspeyClient.shared.searchLists(name: name, owner: owner, type: type)
            guard !Task.isCancelled else { return }
            results = page.items
            errorMessage = nil
            Telemetry.shared.event("search.public_lists", attributes: ["search.result_count": page.items.count])
        } catch is CancellationError {
        } catch {
            Telemetry.shared.error("search.public_lists.failed", error)
            errorMessage = error.localizedDescription
        }
    }

    private struct WelcomeTipState: Hashable {
        let hasCompletedOnboarding: Bool
        let isPending: Bool
    }
}

private struct PublicListsWelcomeTip: View {
    let role: UserRole?
    let onSearchDances: () -> Void
    let onFollowSomeone: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                Label(LocalizedStringResource("Welcome to Public Lists"), systemImage: "lightbulb")
                    .font(.headline)
                Spacer()
                Button(action: onDismiss) {
                    Image(systemName: "xmark.circle.fill")
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .accessibilityLabel(LocalizedStringResource("Dismiss tip"))
            }

            if role == .teacher {
                Text(LocalizedStringResource("Publish class lists on the Strathspey server? Follow yourself here to have your published lists added to My Lists automatically."))
                ViewThatFits {
                    HStack {
                        Link(destination: Onboarding.strathspeyURL) {
                            Label(LocalizedStringResource("Visit Strathspey"), systemImage: "arrow.up.right")
                        }
                        Button(LocalizedStringResource("Follow Someone"), systemImage: "person.badge.plus", action: onFollowSomeone)
                    }
                    VStack(alignment: .leading) {
                        Link(destination: Onboarding.strathspeyURL) {
                            Label(LocalizedStringResource("Visit Strathspey"), systemImage: "arrow.up.right")
                        }
                        Button(LocalizedStringResource("Follow Someone"), systemImage: "person.badge.plus", action: onFollowSomeone)
                    }
                }
            } else {
                Text(LocalizedStringResource("Search for public lists from teachers and events, or use the Dances tab to find individual dances."))
                Button(LocalizedStringResource("Search Dances"), systemImage: "figure.dance", action: onSearchDances)
            }
        }
        .padding()
        .background(.quaternary, in: RoundedRectangle(cornerRadius: 12))
        .font(.subheadline)
        .accessibilityElement(children: .contain)
    }
}

struct ListRow: View {
    let summary: DanceListSummary

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(summary.name.decodingHTMLEntities).font(.headline)
            Text(subtitle).font(.subheadline).foregroundStyle(.secondary)
        }
    }

    private var subtitle: String {
        [summary.ownerFullname ?? summary.owner, summary.date, "\(summary.itemCount) items"]
            .compactMap { $0 }
            .joined(separator: " · ")
    }
}
