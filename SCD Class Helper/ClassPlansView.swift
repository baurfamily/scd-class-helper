import SwiftUI
import SwiftData

/// Where a list in My Lists comes from.
enum MyListSource: String, CaseIterable, Identifiable {
    case local = "Local"
    case bookmarked = "Bookmarked"
    case subscribed = "Subscribed"

    var id: String { rawValue }
}

/// A row in My Lists: either a list the user wrote or a saved public list.
enum MyListEntry: Hashable, Identifiable {
    case plan(ClassPlan)
    case saved(SavedList)
    case subscribed(SubscribedList)

    var id: PersistentIdentifier {
        switch self {
        case .plan(let plan): plan.persistentModelID
        case .saved(let saved): saved.persistentModelID
        case .subscribed(let list): list.persistentModelID
        }
    }

    var kind: ListKind {
        switch self {
        case .plan(let plan): plan.kind
        case .saved(let saved): ListKind(apiType: saved.type)
        case .subscribed(let list): list.kind
        }
    }

    var source: MyListSource {
        switch self {
        case .plan: .local
        case .saved: .bookmarked
        case .subscribed: .subscribed
        }
    }

    /// A stable key for remembering which list was open between launches.
    var restorationKey: String? {
        switch self {
        case .plan(let plan):
            // persistentModelID isn't stable across launches (temporary until saved), so key on creation time.
            "plan:\(plan.createdAt.timeIntervalSinceReferenceDate)"
        case .saved(let saved): "saved:\(saved.listID)"
        case .subscribed(let list): "subscribed:\(list.listID)"
        }
    }

    var sortDate: Date {
        switch self {
        case .plan(let plan): plan.date
        case .saved(let saved):
            saved.date.flatMap { try? Date($0, strategy: .iso8601.year().month().day()) } ?? saved.savedAt
        case .subscribed(let list): list.sortDate
        }
    }
}

