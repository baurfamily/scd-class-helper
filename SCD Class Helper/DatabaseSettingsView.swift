import SwiftUI
import UniformTypeIdentifiers
#if os(iOS)
import PhotosUI
#endif

struct DatabaseSettingsView: View {
    /// Set when shown in a sheet; adds a Done button to each tab.
    var onDone: (() -> Void)?
    @Environment(DatabaseUpdater.self) private var updater
    @AppStorage(DanceDetailSection.orderKey) private var sectionOrder = DanceDetailSection.defaultOrderStorage
    @AppStorage(DanceDetailSection.visibilityKey) private var visibleSectionStorage = DanceDetailSection.defaultVisibleStorage
    @AppStorage(DanceCribPreferences.orderKey) private var cribOrder = ""
    @AppStorage(DanceCribPreferences.excludedKey) private var excludedCribSources = ""
    @AppStorage(DanceDiagramPreferences.orderKey) private var diagramOrder = ""
    @AppStorage(DanceDiagramPreferences.excludedKey) private var excludedDiagramSources = ""
    @State private var cribSources: [DanceCribSource] = []
    @State private var diagramSources: [DanceDiagramSource] = []
    @State private var showingRolePrompt = false
    @State private var overviewPreferences = OverviewPresentationPreferences.shared
    @State private var showingOverviewImageImporter = false
    @State private var overviewAppearanceError: OverviewAppearanceIssue?
    #if os(iOS)
    @State private var overviewPhotoSelection: PhotosPickerItem?
    #endif
    @AppStorage(BookTracking.key) private var trackBooks = true
    @AppStorage(AnalyticsConsent.key) private var analyticsConsent = AnalyticsConsent.unanswered.rawValue
    @AppStorage(UserRole.itemDetailsKey) private var showsItemDetails = true
    @AppStorage(UserRole.listPresentationKey) private var showsListPresentation = true
    #if DEBUG
    @AppStorage(Onboarding.resetOnNextLaunchKey) private var resetOnNextLaunch = false
    #endif

    private var orderedSections: [DanceDetailSection] {
        DanceDetailSection.ordered(from: sectionOrder)
    }

    private var visibleSections: Set<DanceDetailSection> {
        DanceDetailSection.visible(from: visibleSectionStorage)
    }

    private var summaryParts: [DanceDetailSection] { orderedSections.filter(\.isSummaryPart) }
    private var detailParts: [DanceDetailSection] { orderedSections.filter { !$0.isSummaryPart } }

    /// Toggles that reorder within their own group; the two groups never mix on the dance page.
    private func sectionToggles(_ sections: [DanceDetailSection]) -> some View {
        ForEach(sections) { section in
            Toggle(section.title, isOn: Binding(
                get: { visibleSections.contains(section) },
                set: { isVisible in
                    var visible = visibleSections
                    if isVisible {
                        visible.insert(section)
                    } else {
                        visible.remove(section)
                    }
                    visibleSectionStorage = DanceDetailSection.storageValue(
                        for: DanceDetailSection.allCases.filter { visible.contains($0) }
                    )
                }
            ))
            .accessibilityIdentifier("danceDetailSection.\(section.rawValue)")
        }
        .onMove { source, destination in
            var reordered = sections
            reordered.move(fromOffsets: source, toOffset: destination)
            let isSummary = sections.first?.isSummaryPart ?? true
            sectionOrder = DanceDetailSection.storageValue(for: isSummary ? reordered + detailParts : summaryParts + reordered)
        }
    }

    private var orderedCribSources: [DanceCribSource] {
        DanceCribPreferences.orderedSources(cribSources, from: cribOrder)
    }

    private var orderedDiagramSources: [DanceDiagramSource] {
        DanceDiagramPreferences.orderedSources(diagramSources, from: diagramOrder)
    }

    private var excludedCribSourceIDs: Set<Int> {
        DanceCribPreferences.excludedSourceIDs(from: excludedCribSources)
    }

    private var excludedDiagramSourceIDs: Set<Int> {
        DanceDiagramPreferences.excludedSourceIDs(from: excludedDiagramSources)
    }

