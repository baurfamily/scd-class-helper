import SwiftUI
import SwiftData

/// Shows a list fetched from the API (or, if `saved` is given, from local storage).
struct DanceListDetailView: View {
    let listID: Int
    let title: String
    var ownerName: String?
    var saved: SavedList?
    var selectedDance: Binding<DanceSummary?>?
    var preferredCompactColumn: Binding<NavigationSplitViewColumn>?
    var onDuplicate: ((ClassPlan) -> Void)?

    @Environment(\.modelContext) private var modelContext
    @Environment(\.openWindow) private var openWindow
    @Query private var savedMatches: [SavedList]
    @Query private var subscriptions: [ListSubscription]
    @State private var subscribeOwner: String?
    @State private var exportDocument: ExportDocument?
    @State private var showingShare = false
    @State private var showingPresentationConfiguration = false
    @State private var presentingOnDeviceMode: PresentationMode?
    @State private var pendingOnDeviceMode: PresentationMode?
    @State private var presentationSession = ListPresentationSession.shared

    @State private var list: DanceList?
    @State private var rawData: Data?
    @State private var errorMessage: String?
    @State private var refreshError: String?
    @State private var selectedItemID: String?

    init(listID: Int, title: String, ownerName: String? = nil, saved: SavedList? = nil, selectedDance: Binding<DanceSummary?>? = nil, preferredCompactColumn: Binding<NavigationSplitViewColumn>? = nil, onDuplicate: ((ClassPlan) -> Void)? = nil) {
        self.listID = listID
        self.title = title
        self.ownerName = ownerName
        self.saved = saved
        self.selectedDance = selectedDance
        self.preferredCompactColumn = preferredCompactColumn
        self.onDuplicate = onDuplicate
        _savedMatches = Query(filter: #Predicate<SavedList> { $0.listID == listID })
    }

    private var existingSave: SavedList? { savedMatches.first }

    var body: some View {
        Group {
            if let list {
                content(for: list)
            } else if let errorMessage {
                ContentUnavailableView(.loadListFailed, systemImage: "wifi.exclamationmark", description: Text(errorMessage))
            } else {
                ProgressView()
            }
        }
        .navigationTitle(title.decodingHTMLEntities)
        .trackScreen("Public List")
        .toolbar {
            if let list {
                ToolbarItem {
                    Button(.share, systemImage: "square.and.arrow.up") { showingShare = true }
                        .help(.shareList)
                }
                ToolbarItem {
                    Button(.saveToFile, systemImage: "square.and.arrow.down") {
                        exportDocument = ExportDocument(file: DataTransfer.makeFile(list: list))
                    }
                    .help(.saveThisListAsAFile)
                }
            }
            if let onDuplicate, let list {
                ToolbarItem {
                    Button(.duplicate, systemImage: "doc.on.doc") {
                        let plan = ClassPlan(copying: list)
                        modelContext.insert(plan)
                        onDuplicate(plan)
                    }
                    .help(.makeEditableCopy)
                }
            }
            if let list, !list.owner.isEmpty, !isSubscribed(to: list.owner) {
                ToolbarItem {
                    Button(.subscribe, systemImage: "person.badge.plus") { subscribeOwner = list.owner }
                        .help(.followUserPrompt(ownerDisplayName(for: list)))
                }
            }
            ToolbarItem {
                Button(existingSave == nil ? .save : .saved, systemImage: existingSave == nil ? "bookmark" : "bookmark.fill") {
                    toggleSaved()
                }
                .disabled(list == nil)
            }
        }
        .task { await load() }
        .refreshable { await refresh() }
        .subscribeFlow(owner: $subscribeOwner)
        .sheet(isPresented: $showingShare) {
            if let list { ShareListSheet(share: ListShare(list: list, ownerName: ownerDisplayName(for: list))) }
        }
        .exportDataFile(document: $exportDocument, filename: title.decodingHTMLEntities)
    }

    private func isSubscribed(to owner: String) -> Bool {
        subscriptions.contains { $0.owner.caseInsensitiveCompare(owner) == .orderedSame }
    }

    private func ownerDisplayName(for list: DanceList) -> String {
        let subscribedName = subscriptions.first {
            $0.owner.caseInsensitiveCompare(list.owner) == .orderedSame
        }?.displayName
        return [ownerName, saved?.ownerName, list.ownerFullname, subscribedName]
            .compactMap { $0 }
            .first { !$0.isEmpty } ?? list.owner
    }

    private func content(for list: DanceList) -> some View {
        List(selection: $selectedItemID) {
            if let refreshError {
                Text(refreshError).foregroundStyle(.red)
            }
            if selectedDance == nil {
                Section {
                    Label(existingSave == nil
                          ? .listPreviewMessage
                          : LocalizedStringResource.listSavedMessage,
                          systemImage: "info.circle")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            Section {
                ListHeader(
                    subtitle: [ListKind(apiType: list.type).label, list.date, list.owner.isEmpty ? nil : "by \(ownerDisplayName(for: list))"]
                        .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "),
                    notes: list.notes ?? ""
                )
            }
            Section {
                ForEach(list.listItems) { item in
                    if selectedDance != nil {
                        ItemRow(item: item, showsChevron: item.danceSummary != nil)
                            .tag(item.listDisplayItemID)
                            .selectionHighlight(selectedItemID == item.listDisplayItemID)
                    } else if let summary = item.danceSummary {
                        NavigationLink {
                            PublicDanceDetailView(
                                summary: summary,
                                siblings: list.listItems.compactMap(\.danceSummary)
                            )
                        } label: {
                            ItemRow(item: item)
                        }
                    } else {
                        ItemRow(item: item)
                    }
                }
            } header: {
                Text(.dances)
            }
            if selectedDance != nil {
                SummariesSection(
                    listName: title,
                    items: list.listItems.enumerated().map { $1.summaryItem(id: $0) },
                    onPresent: list.listItems.isEmpty ? nil : {
                        showingPresentationConfiguration = true
                    },
                    presentationIsActive: presentationSession.isActive(for: presentationKey)
                )
            }
        }
        .onChange(of: selectedItemID) { updateSelectedItem(in: list) }
        .onChange(of: selectedDance?.wrappedValue) { syncSelectedItem(in: list) }
        .onChange(of: list.listItems.map(\.listDisplayItem)) { updateListDisplay(for: list) }
        #if os(iOS)
        .onKeyPress(.leftArrow) { stepExternalPresentation(by: -1, in: list) }
        .onKeyPress(.upArrow) { stepExternalPresentation(by: -1, in: list) }
        .onKeyPress(.rightArrow) { stepExternalPresentation(by: 1, in: list) }
        .onKeyPress(.downArrow) { stepExternalPresentation(by: 1, in: list) }
        #endif
        .task {
            syncSelectedItem(in: list)
            if presentationSession.destination == .externalDisplay ||
                presentationSession.destination == .window {
                selectedItemID = selectedItemID ?? list.listItems.first?.listDisplayItemID
            }
            updateListDisplay(for: list)
        }
        .sheet(
            isPresented: $showingPresentationConfiguration,
            onDismiss: launchPendingPresentation
        ) {
            ListPresentationConfigurationView(
                listName: list.name.decodingHTMLEntities,
                listKey: presentationKey,
                onStart: startPresentation
            )
        }
        #if os(iOS)
        .fullScreenCover(item: $presentingOnDeviceMode, onDismiss: {
            if presentationSession.destination == .thisDevice {
                presentationSession.stop()
                selectedDance?.wrappedValue = nil
                Task { @MainActor in
                    await Task.yield()
                    preferredCompactColumn?.wrappedValue = .content
                }
            }
        }) { mode in
            ListPresentationOnDeviceView(
                mode: mode,
                listName: list.name.decodingHTMLEntities,
                items: list.listItems.map(\.listDisplayItem),
                selectedItemID: $selectedItemID
            )
        }
        #endif
    }

    private var presentationKey: String { "public:\(listID)" }

    private func startPresentation(_ start: ListPresentationStart) {
        switch start.destination {
        case .thisDevice:
            #if os(iOS)
            pendingOnDeviceMode = start.mode
            selectedDance?.wrappedValue = nil
            preferredCompactColumn?.wrappedValue = .content
            #endif
        case .window:
            #if os(macOS)
            if let list {
                selectedItemID = selectedItemID ?? list.listItems.first?.listDisplayItemID
                updateListDisplay(for: list)
            }
            openWindow(id: ListPresentationWindow.id)
            #endif
        case .externalDisplay:
            if let list {
                selectedItemID = selectedItemID ?? list.listItems.first?.listDisplayItemID
                updateListDisplay(for: list)
            }
        }
    }

    private func launchPendingPresentation() {
        guard let pendingOnDeviceMode else { return }
        presentingOnDeviceMode = pendingOnDeviceMode
        self.pendingOnDeviceMode = nil
    }

    private func updateSelectedItem(in list: DanceList) {
        if presentationSession.destination == .thisDevice {
            updateListDisplay(for: list)
            return
        }
        guard let selectedDance, let selectedItemID else {
            updateListDisplay(for: list)
            return
        }
        selectedDance.wrappedValue = list.listItems
            .first { $0.listDisplayItemID == selectedItemID }?
            .danceSummary
        updateListDisplay(for: list)
    }

    #if os(iOS)
    private func stepExternalPresentation(
        by offset: Int,
        in list: DanceList
    ) -> KeyPress.Result {
        guard presentationSession.destination == .externalDisplay,
              let selectedItemID else {
            return .ignored
        }
        let snapshot = ListDisplaySnapshot(
            listName: list.name.decodingHTMLEntities,
            items: list.listItems.map(\.listDisplayItem),
            selectedItemID: selectedItemID
        )
        guard let adjacent = snapshot.adjacentItemID(offset: offset) else { return .handled }
        self.selectedItemID = adjacent
        updateSelectedItem(in: list)
        return .handled
    }
    #endif

    private func updateListDisplay(for list: DanceList) {
        guard selectedDance != nil else { return }
        presentationSession.followIfActive(listKey: presentationKey)
        ListDisplayState.shared.show(
            listName: list.name.decodingHTMLEntities,
            items: list.listItems.map(\.listDisplayItem),
            selectedItemID: selectedItemID,
            onSelect: { selectedItemID = $0 }
        )
    }

    private func syncSelectedItem(in list: DanceList) {
        guard let summary = selectedDance?.wrappedValue else { return }
        if list.listItems.first(where: { $0.listDisplayItemID == selectedItemID })?.danceSummary?.id == summary.id {
            updateListDisplay(for: list)
            return
        }
        let item = list.listItems.first { $0.danceSummary?.id == summary.id }
        let newID = item?.listDisplayItemID
        if selectedItemID != newID {
            selectedItemID = newID
        } else {
            updateListDisplay(for: list)
        }
    }

    private func load() async {
        if let saved, let detail = saved.detail {
            list = detail
            rawData = saved.detailData
            return
        }
        do {
            let data = try await StrathspeyClient.shared.listData(id: listID)
            rawData = data
            list = try JSONDecoder().decode(DanceList.self, from: data)
        } catch {
            Telemetry.shared.error("list.load.failed", error)
            errorMessage = error.localizedDescription
        }
    }

    /// Pull to refresh: re-fetches a saved list from the server and updates the local copy.
    private func refresh() async {
        guard let saved else { return }
        do {
            let data = try await StrathspeyClient.shared.listData(id: listID)
            let fresh = try JSONDecoder().decode(DanceList.self, from: data)
            saved.update(list: fresh, detailData: data)
            list = fresh
            rawData = data
            errorMessage = nil
            refreshError = nil
        } catch {
            Telemetry.shared.error("list.refresh.failed", error)
            refreshError = "Couldn't refresh: \(error.localizedDescription)"
        }
    }

    private func toggleSaved() {
        if let existingSave {
            modelContext.delete(existingSave)
        } else if let list, let rawData {
            modelContext.insert(SavedList(list: list, detailData: rawData, ownerName: ownerDisplayName(for: list)))
        }
    }
}

/// Keeps dance-navigation state out of the parent list view's copy initializer.
private struct PublicDanceDetailView: View {
    let summary: DanceSummary
    let siblings: [DanceSummary]
    @State private var page: DanceDetailView.Page?

    var body: some View {
        DanceDetailView(summary: summary, page: $page, siblings: siblings)
    }
}

extension DanceListItem {
    /// A database-lookup handle for any item that carries a dance (dance, extra or alternative).
    nonisolated var danceSummary: DanceSummary? {
        guard let dance else { return nil }
        // The API gives the bar count inside the type code, e.g. "S32".
        let bars = dance.type?.firstMatch(of: #/\d+/#).flatMap { Int($0.output) } ?? 0
        return DanceSummary(id: dance.id, name: dance.name, type: dance.type ?? "", bars: bars, shape: dance.set ?? "", devisor: "")
    }
}

struct ItemRow: View {
    let item: DanceListItem
    var showsChevron = false

    var body: some View {
        HStack {
            if let dance = item.danceSummary {
                content.danceTypeStripe(dance)
            } else {
                content
            }
            if showsChevron {
                Spacer()
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        switch item.kind {
        case .heading:
            Text(item.title).font(.headline)
        case .dance, .extra, .alternative:
            VStack(alignment: .leading, spacing: 2) {
                if let prefix = item.kind.prefix {
                    Label { Text("\(Text("\(prefix):").bold()) \(item.title)") } icon: { Image(systemName: item.kind.symbol) }
                        .font(.headline)
                } else {
                    Text(item.title).font(.headline)
                }
                if let detail = danceDetail { Text(detail).font(.subheadline).foregroundStyle(.secondary) }
                if let recording = item.recordings.first {
                    Label(recordingText(recording), systemImage: "music.note")
                        .font(.caption).foregroundStyle(.secondary)
                }
                if let notes = item.notes, !notes.isEmpty {
                    Text(notes.decodingHTMLEntities).font(.caption).foregroundStyle(.secondary)
                }
            }
        default:
            VStack(alignment: .leading, spacing: 2) {
                Label(item.title, systemImage: item.kind.symbol)
                Text(item.kind.label).font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private var danceDetail: String? {
        guard let dance = item.dance else { return nil }
        let parts = [dance.type, dance.set].compactMap { $0 }.filter { !$0.isEmpty }
        return parts.isEmpty ? nil : parts.joined(separator: " ")
    }

    private func recordingText(_ recording: Recording) -> String {
        [recording.name, recording.artist].compactMap { $0 }.joined(separator: " – ").decodingHTMLEntities
    }
}