struct ClassPlansView: View {
    @Environment(DatabaseUpdater.self) private var updater
    @Environment(\.modelContext) private var modelContext
    @Environment(\.openWindow) private var openWindow
    @Query(sort: \ClassPlan.date, order: .reverse) private var plans: [ClassPlan]
    @State private var showingNew = false
    @State private var newName = ""
    @State private var newDate = Date.now
    @State private var newKind: ListKind = .class
    @State private var filterKind: ListKind?
    @State private var filterSource: MyListSource?
    @State private var searchText = ""
    @Query(sort: \SavedList.savedAt, order: .reverse) private var savedLists: [SavedList]
    @Query private var subscriptions: [ListSubscription]
    @Query(filter: #Predicate<SubscribedList> { !$0.isDismissed }) private var subscribedLists: [SubscribedList]
    @State private var selection: MyListEntry?
    @State private var selectedDance: DanceSummary?
    @State private var preferredCompactColumn: NavigationSplitViewColumn = .content
    @State private var restoredDance: DanceSummary?
    @AppStorage("last.lists.entry") private var lastEntryKey = ""
    @AppStorage("last.lists.dance") private var lastDanceID = 0
    @AppStorage("last.tab") private var selectedTab = AppTab.lists.rawValue
    @AppStorage(UserRole.itemDetailsKey) private var showsItemDetails = true
    @State private var detailPage: DanceDetailView.Page?
    @State private var showingImporter = false
    @State private var importAfterNew = false
    @State private var exportDocument: ExportDocument?
    @State private var exportName = "List"
    #if os(iOS)
    @State private var showingSettings = false
    #endif

    /// The dances of the open list, in order, for stepping between them.
    private var orderedDances: [DanceSummary] {
        switch selection {
        case .plan(let plan): plan.sortedItems.compactMap { $0.danceSummary ?? (showsItemDetails ? $0.selectionSummary : nil) }
        case .saved(let saved): saved.detail?.listItems.compactMap(\.danceSummary) ?? []
        case .subscribed: []
        case nil: []
        }
    }

    /// Subscribed lists the user hasn't already saved, one per list.
    private var subscribedEntries: [MyListEntry] {
        var seen = Set(savedLists.map(\.listID))
        return subscribedLists.filter { seen.insert($0.listID).inserted }.map(MyListEntry.subscribed)
    }

    private var entries: [MyListEntry] {
        plans.map(MyListEntry.plan) + savedLists.map(MyListEntry.saved) + subscribedEntries
    }

    /// Lists dated today, so a list for tonight's class is never shown as past.
    private var todayEntries: [MyListEntry] {
        visibleEntries.filter { Calendar.current.isDateInToday($0.sortDate) }.sorted { $0.sortDate < $1.sortDate }
    }

    /// Soonest first.
    private var upcomingEntries: [MyListEntry] {
        let startOfToday = Calendar.current.startOfDay(for: .now)
        let start = Calendar.current.date(byAdding: .day, value: 1, to: startOfToday) ?? startOfToday
        return visibleEntries.filter {
            $0.sortDate.timeIntervalSince1970 >= start.timeIntervalSince1970
        }.sorted { $0.sortDate < $1.sortDate }
    }

    /// Most recent first.
    private var pastEntries: [MyListEntry] {
        let today = Calendar.current.startOfDay(for: .now)
        return visibleEntries.filter { $0.sortDate < today }.sorted { $0.sortDate > $1.sortDate }
    }

    private var visibleEntries: [MyListEntry] {
        let query = searchText.trimmingCharacters(in: .whitespaces)
        return entries.filter { entry in
            (filterKind == nil || entry.kind == filterKind)
                && (filterSource == nil || entry.source == filterSource)
                && (query.isEmpty || matches(entry, query))
        }
    }

    /// Matches the list's name, or the name of any dance in it (subscribed lists only have a name locally).
    private func matches(_ entry: MyListEntry, _ query: String) -> Bool {
        switch entry {
        case .plan(let plan):
            return plan.name.localizedStandardContains(query)
                || plan.itemList.contains { $0.kind.hasDance && $0.text.localizedStandardContains(query) }
        case .saved(let saved):
            return saved.name.decodingHTMLEntities.localizedStandardContains(query)
                || (saved.detail?.listItems.contains { $0.dance != nil && $0.title.localizedStandardContains(query) } ?? false)
        case .subscribed(let list):
            return list.name.decodingHTMLEntities.localizedStandardContains(query)
        }
    }

    var body: some View {
        NavigationSplitView(preferredCompactColumn: $preferredCompactColumn) {
            sidebar
                .wideListColumn(ideal: 330)
        } content: {
            Group {
            switch selection {
            case .plan(let plan):
                NavigationStack {
                    ClassPlanView(
                        plan: plan,
                        selectedDance: $selectedDance,
                        preferredCompactColumn: $preferredCompactColumn
                    )
                }
                .id(plan.persistentModelID)
            case .saved(let saved):
                NavigationStack {
                    DanceListDetailView(
                        listID: saved.listID,
                        title: saved.name,
                        saved: saved,
                        selectedDance: $selectedDance,
                        preferredCompactColumn: $preferredCompactColumn,
                        onDuplicate: { selection = .plan($0) }
                    )
                }
                .id(saved.persistentModelID)
            case .subscribed(let list):
                NavigationStack {
                    DanceListDetailView(
                        listID: list.listID,
                        title: list.name,
                        selectedDance: $selectedDance,
                        preferredCompactColumn: $preferredCompactColumn,
                        onDuplicate: { selection = .plan($0) }
                    )
                }
                .id(list.persistentModelID)
            case nil:
                ContentUnavailableView(.selectAList, systemImage: "list.bullet.clipboard")
            }
            }
            .wideListColumn(ideal: 330)
        } detail: {
            if let selectedDance {
                NavigationStack {
                    DanceDetailView(summary: selectedDance, page: $detailPage, siblings: orderedDances, onSelect: { self.selectedDance = $0 })
                }
            } else if !updater.isReady && !entries.isEmpty {
                DatabaseReadinessView()
            } else {
                ContentUnavailableView(.selectADance, systemImage: "figure.dance")
            }
        }
        .onChange(of: selection) {
            ListDisplayState.shared.clear()
            selectedDance = restoredDance
            restoredDance = nil
            lastEntryKey = selection?.restorationKey ?? ""
        }
        .onChange(of: selectedDance) {
            if selectedDance == nil { detailPage = nil }
            lastDanceID = selectedDance?.id ?? 0
        }
        .task { await restoreSelection() }
        .task(id: updater.isReady) {
            guard updater.isReady, selectedDance == nil, lastDanceID > 0 else { return }
            selectedDance = try? await DanceDatabase.shared.danceSummary(id: lastDanceID)
        }
        // Subscribed lists can arrive after the first pass; try again for the saved entry.
        .onChange(of: entries.count) {
            guard selection == nil, !lastEntryKey.isEmpty else { return }
            Task { await restoreSelection() }
        }
    }

    /// Reopens the last list (and dance) the user had showing, else the list with the next upcoming date, preferring today's.
    private func restoreSelection() async {
        guard selection == nil else { return }
        if !lastEntryKey.isEmpty, let entry = entries.first(where: { $0.restorationKey == lastEntryKey }) {
            if lastDanceID > 0 {
                restoredDance = try? await DanceDatabase.shared.danceSummary(id: lastDanceID)
            } else if lastDanceID < 0, case .plan(let plan) = entry {
                restoredDance = plan.itemList.first { $0.itemKey == lastDanceID }?.selectionSummary
            }
            selection = entry
        } else if let entry = todayEntries.first ?? upcomingEntries.first {
            selection = entry
        }
    }

    @ViewBuilder
    private func entrySection(_ title: String, entries: [MyListEntry]) -> some View {
        if !entries.isEmpty {
            Section(title) {
                ForEach(entries) { entry in
                    NavigationLink(value: entry) {
                        row(for: entry)
                    }
                    .contextMenu {
                        switch entry {
                        case .plan(let plan):
                            Button(.saveToFile, systemImage: "square.and.arrow.down") {
                                exportName = plan.name
                                exportDocument = ExportDocument(file: DataTransfer.makeFile(classes: [plan]))
                            }
                        case .saved(let saved):
                            Button("Duplicate as My List", systemImage: "doc.on.doc") {
                                guard let detail = saved.detail else { return }
                                let plan = ClassPlan(copying: detail)
                                modelContext.insert(plan)
                                selection = .plan(plan)
                            }
                        case .subscribed(let list):
                            Button(.removeFromMyLists, systemImage: "minus.circle", role: .destructive) {
                                list.isDismissed = true
                            }
                        }
                    }
                }
                .onDelete { offsets in
                    for index in offsets {
                        switch entries[index] {
                        case .plan(let plan):
                            ListPresentationConfigurationStore.shared.removeConfiguration(
                                for: plan.presentationKey
                            )
                            modelContext.delete(plan)
                        case .saved(let saved): modelContext.delete(saved)
                        case .subscribed(let list): list.isDismissed = true
                        }
                    }
                }
            }
        }
    }

    private func row(for entry: MyListEntry) -> some View {
        HStack(spacing: 10) {
            Image(systemName: entry.kind.symbol)
                .foregroundStyle(.secondary)
                .frame(width: 24)
                .accessibilityLabel(entry.kind.label)
            VStack(alignment: .leading, spacing: 2) {
                switch entry {
                case .plan(let plan):
                    Text(plan.name).font(.headline)
                    Text("\(plan.kind.label) · \(plan.date.formatted(date: .abbreviated, time: .omitted)) · \(plan.itemList.count) items")
                        .font(.subheadline).foregroundStyle(.secondary)
                case .saved(let saved):
                    Text(saved.name.decodingHTMLEntities).font(.headline)
                    Text(([entry.kind.label, saved.date, "\(saved.itemCount) items", displayOwner(for: saved)] as [String?])
                        .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.subheadline).foregroundStyle(.secondary)
                case .subscribed(let list):
                    Text(list.name.decodingHTMLEntities).font(.headline)
                    Text(list.subtitle).font(.subheadline).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
            if case .saved = entry {
                Image(systemName: "bookmark.fill")
                    .foregroundStyle(.tint)
                    .accessibilityLabel(.savedPublicList)
            } else if case .subscribed = entry {
                BookmarkBadge(isSaved: false)
            }
        }
    }

    private func displayOwner(for saved: SavedList) -> String {
        if !saved.ownerName.isEmpty { return saved.ownerName }
        return subscriptions.first {
            $0.owner.caseInsensitiveCompare(saved.owner) == .orderedSame
        }?.displayName ?? saved.owner
    }

    private var sidebar: some View {
        List(selection: $selection) {
            entrySection("Today", entries: todayEntries)
            entrySection("Upcoming", entries: upcomingEntries)
            entrySection("Past", entries: pastEntries)
        }
        .navigationTitle("My Lists")
        .trackScreen("My Lists")
        .searchable(text: $searchText, prompt: "List or dance name")
        .toolbar {
            #if os(iOS)
            ToolbarItem(placement: .topBarLeading) {
                Button(.settings, systemImage: "gearshape") { showingSettings = true }
            }
            #endif
            ToolbarItem {
                FilterMenu(isActive: filterKind != nil || filterSource != nil) {
                    FilterSubmenu(title: "Type", selection: $filterKind, valueLabel: { $0.label }) {
                        ForEach(ListKind.allCases) { Text($0.label).tag(Optional($0)) }
                    }
                    FilterSubmenu(title: "Source", selection: $filterSource, valueLabel: { $0.rawValue }) {
                        ForEach(MyListSource.allCases) { Text($0.rawValue).tag(Optional($0)) }
                    }
                }
            }
            ToolbarItem {
                Button("New List", systemImage: "plus") {
                    newName = ""
                    newDate = .now
                    newKind = .class
                    showingNew = true
                }
            }
        }
        .overlay {
            if !entries.isEmpty && visibleEntries.isEmpty {
                if searchText.isEmpty {
                    ContentUnavailableView(.noLists(filterKind?.label ?? ""), systemImage: "line.3.horizontal.decrease.circle")
                } else {
                    ContentUnavailableView.search(text: searchText)
                }
            }
            if entries.isEmpty {
                if updater.isReady {
                    ContentUnavailableView {
                        Label(LocalizedStringResource("No Lists Yet"), systemImage: "list.bullet.clipboard")
                    } description: {
                        Text(LocalizedStringResource("Create a list for a class or event, or find one published by someone else."))
                    } actions: {
                        VStack(spacing: 10) {
                            Button(LocalizedStringResource("Create a List"), systemImage: "plus", action: beginNewList)
                                .buttonStyle(.borderedProminent)
                            Button(LocalizedStringResource("Find a Public List"), systemImage: "magnifyingglass", action: openPublicLists)
                                .buttonStyle(.bordered)
                        }
                    }
                } else {
                    DatabaseReadinessView()
                }
            }

        }
        .importDataFile(isPresented: $showingImporter)
        .exportDataFile(document: $exportDocument, filename: exportName)
        #if os(iOS)
        .sheet(isPresented: $showingSettings) {
            DatabaseSettingsView(onDone: { showingSettings = false })
        }
        #endif
        .sheet(isPresented: $showingNew, onDismiss: {
            // Present the file picker only once the sheet is gone.
            if importAfterNew {
                importAfterNew = false
                showingImporter = true
            }
        }) {
            NavigationStack {
                Form {
                    TextField("Name", text: $newName)
                    Picker(.typeLabel, selection: $newKind) {
                        ForEach(ListKind.allCases) { Text($0.label).tag($0) }
                    }
                    DatePicker("Date", selection: $newDate, displayedComponents: .date)
                    Section {
                        Button("Import from File…", systemImage: "square.and.arrow.down") {
                            importAfterNew = true
                            showingNew = false
                        }
                    } footer: {
                        Text(.importPrompt)
                    }
                }
                .navigationTitle("New List")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { showingNew = false }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Create") {
                            let name = newName.trimmingCharacters(in: .whitespaces)
                            modelContext.insert(ClassPlan(name: name.isEmpty ? newKind.label : name, date: newDate, kind: newKind))
                            if let filterKind, filterKind != newKind { self.filterKind = nil }
                            showingNew = false
                        }
                    }
                }
            }
            .presentationDetents([.medium])
        }
    }

