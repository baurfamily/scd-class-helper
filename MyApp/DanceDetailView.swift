import SwiftUI
import WebKit
import SwiftData

struct DanceDetailView: View {
    /// The dance this view was opened for; stepping between dances is tracked by `model`.
    private let start: DanceSummary
    @State private var model: DanceDetailModel
    @Environment(\.horizontalSizeClass) private var sizeClass
    @AppStorage(DanceDetailSection.orderKey) private var sectionOrder = DanceDetailSection.defaultOrderStorage
    @AppStorage(DanceDetailSection.visibilityKey) private var visibleSectionStorage = DanceDetailSection.defaultOrderStorage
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
    @AppStorage("showDanceAttachments") private var showDanceAttachments = true
    @State private var musicRecording: DanceDetail.DanceRecording?
    @State private var notesExpanded = false
    @State private var showAllPublications = false
    @State private var showAllRecordings = false
    @State private var showAllVideos = false
    /// Owned by the host so the open page survives the detail view being rebuilt for another dance.
    @Binding var page: Page?

    /// Pushed pages; kept by value so the same page stays open while stepping to another dance.
    enum Page: Hashable {
        case info
        case intensity
        case crib(Int)
        case diagram
    }

    /// The dances in the list this one was opened from, in order, for stepping between them.
    private let siblings: [DanceSummary]
    private let onSelect: ((DanceSummary) -> Void)?

    init(summary: DanceSummary, page: Binding<Page?>, siblings: [DanceSummary] = [], onSelect: ((DanceSummary) -> Void)? = nil) {
        start = summary
        _model = State(initialValue: DanceDetailModel(summary: summary))
        _page = page
        self.siblings = siblings
        self.onSelect = onSelect
    }


    private var shown: DanceSummary { detail?.summary ?? summary }
    private var active: BookCollection? { activeCollections.first }

    private func inActive(_ publication: DanceDetail.Publication) -> Bool {
        active?.contains(publication.publicationID) == true
    }

    /// The publication to quote in the summary: one from the active collection if possible.
    private var primaryPublication: DanceDetail.Publication? {
        detail?.publications.first(where: inActive) ?? detail?.publications.first
    }

    @State private var playingVideo: DanceDetail.Video?
    @State private var describedVideo: DanceDetail.Video?

