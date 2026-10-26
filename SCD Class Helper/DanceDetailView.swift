import SwiftUI
import WebKit
import SwiftData

struct DanceDetailView: View {
    /// The dance this view was opened for; stepping between dances is tracked by `model`.
    private let start: DanceSummary
    @State private var model: DanceDetailModel
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.modelContext) private var modelContext
    @AppStorage(DanceDetailSection.orderKey) private var sectionOrder = DanceDetailSection.defaultOrderStorage
    @AppStorage(DanceDetailSection.visibilityKey) private var visibleSectionStorage = DanceDetailSection.defaultVisibleStorage
    @AppStorage(DanceCribPreferences.orderKey) private var cribOrder = ""
    @AppStorage(DanceCribPreferences.excludedKey) private var excludedCribSources = ""
    @AppStorage(DanceDiagramPreferences.excludedKey) private var excludedDiagramSources = ""

    private var summary: DanceSummary { model.summary }
    private var detail: DanceDetail? { model.detail }
    private var errorMessage: String? { model.errorMessage }
    private var orderedSections: [DanceDetailSection] { DanceDetailSection.ordered(from: sectionOrder) }
    private var visibleSections: Set<DanceDetailSection> { DanceDetailSection.visible(from: visibleSectionStorage) }
    private var orderedCribs: [DanceCribPreferences.OrderedCrib] {
        DanceCribPreferences.orderedCribs(
            detail?.cribs ?? [],
            order: cribOrder,
            excluded: DanceCribPreferences.excludedSourceIDs(from: excludedCribSources)
        )
    }

    @Query(sort: \ClassPlan.date, order: .reverse) private var plans: [ClassPlan]
    @Query(filter: #Predicate<BookCollection> { $0.isActive }) private var activeCollections: [BookCollection]
    @State private var notesExpanded = false
    @State private var teachingNotesExpanded = false
    @State private var showingTeachingNotesInCrib = false
    @State private var deletingTeachingNotes = false
    @State private var showAllPublications = false
    @State private var showAllVideos = false
    /// Owned by the host so the open page survives the detail view being rebuilt for another dance.
    @Binding var page: Page?

    /// Pushed pages; kept by value so the same page stays open while stepping to another dance.
    enum Page: Hashable {
        case info
        case intensity
        case crib(Int)
        case diagram
        case teachingNotes
        case fullScreenTeachingNotes
    }

    /// The dances in the list this one was opened from, in order, for stepping between them.
    private let siblings: [DanceSummary]
    private let onSelect: ((DanceSummary) -> Void)?

    /// A non-interactive copy shown behind the page while swiping to this dance.
    private let isPreview: Bool

    init(summary: DanceSummary, page: Binding<Page?>, siblings: [DanceSummary] = [], isPreview: Bool = false, onSelect: ((DanceSummary) -> Void)? = nil) {
        start = summary
        _model = State(initialValue: DanceDetailModel(summary: summary))
        _page = page
        self.siblings = siblings
        self.isPreview = isPreview
        self.onSelect = onSelect
    }


    private var shown: DanceSummary { detail?.summary ?? summary }
    @AppStorage(BookTracking.key) private var trackBooks = true
    private var active: BookCollection? { trackBooks ? activeCollections.first : nil }

    private func inActive(_ publication: DanceDetail.Publication) -> Bool {
        active?.contains(publication.publicationID) == true
    }

    @State private var playingVideo: DanceDetail.Video?
    @State private var describedVideo: DanceDetail.Video?

    @ViewBuilder
    private var list: some View {
        if summary.isPlanItem {
            PlanItemPage(
                summary: summary,
                notesExpanded: $teachingNotesExpanded,
                onEditNotes: { page = .teachingNotes },
                onFullScreenNotes: { page = .fullScreenTeachingNotes }
            )
        } else {
            danceList
        }
    }

    private var danceList: some View {
        List {
            if let errorMessage {
                Text(errorMessage).foregroundStyle(.red)
            }
            if let detail {
                Section("Summary") {
                    summaryRow
                    ForEach(sections(inSummary: true, detail: detail)) { rowItem($0, detail: detail) }
                }
                ForEach(pinnedSections(detail)) { detailSection($0, detail: detail) }
            } else {
                Section("Summary") { summaryRow }
                if errorMessage == nil { ProgressView() }
            }
        }
    }

    var body: some View {
        if isPreview {
            if let page {
                DancePageView(
                    model: model,
                    page: page,
                    showingTeachingNotesInCrib: .constant(false),
                    onDoneEditing: {},
                    onDeleteTeachingNotes: {},
                    onEditTeachingNotes: {},
                    isPreview: true,
                    info: { summaryPage }
                )
                .task { model.show(start) }
                .allowsHitTesting(false)
            } else {
                list.task { model.show(start) }.allowsHitTesting(false)
            }
        } else {
            list
        .navigationTitle(summary.displayName)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .swipeToStep(model)
        .sheet(item: $describedVideo) { video in
            NavigationStack {
                ScrollView {
                    Text(video.credit).padding().frame(maxWidth: .infinity, alignment: .leading)
                }
                .navigationTitle(video.title.isEmpty ? "Video" : video.title)
                #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
                #endif
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { describedVideo = nil }
                    }
                }
            }
            .presentationDetents([.medium, .large])
        }
        .navigationDestination(item: $playingVideo) { video in
            VideoPlayerView(videos: detail?.videos ?? [video], selected: video)
        }
        .navigationDestination(item: $page) {
            DancePageView(
                model: model,
                page: $0,
                showingTeachingNotesInCrib: $showingTeachingNotesInCrib,
                onDoneEditing: {
                    page = .fullScreenTeachingNotes
                    showingTeachingNotesInCrib = false
                },
                onDeleteTeachingNotes: {
                    deletingTeachingNotes = true
                    showingTeachingNotesInCrib = false
                    page = nil
                },
                onEditTeachingNotes: { page = .teachingNotes },
                info: { summaryPage }
            )
        }
        .toolbar {
            DanceStepperToolbar(model: model)
            ToolbarItem {
                Menu("Add to Class", systemImage: "plus") {
                    if plans.isEmpty {
                        Text("Create a class first")
                    }
                    ForEach(plans) { plan in
                        Button(plan.name) { add(to: plan) }
                    }
                }
            }
        }
        .onChange(of: siblings, initial: true) { model.siblings = siblings }
        .onChange(of: summary.id) {
            // Picking another dance from the list beside the detail doesn't go through stepping.
            followMusic(to: summary.id)
        }
        .onChange(of: summary.id, initial: true) {
            playingVideo = nil
            describedVideo = nil
            notesExpanded = false
            showAllPublications = false
            showAllVideos = false
            // Teaching notes are all a non-dance item has to show.
            teachingNotesExpanded = summary.isPlanItem
            // Keep teaching notes showing when stepping between cribs.
            if case .crib = page {} else { showingTeachingNotesInCrib = false }
        }
        .onChange(of: playingVideo) { _, video in
            // A video has its own sound.
            if video != nil { MusicService.shared.stop() }
        }
        .onDisappear {
            // Leaving the dance for good (not for one of its pages or a video) closes the player.
            if page == nil, playingVideo == nil { MusicService.shared.stop() }
        }
        .onChange(of: page) { oldPage, newPage in
            // Selection was held back while a page was open; catch the host up on return.
            if oldPage != nil, newPage == nil, sizeClass != .compact, !isPreview, model.shown.id != start.id {
                onSelect?(model.shown)
            }
            if case .teachingNotes = oldPage, newPage == nil {
                teachingNotesExpanded = !deletingTeachingNotes
                deletingTeachingNotes = false
                showingTeachingNotesInCrib = false
            }
        }
        .task(id: start.id) {
            // The host's selection isn't touched while a page is pushed (or on iPhone), since changing it rebuilds the pushed detail.
            model.onStep = { dance in
                // An open player follows to the new dance's recordings.
                followMusic(to: dance.id)
                if sizeClass != .compact, page == nil { onSelect?(dance) }
            }
            // Runs again when returning from a pushed page, so only load on first appearance.
            if model.startedID != start.id { model.startedID = start.id; model.show(start) }
        }
        }
    }

    /// The summary parts that are switched on (`inSummary`, on the main page) or off (the drill-down), in order.
    /// Dances are added by reference; other items are copied, with their notes, music and attachments.
    private func add(to plan: ClassPlan) {
        guard summary.isPlanItem else {
            plan.append(ClassPlanItem(dance: summary))
            return
        }
        let key = summary.id
        let source = (try? modelContext.fetch(FetchDescriptor<ClassPlanItem>(predicate: #Predicate { $0.itemKey == key })))?.first
        let copy = source?.duplicate(in: modelContext) ?? ClassPlanItem(kind: .note, text: summary.name)
        plan.append(copy)
    }

    private func followMusic(to id: Int) {
        let saved = (try? modelContext.fetch(FetchDescriptor<DanceMusic>(
            predicate: #Predicate { $0.danceID == id },
            sortBy: [SortDescriptor(\.createdAt)]
        ))) ?? []
        Task { await MusicService.shared.follow(danceID: id, saved: saved) }
    }

    private func sections(inSummary: Bool, detail: DanceDetail) -> [DanceDetailSection] {
        orderedSections.filter {
            $0.isSummaryPart && visibleSections.contains($0) == inSummary && hasContent($0, detail)
        }
    }

    /// Cribs, diagram, videos, recordings and links that are switched on, in order.
    private func pinnedSections(_ detail: DanceDetail) -> [DanceDetailSection] {
        orderedSections.filter { !$0.isSummaryPart && visibleSections.contains($0) && hasContent($0, detail) }
    }

    private func hasContent(_ section: DanceDetailSection, _ detail: DanceDetail) -> Bool {
        switch section {
        case .intensity: !IntensitySummary.text(perTurn: detail.intensityPerTurn, wholeDance: detail.intensity).isEmpty
        case .notes: !detail.notes.isEmpty
        case .teachingNotes, .attachments: true
        case .cribs: !orderedCribs.isEmpty
        case .diagram:
            detail.diagram.map {
                !DanceDiagramPreferences.excludedSourceIDs(from: excludedDiagramSources).contains($0.sourceID)
            } ?? false
        case .videos: !detail.videos.isEmpty
        case .recordings: true
        case .links: !detail.links.isEmpty
        case .details:
            shown.bars > 0 || !detail.couples.isEmpty || !detail.progression.isEmpty
                || detail.devised != nil || !shown.devisor.isEmpty
        case .formations: !detail.formations.isEmpty
        case .steps: !detail.steps.isEmpty
        }
    }

    @ViewBuilder
    private func rowItem(_ section: DanceDetailSection, detail: DanceDetail) -> some View {
        switch section {
        case .intensity:
            intensityRow(detail)
        case .notes:
            DisclosureGroup(isExpanded: $notesExpanded) {
                Text(detail.notes)
            } label: {
                Label("Notes", systemImage: "note.text")
            }
        case .teachingNotes:
            DanceTeachingNotesSection(
                danceID: shown.id,
                isExpanded: $teachingNotesExpanded,
                onEdit: { page = .teachingNotes },
                onFullScreen: { page = .fullScreenTeachingNotes }
            )
            .id(shown.id)
        case .attachments:
            DanceAttachmentRow(danceID: summary.id)
        case .details:
            if shown.bars > 0 { LabeledContent("Bars", value: String(shown.bars)) }
            if !detail.couples.isEmpty { LabeledContent("Couples", value: detail.couples) }
            if !detail.progression.isEmpty { LabeledContent("Progression", value: detail.progression) }
            if let devised = detail.devised { LabeledContent("Devised", value: devised) }
            if !shown.devisor.isEmpty { LabeledContent("Devisor", value: shown.devisor) }
        case .formations:
            listedRow("Formations", detail.formations)
        case .steps:
            listedRow("Steps", detail.steps)
        case .cribs, .diagram, .videos, .recordings, .links:
            EmptyView()
        }
    }

    private func listedRow(_ title: String, _ values: [String]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).foregroundStyle(.secondary)
            ForEach(values, id: \.self) { Text($0) }
        }
    }

    /// The Summary drill-down: the summary parts switched off, then where the dance is published.
    @ViewBuilder
    private var summaryPage: some View {
        List {
            if let detail {
                let rows = sections(inSummary: false, detail: detail)
                if !rows.isEmpty {
                    Section { ForEach(rows) { rowItem($0, detail: detail) } }
                }
                publicationsSection(detail)
                recordingsListSection(detail)
            } else {
                ProgressView()
            }
        }
        .navigationTitle(shown.displayName)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }

    @ViewBuilder
    private func detailSection(_ section: DanceDetailSection, detail: DanceDetail) -> some View {
        switch section {
        case .intensity, .notes, .teachingNotes, .attachments, .details, .formations, .steps:
            EmptyView()
        case .cribs:
            ForEach(orderedCribs) { entry in
                CribSection(
                    crib: entry.crib,
                    bars: shown.bars,
                    startsExpanded: entry.id == orderedCribs.first?.id
                ) {
                    showingTeachingNotesInCrib = false
                    page = .crib(entry.index)
                }
            }
        case .diagram:
            if let diagram = detail.diagram,
               !DanceDiagramPreferences.excludedSourceIDs(from: excludedDiagramSources).contains(diagram.sourceID) {
                Section("Diagram") {
                    DiagramImageView(image: model.diagramImage, failed: model.diagramFailed)
                        .contentShape(Rectangle())
                        .onTapGesture { page = .diagram }
                    Text("Diagram: Keith Rose").font(.caption2).foregroundStyle(.secondary)
                }
            }
        case .videos:
            if !detail.videos.isEmpty {
                Section("Videos") {
                    ForEach(limited(detail.videos, showAll: showAllVideos)) { video in
                        HStack {
                            Button {
                                playingVideo = video
                            } label: {
                                HStack {
                                    Image(systemName: "play.rectangle.fill")
                                    VStack(alignment: .leading) {
                                        Text(video.title.isEmpty ? "Video" : video.title).foregroundStyle(.primary).lineLimit(1)
                                        if !video.credit.isEmpty {
                                            Text(video.credit).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                                        }
                                    }
                                    Spacer(minLength: 0)
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .contextMenu {
                                if !video.credit.isEmpty {
                                    Button("Show Full Description", systemImage: "text.alignleft") { describedVideo = video }
                                }
                            }
                            Link(destination: video.url) {
                                Image(systemName: "arrow.up.right.square")
                            }
                            .buttonStyle(.borderless)
                        }
                    }
                    if detail.videos.count > Self.collapseThreshold {
                        expandToggle(isExpanded: $showAllVideos, total: detail.videos.count, noun: "Videos")
                    }
                }
            }
        case .recordings:
            DanceMusicSection(detail: detail)
        case .links:
            if !detail.links.isEmpty {
                Section("Links") {
                    ForEach(detail.links) { link in
                        Link(destination: link.url) {
                            HStack {
                                Text(link.url.host() ?? link.url.absoluteString).lineLimit(1)
                                Spacer()
                                Image(systemName: "arrow.up.right.square")
                            }
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func intensityRow(_ detail: DanceDetail) -> some View {
        let text = IntensitySummary.text(perTurn: detail.intensityPerTurn, wholeDance: detail.intensity)
        if !text.isEmpty {
            if IntensityProfile(detail.intensityBars) != nil {
                Button {
                    page = .intensity
                } label: {
                    HStack {
                        LabeledContent("Intensity", value: text)
                        Image(systemName: "chevron.right")
                            .font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            } else {
                LabeledContent("Intensity", value: text)
            }
        }
    }

    private var summaryRow: some View {
        Button {
            page = .info
        } label: {
            HStack(spacing: 16) {
                ViewThatFits(in: .horizontal) {
                    descriptionText(abbreviated: false)
                    descriptionText(abbreviated: true)
                }
                Spacer()
                if !shown.devisor.isEmpty {
                    Text(shown.devisor)
                        .foregroundStyle(.secondary).lineLimit(1)
                }
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// e.g. "Strathspey 32B 3C L4", or "S32 3C L4" when space is tight.
    private func descriptionText(abbreviated: Bool) -> some View {
        let type = shown.type == "(unknown)" ? "" : shown.type
        let couples = detail.flatMap { $0.couples.firstMatch(of: #/^(\d+)\s*couple/#)?.output.1 }.map { "\($0)C" }
        var parts: [String] = []
        if abbreviated {
            parts.append(shown.typeCode + (shown.bars > 0 ? String(shown.bars) : ""))
        } else {
            if !type.isEmpty { parts.append(type) }
            if shown.bars > 0 { parts.append("\(shown.bars)B") }
        }
        if let couples { parts.append(couples) }
        if !shown.shape.isEmpty { parts.append(shown.shape) }
        return Text(parts.joined(separator: " ")).font(.headline).lineLimit(1)
            .foregroundStyle(shown.typeColor ?? .primary)
    }

    @ViewBuilder
    private func publicationsSection(_ detail: DanceDetail) -> some View {
        if !detail.publications.isEmpty {
            let mine = detail.publications.filter(inActive)
            let showing = (showAllPublications || active == nil) ? detail.publications : mine
            Section("Published In") {
                ForEach(showing) { publication in
                    Label("\(publication.name)\(location(of: publication))",
                          systemImage: inActive(publication) ? "checkmark.circle.fill" : "book.closed")
                }
                if active != nil && mine.count < detail.publications.count {
                    Button(showAllPublications ? "Show Only My Collection" : "Show All \(detail.publications.count) Publications") {
                        withAnimation { showAllPublications.toggle() }
                    }
                }
            }
        }
    }

    /// The recordings the database lists for the dance (informational; music is found with "Search for Music").
    @ViewBuilder
    private func recordingsListSection(_ detail: DanceDetail) -> some View {
        if !detail.recordings.isEmpty {
            Section("Recordings") {
                ForEach(detail.recordings) { recording in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(recording.name)
                        Text([recording.artist, recording.album].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    /// Lists up to this many show in full; longer ones collapse to `collapsedCount`.
    private static let collapseThreshold = 5
    private static let collapsedCount = 3

    private func limited<T>(_ items: [T], showAll: Bool) -> [T] {
        showAll || items.count <= Self.collapseThreshold ? items : Array(items.prefix(Self.collapsedCount))
    }

    private func expandToggle(isExpanded: Binding<Bool>, total: Int, noun: String) -> some View {
        Button(isExpanded.wrappedValue ? "Show Fewer \(noun)" : "Show All \(total) \(noun)") {
            withAnimation { isExpanded.wrappedValue.toggle() }
        }
    }

    private func location(of publication: DanceDetail.Publication) -> String {
        var parts: [String] = []
        if publication.number > 0 { parts.append("#\(publication.number)") }
        if publication.page > 0 { parts.append("p. \(publication.page)") }
        return parts.isEmpty ? "" : " (" + parts.joined(separator: ", ") + ")"
    }
}

struct DanceTeachingNotesSection: View {
    let danceID: Int
    @Binding var isExpanded: Bool
    let onEdit: () -> Void
    let onFullScreen: () -> Void

    @Environment(\.modelContext) private var modelContext
    @Query private var notes: [DanceTeachingNote]
    @State private var showingDeleteConfirmation = false

    init(danceID: Int, isExpanded: Binding<Bool>, onEdit: @escaping () -> Void, onFullScreen: @escaping () -> Void) {
        self.danceID = danceID
        _isExpanded = isExpanded
        self.onEdit = onEdit
        self.onFullScreen = onFullScreen
        let id = danceID
        _notes = Query(filter: #Predicate<DanceTeachingNote> { $0.danceID == id })
    }

    var body: some View {
        Group {
            if TeachingNotesText.hasContent(notes.first) {
                DisclosureGroup(isExpanded: $isExpanded) {
                    Text(TeachingNotesText.attributedString(from: notes.first))
                        .frame(maxWidth: .infinity, alignment: .leading)
                } label: {
                    HStack {
                        Label("Teaching Notes", systemImage: "note.text")
                        Spacer()
                        Button("Edit Teaching Notes", systemImage: "pencil", action: onEdit)
                            .labelStyle(.iconOnly)
                            .buttonStyle(.borderless)
                            .accessibilityIdentifier("edit-teaching-notes")
                        Button("Full Screen", systemImage: "arrow.up.left.and.arrow.down.right", action: onFullScreen)
                            .labelStyle(.iconOnly)
                            .buttonStyle(.borderless)
                            .accessibilityIdentifier("fullscreen-teaching-notes")
                    }
                    .contentShape(Rectangle())
                }
                .accessibilityIdentifier("teaching-notes-disclosure")
                .contextMenu {
                    Button("Delete Teaching Notes", systemImage: "trash", role: .destructive) {
                        showingDeleteConfirmation = true
                    }
                    .accessibilityIdentifier("delete-teaching-notes-context")
                }
            } else {
                Button(action: onEdit) {
                    Label("Add Teaching Notes", systemImage: "plus")
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("add-teaching-notes")
            }
        }
        .confirmationDialog(
            "Delete Teaching Notes?",
            isPresented: $showingDeleteConfirmation,
            titleVisibility: .visible
        ) {
            Button("Delete Teaching Notes", role: .destructive) {
                for note in notes {
                    modelContext.delete(note)
                }
            }
            .accessibilityIdentifier("confirm-delete-teaching-notes-row")
        }
    }
}

enum TeachingNotesText {
    static func hasContent(_ note: DanceTeachingNote?) -> Bool {
        guard let note else { return false }
        return !note.richTextData.isEmpty || !note.markdown.isEmpty
    }

    static func attributedString(from note: DanceTeachingNote?) -> AttributedString {
        guard let note else { return AttributedString() }
        if !note.richTextData.isEmpty,
           let richText = try? NSAttributedString(
                data: note.richTextData,
                options: [.documentType: NSAttributedString.DocumentType.rtf],
                documentAttributes: nil
           ) {
            return swiftUIString(from: richText)
        }
        return (try? AttributedString(markdown: note.markdown)) ?? AttributedString(note.markdown)
    }

    #if canImport(AppKit)
    private typealias PlatformFont = NSFont
    #else
    private typealias PlatformFont = UIFont
    #endif

    // RTF round-trips platform fonts, not SwiftUI fonts, so convert in both directions.
    private static func swiftUIString(from richText: NSAttributedString) -> AttributedString {
        var result = AttributedString()
        richText.enumerateAttributes(in: NSRange(location: 0, length: richText.length)) { attributes, range, _ in
            var piece = AttributedString(richText.attributedSubstring(from: range).string)
            if let platformFont = attributes[.font] as? PlatformFont {
                let traits = platformFont.fontDescriptor.symbolicTraits
                #if canImport(AppKit)
                let isBold = traits.contains(.bold)
                let isItalic = traits.contains(.italic)
                #else
                let isBold = traits.contains(.traitBold)
                let isItalic = traits.contains(.traitItalic)
                #endif
                piece.font = Font.system(size: platformFont.pointSize).bold(isBold).italic(isItalic)
            }
            result.append(piece)
        }
        return result
    }

    static func data(from text: AttributedString, in context: Font.Context) -> Data? {
        let richText = NSMutableAttributedString()
        for run in text.runs {
            let string = String(text[run.range].characters)
            let resolved = (run.font ?? .body).resolve(in: context)
            let size = resolved.pointSize
            #if canImport(AppKit)
            var font = NSFont.systemFont(ofSize: size, weight: resolved.isBold ? .bold : .regular)
            if resolved.isItalic {
                font = NSFontManager.shared.convert(font, toHaveTrait: .italicFontMask)
            }
            #else
            var traits: UIFontDescriptor.SymbolicTraits = []
            if resolved.isBold { traits.insert(.traitBold) }
            if resolved.isItalic { traits.insert(.traitItalic) }
            let base = UIFont.systemFont(ofSize: size)
            let font = base.fontDescriptor.withSymbolicTraits(traits).map { UIFont(descriptor: $0, size: size) } ?? base
            #endif
            richText.append(NSAttributedString(string: string, attributes: [.font: font]))
        }
        return try? richText.data(
            from: NSRange(location: 0, length: richText.length),
            documentAttributes: [.documentType: NSAttributedString.DocumentType.rtf]
        )
    }
}

struct DanceTeachingNotesEditorView: View {
    let danceID: Int
    let title: String
    let onDelete: () -> Void

    @Environment(\.modelContext) private var modelContext
    @Environment(\.fontResolutionContext) private var fontContext
    @Query private var notes: [DanceTeachingNote]
    @State private var richText = AttributedString()
    @State private var selection = AttributedTextSelection()
    @State private var storedNote: DanceTeachingNote?
    @State private var showingDeleteConfirmation = false
    @State private var typingOverride: TypingOverride?
    @State private var expectedText: String?

    /// A font to apply to upcoming typed characters, since empty lines have no text to inherit from.
    private struct TypingOverride {
        var font: Font
        var offset: Int
        var persistent: Bool
    }

    private struct EmphasisMatch {
        var openOffset: Int
        var markerLength: Int
        var contentLength: Int
    }

    init(danceID: Int, title: String, onDelete: @escaping () -> Void) {
        self.danceID = danceID
        self.title = title
        self.onDelete = onDelete
        let id = danceID
        _notes = Query(filter: #Predicate<DanceTeachingNote> { $0.danceID == id })
    }

    var body: some View {
        VStack(spacing: 0) {
            TextEditor(text: $richText, selection: $selection)
                .padding(.horizontal)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .accessibilityLabel("Teaching notes")
                .accessibilityIdentifier("teaching-notes-editor")

            if TeachingNotesText.hasContent(notes.first) {
                Divider()
                Button("Delete Teaching Notes", systemImage: "trash", role: .destructive) {
                    showingDeleteConfirmation = true
                }
                .padding()
                .accessibilityIdentifier("delete-teaching-notes")
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            VStack(spacing: 0) {
                HStack(spacing: 18) {
                    Button("Bold", systemImage: "bold", action: toggleBold)
                        .accessibilityIdentifier("teaching-notes-bold")
                    Button("Italic", systemImage: "italic", action: toggleItalic)
                        .accessibilityIdentifier("teaching-notes-italic")
                    Menu("Headings", systemImage: "textformat.size") {
                        Button("Title") { applyFont(.largeTitle) }
                        Button("Heading") { applyFont(.title) }
                        Button("Subheading") { applyFont(.title2) }
                        Button("Body") { applyFont(.body) }
                    }
                    .accessibilityIdentifier("teaching-notes-headings")
                    Button("Bulleted List", systemImage: "list.bullet", action: addBullets)
                        .accessibilityIdentifier("teaching-notes-bulleted-list")
                    Spacer()
                }
                .buttonStyle(.borderless)
                .labelStyle(.iconOnly)
                .padding(.horizontal)
                .padding(.vertical, 8)
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Text formatting")
                Divider()
            }
            .background(.bar)
        }
        .navigationTitle(title)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .confirmationDialog(
            "Delete Teaching Notes?",
            isPresented: $showingDeleteConfirmation,
            titleVisibility: .visible
        ) {
            Button("Delete Teaching Notes", role: .destructive) {
                deleteNotes()
                onDelete()
            }
            .accessibilityIdentifier("confirm-delete-teaching-notes-editor")
        }
        .onAppear {
            storedNote = notes.first
            richText = TeachingNotesText.attributedString(from: notes.first)
        }
        .onChange(of: richText) { old, value in
            applyLiveFormatting(from: old, to: value)
            save(value)
        }
    }

    /// Markdown-style shortcuts and bullet-list continuation, applied as the user types.
    private func applyLiveFormatting(from old: AttributedString, to new: AttributedString) {
        let text = Array(new.characters)
        if let expected = expectedText {
            expectedText = nil
            if String(text) == expected { return }
        }
        guard case .insertionPoint(let cursorIndex) = selection.indices(in: new) else {
            typingOverride = nil
            return
        }
        let cursor = new.characters.distance(from: new.characters.startIndex, to: cursorIndex)
        let delta = text.count - old.characters.count
        let bullet = "• "

        func index(_ offset: Int) -> AttributedString.Index {
            richText.characters.index(richText.characters.startIndex, offsetBy: offset)
        }
        func lineStart(_ position: Int) -> Int {
            var start = position
            while start > 0, text[start - 1] != "\n" { start -= 1 }
            return start
        }
        func lineEnd(_ position: Int) -> Int {
            var end = position
            while end < text.count, text[end] != "\n" { end += 1 }
            return end
        }
        func remove(_ from: Int, _ to: Int) {
            richText.removeSubrange(index(from)..<index(to))
        }
        func setFont(_ font: Font, _ from: Int, _ to: Int) {
            guard from < to else { return }
            richText[index(from)..<index(to)].font = font
        }
        func moveCursor(_ offset: Int) {
            selection = AttributedTextSelection(insertionPoint: index(offset))
        }
        func textEdited() {
            expectedText = String(richText.characters)
        }
        func isLargerThanBody(_ font: Font?) -> Bool {
            guard let font else { return false }
            return font.resolve(in: fontContext).pointSize > Font.body.resolve(in: fontContext).pointSize
        }

        if delta == 1, cursor > 0 {
            let typed = text[cursor - 1]

            if typed == "\n" {
                typingOverride = nil
                let newline = cursor - 1
                let start = lineStart(newline)
                let line = String(text[start..<newline])
                if line == bullet || line == "•" {
                    remove(start, newline)
                    moveCursor(cursor - line.count)
                    textEdited()
                    return
                }
                // Title, Heading and Subheading apply to a single line only.
                if newline > start, isLargerThanBody(richText[index(newline - 1)..<index(newline)].font) {
                    setFont(.body, newline, cursor)
                }
                if line.hasPrefix(bullet) {
                    richText.insert(AttributedString(bullet), at: index(cursor))
                    moveCursor(cursor + bullet.count)
                    textEdited()
                }
                return
            }

            if let override = typingOverride {
                if cursor == override.offset + 1 {
                    setFont(override.font, cursor - 1, cursor)
                    typingOverride?.offset = cursor
                    if !override.persistent { typingOverride = nil }
                } else {
                    typingOverride = nil
                }
            }

            if typed == " " {
                let start = lineStart(cursor - 1)
                let prefix = String(text[start..<(cursor - 1)])
                if prefix == "*" {
                    richText.replaceSubrange(index(start)..<index(cursor), with: AttributedString(bullet))
                    moveCursor(start + bullet.count)
                    textEdited()
                } else if (1...3).contains(prefix.count), prefix.allSatisfy({ $0 == "#" }) {
                    let font: Font
                    switch prefix.count {
                    case 1: font = .largeTitle
                    case 2: font = .title
                    default: font = .title2
                    }
                    remove(start, cursor)
                    let end = start + (lineEnd(cursor) - cursor)
                    setFont(font, start, end)
                    moveCursor(start)
                    typingOverride = TypingOverride(font: font, offset: start, persistent: true)
                    textEdited()
                }
            } else if typed == "*" {
                let start = lineStart(cursor)
                if let match = emphasisMatch(in: Array(text[start..<cursor])) {
                    let open = start + match.openOffset
                    remove(cursor - match.markerLength, cursor)
                    remove(open, open + match.markerLength)
                    let range = index(open)..<index(open + match.contentLength)
                    let current = richText[range].font ?? .body
                    richText[range].font = match.markerLength == 2 ? current.bold() : current.italic()
                    let end = open + match.contentLength
                    moveCursor(end)
                    if let override = typingOverride, override.persistent {
                        typingOverride = TypingOverride(font: override.font, offset: end, persistent: true)
                    } else {
                        typingOverride = TypingOverride(font: .body, offset: end, persistent: false)
                    }
                    textEdited()
                }
            }
        } else if delta == -1, cursor > 0 {
            typingOverride = nil
            let before = cursor - 1
            let atLineStart = before == 0 || text[before - 1] == "\n"
            let atLineEnd = cursor == text.count || text[cursor] == "\n"
            if text[before] == "•", atLineStart, atLineEnd {
                remove(before, cursor)
                moveCursor(before)
                textEdited()
            }
        } else if delta != 0 {
            typingOverride = nil
        }
    }

    /// Finds `*italic*` or `**bold**` ending at the last character of `line`.
    private func emphasisMatch(in line: [Character]) -> EmphasisMatch? {
        let count = line.count
        guard count >= 3, line[count - 1] == "*" else { return nil }
        if line[count - 2] == "*" {
            var open = count - 3
            while open >= 0, line[open] != "*" { open -= 1 }
            guard open >= 1, line[open - 1] == "*" else { return nil }
            let length = count - 3 - open
            guard length > 0 else { return nil }
            return EmphasisMatch(openOffset: open - 1, markerLength: 2, contentLength: length)
        }
        var open = count - 2
        while open >= 0, line[open] != "*" { open -= 1 }
        guard open >= 0 else { return nil }
        let length = count - 2 - open
        guard length > 0,
              open == 0 || line[open - 1] != "*",
              !line[open + 1].isWhitespace,
              !line[count - 2].isWhitespace else { return nil }
        return EmphasisMatch(openOffset: open, markerLength: 1, contentLength: length)
    }

    private func toggleBold() {
        let attributes = Array(selection.attributes(in: richText))
        let isBold = !attributes.isEmpty && attributes.allSatisfy {
            ($0.font ?? .body).resolve(in: fontContext).isBold
        }
        richText.transformAttributes(in: &selection) {
            $0.font = ($0.font ?? .body).bold(!isBold)
        }
    }

    private func toggleItalic() {
        let attributes = Array(selection.attributes(in: richText))
        let isItalic = !attributes.isEmpty && attributes.allSatisfy {
            ($0.font ?? .body).resolve(in: fontContext).isItalic
        }
        richText.transformAttributes(in: &selection) {
            $0.font = ($0.font ?? .body).italic(!isItalic)
        }
    }

    private func applyFont(_ font: Font) {
        richText.transformAttributes(in: &selection) {
            $0.font = font
        }
    }

    private func addBullets() {
        let ranges: [Range<AttributedString.Index>]
        switch selection.indices(in: richText) {
        case .insertionPoint(let index):
            ranges = [index..<index]
        case .ranges(let selectedRanges):
            ranges = Array(selectedRanges.ranges)
        }

        var starts = ranges.flatMap { range -> [AttributedString.Index] in
            let beforeSelection = richText.characters[..<range.lowerBound]
            let firstLine = beforeSelection.lastIndex(of: "\n")
                .map { richText.characters.index(after: $0) } ?? richText.startIndex
            var lineStarts = [firstLine]
            if range.lowerBound < range.upperBound {
                for index in richText.characters[firstLine..<range.upperBound].indices
                where richText.characters[index] == "\n" {
                    let next = richText.characters.index(after: index)
                    if next < range.upperBound {
                        lineStarts.append(next)
                    }
                }
            }
            return lineStarts
        }
        starts = starts.reduce(into: []) { uniqueStarts, start in
            if !uniqueStarts.contains(start) {
                uniqueStarts.append(start)
            }
        }
        let orderedStarts = starts.sorted(by: >)
        for start in orderedStarts {
            let prefix = String(richText.characters[start...].prefix(2))
            if prefix != "• " {
                richText.insert(AttributedString("• "), at: start)
            }
        }
        if let firstLine = orderedStarts.last {
            let cursor = richText.characters.index(firstLine, offsetBy: 2)
            selection = AttributedTextSelection(insertionPoint: cursor)
        }
    }

    private func save(_ value: AttributedString) {
        let plainText = String(value.characters)
        if let note = storedNote ?? notes.first {
            if plainText.isEmpty {
                modelContext.delete(note)
                storedNote = nil
            } else if let data = TeachingNotesText.data(from: value, in: fontContext) {
                note.richTextData = data
            }
        } else if !plainText.isEmpty, let data = TeachingNotesText.data(from: value, in: fontContext) {
            let note = DanceTeachingNote(danceID: danceID, richTextData: data)
            modelContext.insert(note)
            storedNote = note
        }
    }

    private func deleteNotes() {
        let note = storedNote ?? notes.first
        storedNote = nil
        if let note {
            modelContext.delete(note)
        }
        richText = AttributedString()
    }
}

struct FullScreenTeachingNotesView: View {
    let title: String
    let danceID: Int

    @Query private var notes: [DanceTeachingNote]

    init(title: String, danceID: Int) {
        self.title = title
        self.danceID = danceID
        let id = danceID
        _notes = Query(filter: #Predicate<DanceTeachingNote> { $0.danceID == id })
    }

    var body: some View {
        let noteText = TeachingNotesText.attributedString(from: notes.first)
        ScrollView {
            Text(TeachingNotesText.hasContent(notes.first) ? noteText : AttributedString("No teaching notes yet."))
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .topLeading)
                .padding()
        }
        .navigationTitle(title)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        #endif
    }
}

/// A crib as a table of bars and instructions, collapsible.
private struct CribSection: View {
    let crib: DanceDetail.Crib
    let bars: Int
    let startsExpanded: Bool
    let onOpen: () -> Void

    @State private var expanded: Bool?

    private var isExpanded: Bool { expanded ?? startsExpanded }

    var body: some View {
        let parsed = ParsedCrib(text: crib.text, totalBars: bars)
        Section {
            if isExpanded {
                if let parsed {
                    ForEach(parsed.rows) { row in
                        HStack(alignment: .firstTextBaseline, spacing: 12) {
                            Text(row.bars)
                                .font(.body.monospacedDigit().weight(.semibold))
                                .frame(width: 64, alignment: .leading)
                            VStack(alignment: .leading, spacing: 4) {
                                ForEach(Array(row.lines.enumerated()), id: \.offset) { _, line in
                                    Text(line)
                                }
                            }
                        }
                        .contentShape(Rectangle())
                        .onTapGesture(perform: onOpen)
                        .listRowBackground(row.id.isMultiple(of: 2) ? Color.clear : Color.secondary.opacity(0.1))
                    }
                    if !parsed.footnote.isEmpty {
                        Text(parsed.footnote).font(.footnote).foregroundStyle(.secondary)
                    }
                } else {
                    Text(crib.text).font(.callout)
                        .contentShape(Rectangle())
                        .onTapGesture(perform: onOpen)
                }
            }
        } header: {
            Button {
                withAnimation { expanded = !isExpanded }
            } label: {
                HStack {
                    Text("Crib – \(crib.source)")
                    Spacer()
                    Button("Full Screen", systemImage: "arrow.up.left.and.arrow.down.right", action: onOpen)
                        .labelStyle(.iconOnly)
                        .buttonStyle(.borderless)
                        .accessibilityIdentifier("fullscreen-crib-\(crib.id)")
                    Image(systemName: "chevron.right")
                        .rotationEffect(.degrees(isExpanded ? 90 : 0))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }
}

/// A crib filling the screen, in the largest text that fits without scrolling.
private struct FullScreenCribView: View {
    let summary: DanceSummary
    let crib: DanceDetail.Crib
    let couples: String
    let progression: String
    @Binding var showingTeachingNotes: Bool
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Query private var notes: [DanceTeachingNote]

    private var parsed: ParsedCrib? { ParsedCrib(text: crib.text, totalBars: summary.bars) }
    private var abbreviatedMetadata: String {
        var parts: [String] = []
        let type = summary.typeCode
        if !type.isEmpty { parts.append(type + (summary.bars > 0 ? String(summary.bars) : "")) }
        else if summary.bars > 0 { parts.append("\(summary.bars)B") }
        if !couples.isEmpty {
            let count = couples.firstMatch(of: #/^(\d+)\s*couple/#)?.output.1
            parts.append(count.map { "\($0)C" } ?? couples)
        }
        if !summary.shape.isEmpty { parts.append(summary.shape) }
        return parts.joined(separator: " ")
    }

    private var readableMetadata: String {
        var parts: [String] = []
        if !summary.type.isEmpty && summary.type != "(unknown)" { parts.append(summary.type) }
        if summary.bars > 0 { parts.append("\(summary.bars) bars") }
        if !couples.isEmpty { parts.append(couples) }
        let formation = readableFormation
        if !formation.isEmpty { parts.append("- \(formation)") }
        return parts.joined(separator: " ")
    }

    private var readableFormation: String {
        if let count = summary.shape.firstMatch(of: #/^(\d+)L$/#)?.output.1 { return "Longwise \(count)" }
        if let count = summary.shape.firstMatch(of: #/^L(\d+)$/#)?.output.1 { return "Longwise \(count)" }
        if summary.shape == "Sq" { return "Square set" }
        return summary.shape
    }

    private var compactProgression: String? {
        let value = progression.filter { !$0.isWhitespace }
        return value.isEmpty ? nil : "(\(value))"
    }

    private var readableProgression: String? {
        guard let compactProgression else { return nil }
        return "Progression: \(compactProgression)"
    }

    private func metadata(_ base: String, progression: String?) -> some View {
        Text([base, progression].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " "))
            .font(.system(size: sizeClass == .compact ? 18 : 20))
            .lineLimit(1)
            .foregroundStyle(.secondary)
    }

    @ViewBuilder
    private var metadataView: some View {
        if sizeClass == .compact {
            ViewThatFits(in: .horizontal) {
                metadata(abbreviatedMetadata, progression: compactProgression)
                metadata(abbreviatedMetadata, progression: nil)
            }
        } else {
            ViewThatFits(in: .horizontal) {
                metadata(readableMetadata, progression: readableProgression)
                metadata(readableMetadata, progression: nil)
                metadata(abbreviatedMetadata, progression: compactProgression)
                metadata(abbreviatedMetadata, progression: nil)
            }
        }
    }

    init(summary: DanceSummary, crib: DanceDetail.Crib, couples: String, progression: String, showingTeachingNotes: Binding<Bool>) {
        self.summary = summary
        self.crib = crib
        self.couples = couples
        self.progression = progression
        _showingTeachingNotes = showingTeachingNotes
        let id = summary.id
        _notes = Query(filter: #Predicate<DanceTeachingNote> { $0.danceID == id })
    }

    var body: some View {
        let noteText = TeachingNotesText.attributedString(from: notes.first)
        let hasNotes = TeachingNotesText.hasContent(notes.first)
        GeometryReader { geometry in
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Crib – \(crib.source)")
                        .font(.headline)
                    Spacer()
                    if hasNotes {
                        Button {
                            showingTeachingNotes.toggle()
                        } label: {
                            Label(
                                showingTeachingNotes ? "Show Crib" : "Teaching Notes",
                                systemImage: showingTeachingNotes ? "arrow.uturn.backward" : "note.text"
                            )
                        }
                        .accessibilityIdentifier("crib-teaching-notes-toggle")
                    }
                }

                if showingTeachingNotes && hasNotes {
                    fittingCribAndNotes(noteText, landscape: geometry.size.width > geometry.size.height)
                } else {
                    fittingCrib()
                }
            }
            .padding()
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .navigationTitle(summary.displayName)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        #endif
    }

    @ViewBuilder
    private func fittingCribAndNotes(_ noteText: AttributedString, landscape: Bool) -> some View {
        ViewThatFits(in: .vertical) {
            combined(size: 22, noteText: noteText, landscape: landscape)
            combined(size: 20, noteText: noteText, landscape: landscape)
            combined(size: 18, noteText: noteText, landscape: landscape)
            combined(size: 16, noteText: noteText, landscape: landscape)
            combined(size: 14, noteText: noteText, landscape: landscape)
            combined(size: 12, noteText: noteText, landscape: landscape)
            notesContent(noteText, size: 24)
            notesContent(noteText, size: 20)
            notesContent(noteText, size: 16)
            notesContent(noteText, size: 12)
            notesContent(noteText, size: 9)
        }
    }

    @ViewBuilder
    private func fittingCrib() -> some View {
        ViewThatFits(in: .vertical) {
            content(size: 56)
            content(size: 46)
            content(size: 38)
            content(size: 32)
            content(size: 27)
            content(size: 23)
            content(size: 20)
            content(size: 17)
            content(size: 15)
            content(size: 12)
        }
    }

    @ViewBuilder
    private func combined(size: CGFloat, noteText: AttributedString, landscape: Bool) -> some View {
        if landscape {
            HStack(alignment: .top, spacing: 20) {
                content(size: size)
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                Text(noteText)
                    .font(.system(size: size))
                    .frame(maxWidth: .infinity, alignment: .topLeading)
            }
            .fixedSize(horizontal: false, vertical: true)
        } else {
            VStack(alignment: .leading, spacing: 12) {
                content(size: size)
                Text(noteText)
                    .font(.system(size: size))
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func notesContent(_ noteText: AttributedString, size: CGFloat) -> some View {
        Text(noteText)
            .font(.system(size: size))
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    @ViewBuilder
    private func content(size: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: size * 0.25) {
            if !abbreviatedMetadata.isEmpty || !readableMetadata.isEmpty { metadataView }
            VStack(alignment: .leading, spacing: size * 0.4) {
                if let parsed {
                    ForEach(parsed.rows) { row in
                        HStack(alignment: .firstTextBaseline, spacing: size * 0.6) {
                            Text(row.bars)
                                .font(.system(size: size, weight: .semibold).monospacedDigit())
                                .frame(width: size * 3.6, alignment: .leading)
                            VStack(alignment: .leading, spacing: size * 0.2) {
                                ForEach(Array(row.lines.enumerated()), id: \.offset) { _, line in
                                    Text(line).font(.system(size: size))
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .padding(.vertical, size * 0.15)
                        .padding(.horizontal, size * 0.3)
                        .background(row.id.isMultiple(of: 2) ? Color.clear : Color.secondary.opacity(0.1), in: .rect(cornerRadius: 6))
                    }
                    if !parsed.footnote.isEmpty {
                        Text(parsed.footnote).font(.system(size: size * 0.6)).foregroundStyle(.secondary)
                    }
                } else {
                    Text(crib.text).font(.system(size: size))
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}

/// Shared with pushed pages, which don't reliably re-run their destination closure when the dance changes.
@Observable
final class DanceDetailModel {
    var summary: DanceSummary
    var detail: DanceDetail?
    var errorMessage: String?
    var diagramImage: PlatformImage?
    var diagramFailed = false
    var siblings: [DanceSummary] = []
    var onStep: ((DanceSummary) -> Void)?
    var startedID: Int?
    private var loadTask: Task<Void, Never>?

    init(summary: DanceSummary) {
        self.summary = summary
    }

    /// Switches to a dance and loads its details; independent of any view's lifecycle.
    func show(_ dance: DanceSummary) {
        summary = dance
        detail = nil
        errorMessage = nil
        diagramImage = nil
        diagramFailed = false
        loadTask?.cancel()
        // Plan items aren't in the database.
        if dance.isPlanItem { return }
        loadTask = Task {
            do {
                let loaded = try await DanceDatabase.shared.detail(id: dance.id)
                if Task.isCancelled { return }
                detail = loaded
                if let diagram = loaded?.diagram {
                    let data = await DiagramStore.shared.imageData(for: diagram)
                    if Task.isCancelled { return }
                    if let image = data.flatMap({ PlatformImage(data: $0) }) { diagramImage = image } else { diagramFailed = true }
                }
            } catch {
                if !Task.isCancelled { errorMessage = error.localizedDescription }
            }
        }
    }

    var shown: DanceSummary { detail?.summary ?? summary }

    var orderedSiblings: [DanceSummary] {
        var seen = Set<Int>()
        return siblings.filter { seen.insert($0.id).inserted }
    }
    var index: Int? { orderedSiblings.firstIndex(where: { $0.id == summary.id }) }

    /// Reads the current position when called, since toolbar buttons can hold stale values.
    func move(by offset: Int) {
        let ordered = orderedSiblings
        guard let index, ordered.indices.contains(index + offset) else { return }
        let dance = ordered[index + offset]
        show(dance)
        onStep?(dance)
    }
    /// Steps straight to a chosen dance in the list.
    func jump(to dance: DanceSummary) {
        show(dance)
        onStep?(dance)
    }
}

/// Swiping left goes to the next dance in the list and swiping right to the previous one, like the stepper buttons.
/// The page follows the finger and a preview of the dance being swiped to is revealed behind it.
private extension View {
    func swipeToStep(_ model: DanceDetailModel, page: DanceDetailView.Page? = nil, isEnabled: Bool = true) -> some View {
        modifier(SwipeToStep(model: model, page: page, isEnabled: isEnabled))
    }
}

private struct SwipeToStep: ViewModifier {
    let model: DanceDetailModel
    /// The pushed page being swiped, so the preview shows the same page of the other dance; nil on the main page.
    let page: DanceDetailView.Page?
    let isEnabled: Bool

    @State private var offset: CGFloat = 0
    @State private var width: CGFloat = 400
    /// The dance being swiped to; its page is rendered behind the current one.
    @State private var preview: DanceSummary?
    /// True from the step until the new dance has loaded, so the preview isn't swapped for a spinner.
    @State private var settling = false

    private func canMove(_ direction: Int) -> Bool {
        guard let index = model.index else { return false }
        return model.orderedSiblings.indices.contains(index + direction)
    }

    private func neighbour(_ direction: Int) -> DanceSummary? {
        guard let index = model.index else { return nil }
        return model.orderedSiblings[safe: index + direction]
    }

    private func finishSettling() {
        settling = false
        preview = nil
    }

    #if os(iOS)
    private static let titleWidth: CGFloat = 240

    /// The nav bar title, sliding with the page: the current name leaves as the destination's arrives.
    private var slidingTitle: some View {
        let shift = offset * Self.titleWidth / max(width, 1)
        let incoming = shift < 0 ? Self.titleWidth : -Self.titleWidth
        return ZStack {
            Text(model.summary.displayName).offset(x: shift)
            if let preview {
                Text(preview.displayName).offset(x: shift + incoming)
            }
        }
        .font(.headline)
        .lineLimit(1)
        .frame(width: Self.titleWidth)
        .clipped()
    }

    func body(content: Content) -> some View {
        ZStack {
            if let preview {
                DanceDetailView(summary: preview, page: .constant(page), isPreview: true)
                    .id(preview.id)
                    .background { Color(uiColor: .systemBackground).ignoresSafeArea() }
            }
            content
                .background { Color(uiColor: .systemBackground).ignoresSafeArea() }
                .offset(x: offset)
                .opacity(settling ? 0 : 1)
        }
        .navigationTitle(model.summary.displayName)
        .toolbar {
            ToolbarItem(placement: .principal) { slidingTitle }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .onChange(of: model.detail?.summary.id) { if settling, model.detail != nil { finishSettling() } }
        .simultaneousGesture(
            DragGesture(minimumDistance: 20, coordinateSpace: .global)
                .onChanged { drag in
                    let across = drag.translation.width
                    guard isEnabled, !settling, !RowSwipe.claims(drag), abs(across) > abs(drag.translation.height) * 2 else { return }
                    let direction = across < 0 ? 1 : -1
                    let target = neighbour(direction)
                    if preview?.id != target?.id { preview = target }
                    // Resist when there's no dance in that direction.
                    offset = target != nil ? across : across * 0.15
                }
                .onEnded { drag in
                    let across = drag.translation.width
                    let step = across < 0 ? 1 : -1
                    guard isEnabled, !settling, !RowSwipe.claims(drag), abs(across) > abs(drag.translation.height) * 2, abs(across) > 80, canMove(step) else {
                        withAnimation(.spring(duration: 0.3)) { offset = 0 } completion: { if !settling { preview = nil } }
                        return
                    }
                    withAnimation(.easeOut(duration: 0.2)) {
                        offset = CGFloat(-step) * width
                    } completion: {
                        settling = true
                        model.move(by: step)
                        offset = 0
                        Task {
                            try? await Task.sleep(for: .seconds(2))
                            if settling { finishSettling() }
                        }
                    }
                }
        )
    }
    #else
    func body(content: Content) -> some View { content }
    #endif
}

private struct DanceStepperToolbar: ToolbarContent {
    let model: DanceDetailModel
    var showsTeachingNotesEdit = false
    var showsMusic = false
    var onEditTeachingNotes: () -> Void = {}

    var body: some ToolbarContent {
        ToolbarItemGroup {
            if showsMusic {
                DanceMusicMenu(danceID: model.shown.id)
            }
            if showsTeachingNotesEdit {
                Button("Edit Teaching Notes", systemImage: "pencil", action: onEditTeachingNotes)
                    .accessibilityIdentifier("edit-teaching-notes-toolbar")
            }
            stepMenu("Previous Dance", systemImage: "chevron.up", direction: -1)
            stepMenu("Next Dance", systemImage: "chevron.down", direction: 1)
        }
    }

    /// A step button that lists the dances in that direction on long press, like Safari's back and forward buttons.
    private func stepMenu(_ title: String, systemImage: String, direction: Int) -> some View {
        let ordered = model.orderedSiblings
        let isDisabled: Bool = if let index = model.index {
            direction < 0 ? index == 0 : index == ordered.count - 1
        } else {
            true
        }
        return Menu {
            ForEach(dances(in: direction), id: \.id) { dance in
                Button(dance.titleWithType) { model.jump(to: dance) }
            }
        } label: {
            Label(title, systemImage: systemImage)
        } primaryAction: {
            model.move(by: direction)
        }
        .disabled(isDisabled)
    }

    /// The dances before or after the current one, nearest first.
    private func dances(in direction: Int) -> [DanceSummary] {
        let ordered = model.orderedSiblings
        guard let index = model.index else { return [] }
        let limit = 40
        if direction < 0 {
            return ordered[max(0, index - limit)..<index].reversed()
        }
        return Array(ordered[(index + 1)..<min(ordered.count, index + 1 + limit)])
    }
}

private struct DancePageView<Info: View>: View {
    let model: DanceDetailModel
    let page: DanceDetailView.Page
    @Binding var showingTeachingNotesInCrib: Bool
    let onDoneEditing: () -> Void
    let onDeleteTeachingNotes: () -> Void
    let onEditTeachingNotes: () -> Void
    var isPreview = false
    @ViewBuilder let info: () -> Info

    private var showsTeachingNotesEdit: Bool {
        switch page {
        case .fullScreenTeachingNotes: true
        case .crib: showingTeachingNotesInCrib
        default: false
        }
    }

    private var isEditingNotes: Bool {
        if case .teachingNotes = page { true } else { false }
    }

    private var isCrib: Bool {
        if case .crib = page { true } else { false }
    }

    private var isTeachingNotesPage: Bool {
        switch page {
        case .teachingNotes, .fullScreenTeachingNotes: true
        default: false
        }
    }

    var body: some View {
        let summary = model.summary
        Group {
            if summary.isPlanItem, !isTeachingNotesPage {
                missing("Nothing Here", systemImage: "square.dashed")
            } else {
            switch page {
            case .info:
                info()
            case .intensity:
                if let detail = model.detail {
                    if let profile = IntensityProfile(detail.intensityBars) {
                        IntensityView(title: summary.displayName, bars: model.shown.bars, profile: profile,
                                      perTurn: detail.intensityPerTurn, wholeDance: detail.intensity)
                    } else {
                        missing("No Intensity Data", systemImage: "chart.bar")
                    }
                } else {
                    ProgressView().navigationTitle(summary.displayName)
                }
            case .diagram:
                if let detail = model.detail {
                    FullScreenDiagramView(title: summary.displayName, diagram: detail.diagram, preloaded: model.diagramImage)
                } else {
                    ProgressView().navigationTitle(summary.displayName)
                }
            case .teachingNotes:
                DanceTeachingNotesEditorView(
                    danceID: model.shown.id,
                    title: model.shown.displayName,
                    onDelete: onDeleteTeachingNotes
                )
                    .id(model.shown.id)
            case .fullScreenTeachingNotes:
                FullScreenTeachingNotesView(
                    title: model.shown.displayName,
                    danceID: model.shown.id
                )
                    .id(model.shown.id)
            case .crib(let index):
                if let detail = model.detail {
                    if let crib = detail.cribs[safe: index] {
                        FullScreenCribView(
                            summary: model.shown,
                            crib: crib,
                            couples: detail.couples,
                            progression: detail.progression,
                            showingTeachingNotes: $showingTeachingNotesInCrib
                        )
                    } else {
                        missing(index == 0 ? "No Crib" : "No Crib \(index + 1)", systemImage: "text.alignleft")
                    }
                } else {
                    ProgressView().navigationTitle(summary.displayName)
                }
            }
            }
        }
        .swipeToStep(model, page: page, isEnabled: !isEditingNotes && !isPreview)
        .onAppear { if isCrib && !isPreview { MusicService.shared.lockSongChanges() } }
        .onDisappear { if isCrib && !isPreview { MusicService.shared.unlockSongChanges() } }
        .toolbar {
            if isPreview {
                // The real page supplies the toolbar.
            } else if case .teachingNotes = page {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", action: onDoneEditing)
                        .accessibilityIdentifier("teaching-notes-done")
                }
            } else {
                DanceStepperToolbar(
                    model: model,
                    showsTeachingNotesEdit: showsTeachingNotesEdit,
                    showsMusic: { if case .crib = page { true } else { false } }(),
                    onEditTeachingNotes: onEditTeachingNotes
                )
            }
        }
    }

    private func missing(_ title: String, systemImage: String) -> some View {
        ContentUnavailableView(title, systemImage: systemImage, description: Text("This dance doesn't have any."))
            .navigationTitle(model.summary.displayName)
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
    }
}