    private func beginNewList() {
        newName = ""
        newDate = .now
        newKind = .class
        showingNew = true
    }

    private func openPublicLists() {
        #if os(macOS)
        openWindow(id: AppTab.publicLists.rawValue)
        #else
        selectedTab = AppTab.publicLists.rawValue
        #endif
    }
}

struct ClassPlanView: View {
    @Bindable var plan: ClassPlan
    @Binding var selectedDance: DanceSummary?
    var preferredCompactColumn: Binding<NavigationSplitViewColumn>?
    @Environment(\.modelContext) private var modelContext
    @State private var pickerKind: ClassPlanItem.Kind?
    @State private var editingDetails = false
    @State private var exportDocument: ExportDocument?
    @State private var showingShare = false
    @State private var showingPresentationConfiguration = false
    @State private var presentingOnDeviceMode: PresentationMode?
    @State private var pendingOnDeviceMode: PresentationMode?
    @State private var presentationSession = ListPresentationSession.shared
    @Environment(\.openWindow) private var openWindow
    private var showsForm: Bool { editingDetails }
    @State private var textEntry: ClassPlanItem.Kind?
    @State private var enteredText = ""
    @State private var selectedItemID: String?
    @AppStorage(UserRole.itemDetailsKey) private var showsItemDetails = true
    private var planDances: [DanceSummary] { plan.sortedItems.compactMap(\.danceSummary) }