    var body: some View {
        List {
            if let errorMessage {
                Text(errorMessage).foregroundStyle(.red)
            }
            ForEach(orderedSections.filter { visibleSections.contains($0) }) { section in
                if section == .summary {
                    summarySection(detail)
                } else if let detail {
                    detailSection(section, detail: detail)
                }
            }
            if detail == nil && errorMessage == nil {
                ProgressView()
            }
        }
        .navigationTitle(summary.titleWithType)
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
            VideoPlayerView(video: video)
                .toolbar { DanceStepperToolbar(model: model) }
        }
        .navigationDestination(item: $page) { DancePageView(model: model, page: $0) }
        .sheet(item: $musicRecording) { MusicMatchView(recording: $0) }
        .toolbar {
            DanceStepperToolbar(model: model)
            ToolbarItem {
                Menu("Add to Class", systemImage: "plus") {
                    if plans.isEmpty {
                        Text("Create a class first")
                    }
                    ForEach(plans) { plan in
                        Button(plan.name) { plan.append(ClassPlanItem(dance: summary)) }
                    }
                }
            }
        }
        .onChange(of: siblings, initial: true) { model.siblings = siblings }
        .onChange(of: summary.id) {
            playingVideo = nil
            describedVideo = nil
            notesExpanded = false
            showAllPublications = false
            showAllRecordings = false
            showAllVideos = false
        }
        .task(id: start.id) {
            // On iPhone the host's selection isn't touched while stepping, since changing it rebuilds the pushed detail.
            model.onStep = { dance in
                if sizeClass != .compact { onSelect?(dance) }
            }
            // Runs again when returning from a pushed page, so only load on first appearance.
            if model.startedID != start.id { model.startedID = start.id; model.show(start) }
        }
    }

    @ViewBuilder
    private func summarySection(_ detail: DanceDetail?) -> some View {
        Section("Summary") {
            summaryRow
            if let detail {
                intensityRow(detail)
                if !detail.notes.isEmpty {
                    DisclosureGroup(isExpanded: $notesExpanded) {
                        Text(detail.notes)
                    } label: {
                        Label("Notes", systemImage: "note.text")
                    }
                }
                if showDanceAttachments {
                    DanceAttachmentRow(danceID: summary.id)
                }
            }
        }
    }

    @ViewBuilder
    private func detailSection(_ section: DanceDetailSection, detail: DanceDetail) -> some View {
        switch section {
        case .summary:
            EmptyView()
        case .cribs:
            ForEach(orderedCribs) { entry in
                CribSection(
                    crib: entry.crib,
                    bars: shown.bars,
                    startsExpanded: entry.id == orderedCribs.first?.id
                ) {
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
            if !detail.recordings.isEmpty {
                Section("Recordings") {
                    ForEach(limited(detail.recordings, showAll: showAllRecordings)) { recording in
                        Button {
                            musicRecording = recording
                        } label: {
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(recording.name).foregroundStyle(.primary)
                                    Text([recording.artist, recording.album].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
                                        .font(.subheadline).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Image(systemName: "play.circle")
                            }
                        }
                    }
                    if detail.recordings.count > Self.collapseThreshold {
                        expandToggle(isExpanded: $showAllRecordings, total: detail.recordings.count, noun: "Recordings")
                    }
                }
            }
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
        case .publications:
            publicationsSection(detail)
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
                if let primaryPublication {
                    Text(primaryPublication.shortName.isEmpty ? primaryPublication.name : primaryPublication.shortName)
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
    @Environment(\.horizontalSizeClass) private var sizeClass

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

    var body: some View {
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
            ScrollView { content(size: 14) }
        }
        .navigationTitle(summary.titleWithType)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        #endif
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
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

private struct VideoPlayerView: View {
    let video: DanceDetail.Video

    var body: some View {
        WebView(url: video.url)
            .navigationTitle(video.title.isEmpty ? "Video" : video.title)
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem {
                    Link(destination: video.url) {
                        Label("Open in Browser", systemImage: "arrow.up.right.square")
                    }
                }
            }
    }
}

/// The dance's descriptive fields, shown on their own page.
private struct DanceInfoView: View {
    let summary: DanceSummary
    let detail: DanceDetail?

    var body: some View {
        List {
            if summary.bars > 0 { LabeledContent("Bars", value: String(summary.bars)) }
            if let detail {
                if !detail.couples.isEmpty { LabeledContent("Couples", value: detail.couples) }
                if !detail.progression.isEmpty { LabeledContent("Progression", value: detail.progression) }
                if let devised = detail.devised { LabeledContent("Devised", value: devised) }
            }
            if !summary.devisor.isEmpty { LabeledContent("Devisor", value: summary.devisor) }
            if let detail {
                if !detail.formations.isEmpty { listedRow("Formations", detail.formations) }
                if !detail.steps.isEmpty { listedRow("Steps", detail.steps) }
            } else {
                ProgressView()
            }
        }
        .navigationTitle(summary.titleWithType)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }

    private func listedRow(_ title: String, _ values: [String]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).foregroundStyle(.secondary)
            ForEach(values, id: \.self) { Text($0) }
        }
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
}

private struct DanceStepperToolbar: ToolbarContent {
    let model: DanceDetailModel

    var body: some ToolbarContent {
        ToolbarItemGroup {
            Button("Previous Dance", systemImage: "chevron.up") { model.move(by: -1) }
                .disabled(model.index == nil || model.index == 0)
            Button("Next Dance", systemImage: "chevron.down") { model.move(by: 1) }
                .disabled(model.index == nil || model.index == model.orderedSiblings.count - 1)
        }
    }
}

private struct DancePageView: View {
    let model: DanceDetailModel
    let page: DanceDetailView.Page

    var body: some View {
        let summary = model.summary
        Group {
            switch page {
            case .info:
                DanceInfoView(summary: model.shown, detail: model.detail)
            case .intensity:
                if let detail = model.detail {
                    if let profile = IntensityProfile(detail.intensityBars) {
                        IntensityView(title: summary.titleWithType, bars: model.shown.bars, profile: profile,
                                      perTurn: detail.intensityPerTurn, wholeDance: detail.intensity)
                    } else {
                        missing("No Intensity Data", systemImage: "chart.bar")
                    }
                } else {
                    ProgressView().navigationTitle(summary.titleWithType)
                }
            case .diagram:
                if let detail = model.detail {
                    FullScreenDiagramView(title: summary.titleWithType, diagram: detail.diagram, preloaded: model.diagramImage)
                } else {
                    ProgressView().navigationTitle(summary.titleWithType)
                }
            case .crib(let index):
                if let detail = model.detail {
                    if let crib = detail.cribs[safe: index] {
                        FullScreenCribView(summary: model.shown, crib: crib, couples: detail.couples, progression: detail.progression)
                    } else {
                        missing(index == 0 ? "No Crib" : "No Crib \(index + 1)", systemImage: "text.alignleft")
                    }
                } else {
                    ProgressView().navigationTitle(summary.titleWithType)
                }
            }
        }
        .toolbar { DanceStepperToolbar(model: model) }
    }

    private func missing(_ title: String, systemImage: String) -> some View {
        ContentUnavailableView(title, systemImage: systemImage, description: Text("This dance doesn't have any."))
            .navigationTitle(model.summary.titleWithType)
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
    }
}