    var body: some View {
        TabView {
            Tab(.display, systemImage: "slider.horizontal.3") { displayTab }
            Tab("Database", systemImage: "externaldrive") { databasePage }
            Tab(.about, systemImage: "info.circle") { aboutTab }
        }
        .sheet(isPresented: $showingRolePrompt) {
            UserRolePrompt(onCancel: { showingRolePrompt = false }) { role in
                resetPreferences()
                role.apply()
                showingRolePrompt = false
            }
        }
        .fileImporter(
            isPresented: $showingOverviewImageImporter,
            allowedContentTypes: [.image]
        ) { result in
            switch result {
            case .success(let url):
                do {
                    try overviewPreferences.importBackgroundImage(from: url)
                    overviewAppearanceError = nil
                } catch {
                    overviewAppearanceError = .invalidImage
                }
            case .failure:
                overviewAppearanceError = .invalidImage
            }
        }
        #if os(iOS)
        .onChange(of: overviewPhotoSelection) {
            guard let overviewPhotoSelection else { return }
            Task { @MainActor in
                do {
                    guard let data = try await overviewPhotoSelection.loadTransferable(type: Data.self) else {
                        overviewAppearanceError = .invalidImage
                        return
                    }
                    try overviewPreferences.importBackgroundImage(data: data)
                    overviewAppearanceError = nil
                } catch {
                    overviewAppearanceError = .invalidImage
                }
            }
        }
        #endif
        .task {
            let sources = (try? await DanceDatabase.shared.cribSources()) ?? []
            cribSources = sources
            let normalizedOrder = DanceCribPreferences.orderedSources(sources, from: cribOrder).map(\.id)
            let storage = DanceCribPreferences.storageValue(for: normalizedOrder)
            if cribOrder != storage { cribOrder = storage }

            let diagrams = (try? await DanceDatabase.shared.diagramSources()) ?? []
            diagramSources = diagrams
            let normalizedDiagramOrder = DanceDiagramPreferences.orderedSources(diagrams, from: diagramOrder).map(\.id)
            let diagramStorage = DanceDiagramPreferences.storageValue(for: normalizedDiagramOrder)
            if diagramOrder != diagramStorage { diagramOrder = diagramStorage }
        }
    }

    private var aboutTab: some View {
        NavigationStack {
            List {
                Section {
                    Text(.helpAppOverview)
                    NavigationLink {
                        AppIntroductionView()
                    } label: {
                        Label(.howToTitle, systemImage: "questionmark.circle")
                    }
                    if let appVersion {
                        LabeledContent(.version, value: appVersion)
                    }
                }
                Section {
                    Toggle(.usageDataTitle, isOn: Binding(
                        get: { analyticsConsent == AnalyticsConsent.granted.rawValue },
                        set: {
                            analyticsConsent = ($0 ? AnalyticsConsent.granted : .denied).rawValue
                            AnalyticsConsent.startIfGranted()
                        }
                    ))
                } header: {
                    Text(.privacy)
                } footer: {
                    Text(.telemetryUsageInfo)
                }
                Section(.attribution) {
                    attributionText
                    openSourceText
                    aiAttributionText
                    feedbackText
                }
            }
            .navigationTitle(.about)
            .trackScreen("Settings About")
            .settingsDoneButton(onDone)
        }
    }

    private var displayTab: some View {
        NavigationStack {
            List {
                Section {
                    Button(.resetDefaults, systemImage: "arrow.counterclockwise") {
                        showingRolePrompt = true
                    }
                } footer: {
                    Text(.resetRoleText)
                }
                Section {
                    NavigationLink("Info", destination: infoPage)
                    NavigationLink {
                        summaryPage
                    } label: {
                        Text(LocalizedStringResource("Dance Summary"))
                    }
                    NavigationLink("Other", destination: otherPage)
                    NavigationLink("Cribs", destination: cribsPage)
                    NavigationLink("Diagrams", destination: diagramsPage)
                }
                Section {
                    Toggle(LocalizedStringResource("Show List Presentation"), isOn: $showsListPresentation)
                        .accessibilityIdentifier("showsListPresentation")
                    NavigationLink {
                        overviewPresentationPage
                    } label: {
                        Label(
                            LocalizedStringResource("Presentation Appearance"),
                            systemImage: "paintpalette"
                        )
                    }
                } header: {
                    Text(LocalizedStringResource("List Summaries"))
                } footer: {
                    Text(LocalizedStringResource("Shows the presentation action in My Lists."))
                }
            }
            .navigationTitle(.display)
            .trackScreen("Settings Display")
            .settingsDoneButton(onDone)
        }
    }

    private var appVersion: String? {
        let info = Bundle.main.infoDictionary
        guard let version = info?["CFBundleShortVersionString"] as? String else { return nil }
        guard let build = info?["CFBundleVersion"] as? String else { return version }
        return "\(version) (\(build))"
    }