    var body: some View {
        List(selection: $selectedItemID) {
            Section {
                if showsForm {
                    TextField("Name", text: $plan.name)
                    Picker(.typeLabel, selection: $plan.kind) {
                        ForEach(ListKind.allCases) { Text($0.label).tag($0) }
                    }
                    DatePicker("Date", selection: $plan.date, displayedComponents: .date)
                    TextField("Notes", text: $plan.notes, axis: .vertical)
                } else {
                    ListHeader(
                        subtitle: "\(plan.kind.label) · \(plan.date.formatted(date: .abbreviated, time: .omitted))",
                        notes: plan.notes
                    )
                }
            }
            Section {
                ForEach(plan.sortedItems) { item in
                    ItemView(item: item)
                        .tag(item.listDisplayItemID)
                        .swipeActions(edge: .leading, allowsFullSwipe: false) {
                            Menu("Change Type", systemImage: "arrow.left.arrow.right") {
                                ForEach(item.availableKinds) { kind in
                                    Button(kind.label, systemImage: kind.symbol) { item.kind = kind }
                                        .accessibilityIdentifier("change-list-item-type.\(kind.rawValue)")
                                }
                            }
                            .accessibilityIdentifier("change-list-item-type")
                        }
                }
                .onMove { plan.move(from: $0, to: $1) }
                .onDelete { plan.delete(at: $0, in: modelContext) }
            } header: {
                Text("Dances")
            }
            if !showsForm {
                SummariesSection(
                    listName: plan.name,
                    items: plan.sortedItems.enumerated().map { $1.summaryItem(id: $0) },
                    onPresent: displayItems.isEmpty ? nil : {
                        showingPresentationConfiguration = true
                    },
                    presentationIsActive: presentationSession.isActive(for: plan.presentationKey)
                )
            }
        }
        #if os(iOS)
        .environment(\.editMode, .constant(editingDetails ? .active : .inactive))
        #endif
        .navigationTitle(plan.name)
        .trackScreen("Class Plan")
        .toolbar {
            ToolbarItem {
                Button(.share, systemImage: "square.and.arrow.up") { showingShare = true }
                    .help(.shareList)
            }
            ToolbarItem {
                Button(.saveToFile, systemImage: "square.and.arrow.down") {
                    exportDocument = ExportDocument(file: DataTransfer.makeFile(classes: [plan]))
                }
                .help(.saveThisListAsAFile)
            }
            ToolbarItem {
                Button("Add to Calendar", systemImage: "calendar.badge.plus") {
                    CalendarEventPresenter.present(
                        title: plan.name,
                        date: plan.date,
                        description: ListShare(plan: plan).body(includingNonDance: true)
                    )
                }
                .help(.addCalendarEvent)
            }
            ToolbarItem {
                Button(editingDetails ? "Done" : "Edit") { editingDetails.toggle() }
            }
            ToolbarItem {
                Menu("Add", systemImage: "plus") {
                    ForEach(ClassPlanItem.Kind.addMenu) { kind in
                        Button(kind.label, systemImage: kind.symbol) {
                            if kind.hasDance { pickerKind = kind } else { textEntry = kind }
                        }
                    }
                }
            }
        }
        .exportDataFile(document: $exportDocument, filename: plan.name)
        .sheet(isPresented: $showingShare) { ShareListSheet(share: ListShare(plan: plan)) }
        .sheet(
            isPresented: $showingPresentationConfiguration,
            onDismiss: launchPendingPresentation
        ) {
            ListPresentationConfigurationView(
                listName: plan.name,
                listKey: plan.presentationKey,
                onStart: startPresentation
            )
        }
        #if os(iOS)
        .fullScreenCover(item: $presentingOnDeviceMode, onDismiss: {
            if presentationSession.destination == .thisDevice {
                presentationSession.stop()
                selectedDance = nil
                Task { @MainActor in
                    await Task.yield()
                    preferredCompactColumn?.wrappedValue = .content
                }
            }
        }) { mode in
            ListPresentationOnDeviceView(
                mode: mode,
                listName: plan.name,
                items: displayItems,
                selectedItemID: $selectedItemID
            )
        }
        #endif
        .task {
            plan.ensurePresentationKey()
            plan.itemList.forEach { $0.ensureItemKey() }
            if presentationSession.destination == .externalDisplay ||
                presentationSession.destination == .window {
                selectedItemID = selectedItemID ?? displayItems.first?.id
            }
            syncSelectedItem()
        }
        .onChange(of: selectedItemID) { updateSelectedItem() }
        .onChange(of: selectedDance) { syncSelectedItem() }
        .onChange(of: displayItems) { updateListDisplay() }
        #if os(iOS)
        .onKeyPress(.leftArrow) { stepExternalPresentation(by: -1) }
        .onKeyPress(.upArrow) { stepExternalPresentation(by: -1) }
        .onKeyPress(.rightArrow) { stepExternalPresentation(by: 1) }
        .onKeyPress(.downArrow) { stepExternalPresentation(by: 1) }
        #endif
        .sheet(item: $pickerKind) { kind in
            DancePickerView { plan.append(ClassPlanItem(dance: $0, kind: kind)) }
        }
        .alert(.newItemPrompt(textEntry?.label ?? "Item"), isPresented: Binding(
            get: { textEntry != nil },
            set: { if !$0 { textEntry = nil } }
        )) {
            TextField(.textLabel, text: $enteredText)
            Button("Add") {
                if let kind = textEntry, !enteredText.isEmpty {
                    plan.append(ClassPlanItem(kind: kind, text: enteredText))
                }
                enteredText = ""
                textEntry = nil
            }
            Button("Cancel", role: .cancel) { enteredText = ""; textEntry = nil }
        }
    }

