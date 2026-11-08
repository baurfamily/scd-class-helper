import SwiftUI

struct ListSearchView: View {
    @Binding var mode: PublicListsMode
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

    var body: some View {
        NavigationSplitView {
            sidebar
                .wideListColumn()
        } detail: {
            if let selection {
                DanceListDetailView(listID: selection.id, title: selection.name, ownerName: selection.ownerFullname).id(selection.id)
            } else {
                ContentUnavailableView("Select a List", systemImage: "list.bullet")
            }
        }
        .subscribeFlow(owner: $subscribeOwner)
    }

    private var sidebar: some View {
        List(selection: $selection) {
            PublicListsModePicker(mode: $mode)
            Section("Search") {
                TextField("List name", text: $name)
                    .onSubmit { runSearch() }
                TextField("Owner (username)", text: $owner)
                    .autocorrectionDisabled()
                    #if os(iOS)
                    .textInputAutocapitalization(.never)
                    #endif
                    .onSubmit { runSearch() }
                Picker("Type", selection: $type) {
                    ForEach(DanceListType.allCases) { Text($0.label).tag($0) }
                }
                Button("Search", systemImage: "magnifyingglass") { runSearch() }
                    .disabled(isLoading)
            }
            if hasSearched {
                Section("Results") {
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
                            Button("Subscribe to \(summary.ownerFullname ?? summary.owner)", systemImage: "person.badge.plus") {
                                subscribeOwner = summary.owner
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("Public Lists")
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
