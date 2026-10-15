import SwiftUI

struct ListSearchView: View {
    @State private var name = ""
    @State private var owner = ""
    @State private var type: DanceListType = .any
    @State private var results: [DanceListSummary] = []
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var searchTask: Task<Void, Never>?
    @State private var selection: DanceListSummary?

    var body: some View {
        NavigationSplitView {
            sidebar
        } detail: {
            if let selection {
                DanceListDetailView(listID: selection.id, title: selection.name).id(selection.id)
            } else {
                ContentUnavailableView("Select a List", systemImage: "list.bullet")
            }
        }
    }

    private var sidebar: some View {
        List(selection: $selection) {
            Section {
                TextField("Owner (username)", text: $owner)
                    .autocorrectionDisabled()
                Picker("Type", selection: $type) {
                    ForEach(DanceListType.allCases) { Text($0.label).tag($0) }
                }
            }
            Section {
                if let errorMessage {
                    Text(errorMessage).foregroundStyle(.red)
                } else if results.isEmpty && !isLoading {
                    Text("No lists found").foregroundStyle(.secondary)
                }
                ForEach(results) { summary in
                    NavigationLink(value: summary) {
                        ListRow(summary: summary)
                    }
                }
            }
        }
        .navigationTitle("Public Lists")
        .searchable(text: $name, prompt: "List name")
        .overlay { if isLoading { ProgressView() } }
        .onChange(of: name) { scheduleSearch() }
        .onChange(of: owner) { scheduleSearch() }
        .onChange(of: type) { scheduleSearch() }
        .task { await search() }
    }

    /// Debounced so we don't hit the server on every keystroke.
    private func scheduleSearch() {
        searchTask?.cancel()
        searchTask = Task {
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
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
        } catch is CancellationError {
        } catch {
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