    private var displayItems: [ListDisplayItem] {
        plan.sortedItems.map(\.listDisplayItem)
    }

    private func startPresentation(_ start: ListPresentationStart) {
        switch start.destination {
        case .thisDevice:
            #if os(iOS)
            pendingOnDeviceMode = start.mode
            selectedDance = nil
            preferredCompactColumn?.wrappedValue = .content
            #endif
        case .window:
            #if os(macOS)
            selectedItemID = selectedItemID ?? displayItems.first?.id
            updateListDisplay()
            openWindow(id: ListPresentationWindow.id)
            #endif
        case .externalDisplay:
            selectedItemID = selectedItemID ?? displayItems.first?.id
            updateListDisplay()
        }
    }

    private func launchPendingPresentation() {
        guard let pendingOnDeviceMode else { return }
        presentingOnDeviceMode = pendingOnDeviceMode
        self.pendingOnDeviceMode = nil
    }

    private func updateSelectedItem() {
        if presentationSession.destination == .thisDevice {
            updateListDisplay()
            return
        }
        guard let selectedItemID,
              let item = plan.sortedItems.first(where: { $0.listDisplayItemID == selectedItemID }) else {
            selectedDance = nil
            updateListDisplay()
            return
        }
        if let dance = item.danceSummary {
            selectedDance = dance
        } else if showsItemDetails, let summary = item.selectionSummary {
            selectedDance = summary
        } else {
            selectedDance = nil
        }
        updateListDisplay()
    }