    private var overviewPresentationPage: some View {
        List {
            Section {
                Picker(
                    LocalizedStringResource("Default Presentation"),
                    selection: Binding(
                        get: { overviewPreferences.mode },
                        set: { overviewPreferences.setMode($0) }
                    )
                ) {
                    ForEach(PresentationMode.allCases) { mode in
                        Text(mode.label).tag(mode)
                    }
                }
            } header: {
                Text(LocalizedStringResource("Default Layout"))
            }

            Section {
                Picker(
                    LocalizedStringResource("Row Size"),
                    selection: Binding(
                        get: { overviewPreferences.rowSize },
                        set: { overviewPreferences.setRowSize($0) }
                    )
                ) {
                    ForEach(OverviewRowSize.allCases) { size in
                        Text(size.label).tag(size)
                    }
                }
            } header: {
                Text(LocalizedStringResource("List Density"))
            } footer: {
                Text(LocalizedStringResource("Standard targets about four or five similarly sized items. The screen adjusts the exact count for readability."))
            }

            Section {
                ColorPicker(
                    LocalizedStringResource("Background Color"),
                    selection: Binding(
                        get: { overviewPreferences.backgroundColor.color },
                        set: { overviewPreferences.setBackgroundColor($0) }
                    ),
                    supportsOpacity: false
                )
                ColorPicker(
                    LocalizedStringResource("Font Color"),
                    selection: Binding(
                        get: { overviewPreferences.fontColor.color },
                        set: { overviewPreferences.setFontColor($0) }
                    ),
                    supportsOpacity: false
                )
                ColorPicker(
                    LocalizedStringResource("Tile Color"),
                    selection: Binding(
                        get: { overviewPreferences.tileColor.color },
                        set: { overviewPreferences.setTileColor($0) }
                    ),
                    supportsOpacity: false
                )
                if let overviewAppearanceError {
                    Text(overviewAppearanceError.message)
                        .font(.footnote)
                        .foregroundStyle(.red)
                }
            } header: {
                Text(LocalizedStringResource("Colors"))
            }

            Section {
                if let imageURL = overviewPreferences.backgroundImageURL {
                    AsyncImage(url: imageURL) { phase in
                        if let image = phase.image {
                            image
                                .resizable()
                                .scaledToFill()
                        } else if phase.error != nil {
                            ContentUnavailableView(
                                LocalizedStringResource("Image Unavailable"),
                                systemImage: "photo"
                            )
                        } else {
                            ProgressView()
                        }
                    }
                    .id(overviewPreferences.backgroundImageRevision)
                    .frame(height: 150)
                    .clipped()
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                #if os(iOS)
                PhotosPicker(
                    selection: $overviewPhotoSelection,
                    matching: .images,
                    photoLibrary: .shared()
                ) {
                    Label(
                        LocalizedStringResource("Choose Background Image"),
                        systemImage: "photo.badge.plus"
                    )
                }
                #else
                Button(LocalizedStringResource("Choose Background Image"), systemImage: "photo.badge.plus") {
                    showingOverviewImageImporter = true
                }
                #endif
                if overviewPreferences.backgroundImageURL != nil {
                    Button(LocalizedStringResource("Remove Background Image"), systemImage: "trash", role: .destructive) {
                        do {
                            try overviewPreferences.removeBackgroundImage()
                            overviewAppearanceError = nil
                        } catch {
                            overviewAppearanceError = .invalidImage
                        }
                    }
                }
            } header: {
                Text(LocalizedStringResource("Background Image"))
            } footer: {
                Text(LocalizedStringResource("Stored only on this device and never included in a shared or exported list."))
            }

            Section {
                LabeledContent(LocalizedStringResource("Tile Opacity")) {
                    Slider(
                        value: Binding(
                            get: { overviewPreferences.tileOpacity },
                            set: { overviewPreferences.setTileOpacity($0) }
                        ),
                        in: 0...1
                    )
                    Text(
                        overviewPreferences.tileOpacity,
                        format: .percent.precision(.fractionLength(0))
                    )
                    .monospacedDigit()
                    .frame(width: 44, alignment: .trailing)
                }
                if overviewPreferences.backgroundImageURL != nil {
                    LabeledContent(LocalizedStringResource("Image Opacity")) {
                        Slider(
                            value: Binding(
                                get: { overviewPreferences.backgroundImageOpacity },
                                set: { overviewPreferences.setBackgroundImageOpacity($0) }
                            ),
                            in: 0.1...1
                        )
                        Text(
                            overviewPreferences.backgroundImageOpacity,
                            format: .percent.precision(.fractionLength(0))
                        )
                        .monospacedDigit()
                        .frame(width: 44, alignment: .trailing)
                    }
                }
            } header: {
                Text(LocalizedStringResource("Opacity"))
            }

            Section {
                PresentationAppearancePreview(appearance: overviewPreferences.presentationAppearance)
            } header: {
                Text(LocalizedStringResource("Preview"))
            }
        }
        .navigationTitle(LocalizedStringResource("Presentation Appearance"))
    }

    private var attributionText: some View {
        Text(.databaseAttribution)
            .font(.footnote)
    }

    private var aiAttributionText: some View {
        Text(.aiAttribution)
            .font(.footnote)
    }

    private var openSourceText: some View {
        Text(.attributionOpenSource)
            .font(.footnote)
    }

    private var feedbackText: some View {
        Text(.attributionFeedbackText)
            .font(.footnote)
    }

    private var summaryPage: some View {
        List {
            Section {
                sectionToggles(summaryParts)
            } footer: {
                Text(.settingsSummaryPage)
            }
        }
        .navigationTitle(LocalizedStringResource("Dance Summary"))
        .reorderable()
    }

    private var infoPage: some View {
        List {
            Section {
                sectionToggles(detailParts)
            } footer: {
                Text("Off hides it.")
            }
        }
        .navigationTitle("Info")
        .reorderable()
    }

    private var otherPage: some View {
        List {
            Section {
                Toggle(.detailsForNonDanceItems, isOn: $showsItemDetails)
                    .accessibilityIdentifier("showsItemDetails")
            } footer: {
                Text(.settingsSummaryInfo)
            }
            Section {
                Toggle(.trackBooks, isOn: $trackBooks)
                    .accessibilityIdentifier("trackBooks")
            } footer: {
                Text(.trackBooksExplaination)
            }
        }
        .navigationTitle("Other")
    }

    private var cribsPage: some View {
        List {
            Section {
                ForEach(orderedCribSources) { source in
                    sourceToggle(source)
                }
                .onMove { source, destination in
                    var reordered = orderedCribSources
                    reordered.move(fromOffsets: source, toOffset: destination)
                    cribOrder = DanceCribPreferences.storageValue(for: reordered.map(\.id))
                }
            } footer: {
                Text(.settingsCribs)
            }
        }
        .navigationTitle("Cribs")
        .reorderable()
    }

    private var diagramsPage: some View {
        List {
            Section {
                ForEach(orderedDiagramSources) { source in
                    diagramSourceToggle(source)
                }
                .onMove { source, destination in
                    var reordered = orderedDiagramSources
                    reordered.move(fromOffsets: source, toOffset: destination)
                    diagramOrder = DanceDiagramPreferences.storageValue(for: reordered.map(\.id))
                }
            } footer: {
                Text(.settingsDiagrams)
            }
        }
        .navigationTitle("Diagrams")
        .reorderable()
    }

    private var databasePage: some View {
        NavigationStack {
            List {
                Section("Dance Database") {
                    if let version = updater.dumpVersion {
                        LabeledContent("Data from", value: formatted(version))
                    }
                    LabeledContent("Dances", value: updater.danceCount.formatted())
                    LabeledContent(.publications, value: updater.publicationCount.formatted())
                    LabeledContent(.rscdsPublications, value: updater.rscdsPublicationCount.formatted())
                    if let source = updater.source {
                        LabeledContent("Downloaded from", value: source)
                    }
                    if let status = updater.updateStatus {
                        Text(status).font(.footnote).foregroundStyle(.secondary)
                    }
                    if let note = updater.sharedCopyNote, updater.source == "Strathspey server" {
                        Text(note).font(.footnote).foregroundStyle(.secondary)
                    }
                    Button(.updateNow, systemImage: "arrow.down.circle") {
                        Task { await updater.update() }
                    }
                    .disabled(updater.state == .downloading || updater.state == .importing)
                    if updater.state == .downloading { ProgressView("Downloading…", value: updater.progress) }
                    if updater.state == .importing { ProgressView("Importing…", value: updater.progress) }
                    if let error = updater.lastUpdateError {
                        Text(.updateFailed(error)).foregroundStyle(.red).textSelection(.enabled)
                    }
                }
                #if DEBUG
                Section {
                    Toggle(
                        LocalizedStringResource("Reset app on next launch"),
                        isOn: $resetOnNextLaunch
                    )
                    .accessibilityIdentifier("database.resetOnNextLaunch")
                } footer: {
                    Text(LocalizedStringResource("Debug only: resets first-run onboarding and downloads a fresh dance database. Lists, collections, notes, and other personal data are preserved."))
                }
                #endif
            }
            .navigationTitle("Database")
            .trackScreen("Settings Database")
            .settingsDoneButton(onDone)
        }
    }

    private func sourceToggle(_ source: DanceCribSource) -> some View {
        Toggle(isOn: Binding(
            get: { !excludedCribSourceIDs.contains(source.id) },
            set: { enabled in
                var excluded = excludedCribSourceIDs
                if enabled {
                    excluded.remove(source.id)
                } else {
                    excluded.insert(source.id)
                }
                excludedCribSources = DanceCribPreferences.storageValue(for: excluded.sorted())
            }
        )) {
            Text("\(source.name) [\(source.cribCount)]")
        }
        .accessibilityIdentifier("cribSource.\(source.id)")
    }

    private func diagramSourceToggle(_ source: DanceDiagramSource) -> some View {
        Toggle(isOn: Binding(
            get: { !excludedDiagramSourceIDs.contains(source.id) },
            set: { enabled in
                var excluded = excludedDiagramSourceIDs
                if enabled {
                    excluded.remove(source.id)
                } else {
                    excluded.insert(source.id)
                }
                excludedDiagramSources = DanceDiagramPreferences.storageValue(for: excluded.sorted())
            }
        )) {
            Text("\(source.name) [\(source.diagramCount)]")
        }
        .accessibilityIdentifier("diagramSource.\(source.id)")
    }

    private func resetPreferences() {
        sectionOrder = DanceDetailSection.defaultOrderStorage
        visibleSectionStorage = DanceDetailSection.defaultVisibleStorage
        trackBooks = true
        showsItemDetails = true
        showsListPresentation = true
        excludedCribSources = ""
        diagramOrder = ""
        excludedDiagramSources = ""
        overviewPreferences.reset()
    }

    private func formatted(_ version: String) -> String {
        guard version.count == 8 else { return version }
        return "\(version.prefix(4))-\(version.dropFirst(4).prefix(2))-\(version.suffix(2))"
    }
}

private enum OverviewAppearanceIssue {
    case invalidImage