    private func updateListDisplay() {
        presentationSession.followIfActive(listKey: plan.presentationKey)
        ListDisplayState.shared.show(
            listName: plan.name,
            items: displayItems,
            selectedItemID: selectedItemID,
            onSelect: { selectedItemID = $0 }
        )
    }

    #if os(iOS)
    private func stepExternalPresentation(by offset: Int) -> KeyPress.Result {
        guard presentationSession.destination == .externalDisplay,
              let selectedItemID else {
            return .ignored
        }
        let snapshot = ListDisplaySnapshot(
            listName: plan.name,
            items: displayItems,
            selectedItemID: selectedItemID
        )
        guard let adjacent = snapshot.adjacentItemID(offset: offset) else { return .handled }
        self.selectedItemID = adjacent
        updateSelectedItem()
        return .handled
    }
    #endif

    private func syncSelectedItem() {
        guard let selectedDance else { return }
        let selectedItem = plan.sortedItems.first { $0.listDisplayItemID == selectedItemID }
        if selectedItem?.danceSummary?.id == selectedDance.id || selectedItem?.selectionSummary?.id == selectedDance.id {
            updateListDisplay()
            return
        }
        let item = plan.sortedItems.first {
            $0.danceSummary?.id == selectedDance.id || $0.selectionSummary?.id == selectedDance.id
        }
        let newID = item?.listDisplayItemID
        if selectedItemID != newID {
            selectedItemID = newID
        } else {
            updateListDisplay()
        }
    }
}

/// Which books cover a set of dances, for either a personal or a saved list.
struct BooksNeededDetail: View {
    let dances: [DanceSummary]
    @Environment(DatabaseUpdater.self) private var updater

    @Query(sort: \BookCollection.createdAt) private var collections: [BookCollection]
    @State private var useAllBooks = false
    @State private var needed: BooksNeeded?

    private var active: BookCollection? { collections.first(where: \.isActive) }

    var body: some View {
        Group {
            if updater.isReady {
                List { content }
            } else {
                DatabaseReadinessView()
            }
        }
            .navigationTitle("Books Needed")
            .trackScreen("Books Needed")
            .task(id: NeededKey(danceIDs: dances.map(\.id), allowed: useAllBooks ? nil : active?.publicationIDs, isDatabaseReady: updater.isReady)) {
                guard updater.isReady else { return }
                let allowed = useAllBooks ? nil : active?.publicationIDs
                needed = try? await DanceDatabase.shared.booksNeeded(for: dances, allowedBooks: allowed)
            }
    }

    struct NeededKey: Hashable {
        let danceIDs: [Int]
        let allowed: Set<Int>?
        let isDatabaseReady: Bool
    }

    @ViewBuilder
    var content: some View {
        if !dances.isEmpty {
            Section {
                Picker("Books From", selection: $useAllBooks) {
                    Text(active.map { LocalizedStringResource.collectionPrefix($0.name) } ?? "My Collection").tag(false)
                    Text("All Books").tag(true)
                }
            }
            Section {
                if let needed {
                    ForEach(needed.books) { book in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(book.name).font(.headline)
                            ForEach(book.entries) { entry in
                                Text(entryText(entry)).font(.subheadline).foregroundStyle(.secondary)
                            }
                        }
                    }
                    if needed.books.isEmpty {
                        Text("None of these dances are in the selected books.").foregroundStyle(.secondary)
                    }
                }
            } header: {
                Text("Books Needed")
            }
            if let needed, !needed.missing.isEmpty {
                Section(useAllBooks ? "Not in Any Book" : "Not in My Collection") {
                    ForEach(needed.missing) { missing in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(missing.danceName)
                            if !missing.otherBooks.isEmpty {
                                Text("In: " + missing.otherBooks.prefix(4).joined(separator: ", ") + (missing.otherBooks.count > 4 ? ", …" : ""))
                                    .font(.subheadline).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
        }
    }

    func entryText(_ entry: BooksNeeded.Entry) -> String {
        let location = [entry.number > 0 ? "No. \(entry.number)" : "", entry.page > 0 ? "p. \(entry.page)" : ""]
            .filter { !$0.isEmpty }
            .joined(separator: ", ")
        return location.isEmpty ? entry.danceName : "\(entry.danceName) · \(location)"
    }
}

/// Subtitle and notes shown under the navigation title.
struct ListHeader: View {
    let subtitle: String
    let notes: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(subtitle).font(.subheadline).foregroundStyle(.secondary)
            if !notes.isEmpty { Text(notes.decodingHTMLEntities) }
        }
    }
}

private struct ItemView: View {
    let item: ClassPlanItem
    @Environment(DatabaseUpdater.self) private var updater
    @AppStorage(UserRole.itemDetailsKey) private var showsItemDetails = true