    var message: LocalizedStringResource {
        switch self {
        case .invalidImage:
            "That image couldn't be used. Choose a valid image file; the current background has not changed."
        }
    }
}

private extension View {
    func settingsDoneButton(_ action: (() -> Void)?) -> some View {
        toolbar {
            if let action {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", action: action)
                }
            }
        }
    }

    /// Adds the Edit button that enables drag-to-reorder on iOS; macOS reorders without it.
    func reorderable() -> some View {
        #if os(iOS)
        toolbar {
            ToolbarItem(placement: .primaryAction) { EditButton() }
        }
        #else
        self
        #endif
    }
}

/// Explains the shared database state in a view that depends on dance data.
struct DatabaseReadinessView: View {
    @Environment(DatabaseUpdater.self) private var updater

    var body: some View {
        VStack(spacing: 12) {
            switch updater.state {
            case .failed(let message):
                Image(systemName: "wifi.exclamationmark")
                    .font(.largeTitle)
                    .foregroundStyle(.secondary)
                Text(LocalizedStringResource("Couldn't Download Dances"))
                    .font(.title2.weight(.semibold))
                    .multilineTextAlignment(.center)
                Text(message)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                Button {
                    Task { await updater.retry() }
                } label: {
                    Text(LocalizedStringResource("Try Again"))
                }
                .buttonStyle(.borderedProminent)
            case .importing:
                progressIndicator(value: updater.progress)
                Text(LocalizedStringResource("Preparing Dance Database"))
                    .font(.title2.weight(.semibold))
                    .multilineTextAlignment(.center)
                Text(LocalizedStringResource("The download is complete. Preparing the database for its first use."))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            default:
                progressIndicator(value: updater.progress)
                Text(LocalizedStringResource("Downloading Dance Database"))
                    .font(.title2.weight(.semibold))
                    .multilineTextAlignment(.center)
                Text(LocalizedStringResource("Approximately 40 MB. My Lists and Public Lists remain available while the database downloads."))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: 380)
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private func progressIndicator(value: Double?) -> some View {
        if let value {
            ZStack {
                ProgressView(value: value)
                    .progressViewStyle(.circular)
                    .controlSize(.extraLarge)
                    .tint(.accentColor)
                Text(value, format: .percent.precision(.fractionLength(0)))
                    .font(.caption2.weight(.semibold))
                    .monospacedDigit()
            }
            .frame(width: 72, height: 72)
        } else {
            ProgressView()
                .progressViewStyle(.circular)
                .controlSize(.extraLarge)
                .tint(.accentColor)
                .frame(width: 72, height: 72)
        }
    }
}