    var body: some View {
        switch item.kind {
        case .heading:
            openable { Text(item.text).font(.headline) }
        case .note:
            openable { Text(item.text).foregroundStyle(.secondary).italic() }
        case .step, .formation, .programme:
            openable { Label(item.text, systemImage: item.kind.symbol) }

        case .dance, .extra, .alternative:
            if let summary = item.danceSummary {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        if item.kind == .dance {
                            Text(summary.displayName).font(.headline)
                        } else {
                            Label { Text("\(Text("\(item.kind == .extra ? "Extra" : "Alternative"):").bold()) \(summary.displayName)") } icon: { Image(systemName: item.kind.symbol) }
                                .font(.headline)
                        }

                        Text(summary.formatCode)
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                    .danceTypeStripe(summary)
                    Spacer()
                    Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                }
                .task(id: ItemLoadKey(id: summary.id, isDatabaseReady: updater.isReady)) {
                    guard updater.isReady else { return }
                    await fillMissingDetails(of: summary)
                }
            }
        }
    }

    private struct ItemLoadKey: Hashable {
        let id: Int
        let isDatabaseReady: Bool
    }

    /// A non-dance row; selecting it opens its own page, which steps like a dance.
    @ViewBuilder
    private func openable<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        if showsItemDetails, item.selectionSummary != nil {
            HStack {
                content()
                Spacer()
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
            }
        } else {
            content()
        }
    }

    /// Lists copied from the server can lack the bar count and set shape; fill them in from the database.
    private func fillMissingDetails(of summary: DanceSummary) async {
        guard summary.bars == 0 || summary.shape.isEmpty || summary.devisor.isEmpty || summary.couples == 0,
              let full = try? await DanceDatabase.shared.danceSummary(id: summary.id) else { return }
        if item.danceBars == 0 { item.danceBars = full.bars }
        if item.danceShape.isEmpty { item.danceShape = full.shape }
        if item.danceDevisor.isEmpty { item.danceDevisor = full.devisor }
        if item.danceCouples == 0 { item.danceCouples = full.couples }
    }
}

private extension ClassPlanItem {
    var availableKinds: [Kind] {
        if kind.hasDance { return [.dance, .extra, .alternative].filter { $0 != kind } }
        return Kind.addMenu.filter { !$0.hasDance && $0 != kind }
    }
}

/// Search the dance database and pick dances; stays open so several can be added.
struct DancePickerView: View {
    let onPick: (DanceSummary) -> Void

    @Environment(DatabaseUpdater.self) private var updater
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var results: [DanceSummary] = []
    @State private var added: Set<Int> = []

    var body: some View {
        NavigationStack {
            Group {
                if updater.isReady {
                    List(results) { dance in
                        Button {
                            onPick(dance)
                            added.insert(dance.id)
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(dance.displayName).foregroundStyle(.primary)
                                    Text([dance.type, dance.bars > 0 ? "\(dance.bars) bars" : "", dance.devisor].filter { !$0.isEmpty }.joined(separator: " · "))
                                        .font(.subheadline).foregroundStyle(.secondary)
                                }
                                .danceTypeStripe(dance)
                                Spacer()
                                if added.contains(dance.id) { Image(systemName: "checkmark.circle.fill").foregroundStyle(.green) }
                            }
                        }
                    }
                    .searchable(text: $text, prompt: "Dance name")
                } else {
                    DatabaseReadinessView()
                }
            }
            .navigationTitle("Add Dance")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .task(id: PickerLoadKey(text: text, isDatabaseReady: updater.isReady)) {
                guard updater.isReady else { return }
                try? await Task.sleep(for: .milliseconds(250))
                guard !Task.isCancelled else { return }
                results = (try? await DanceDatabase.shared.search(text: text)) ?? []
            }
        }
    }

    private struct PickerLoadKey: Hashable {
        let text: String
        let isDatabaseReady: Bool
    }
}
