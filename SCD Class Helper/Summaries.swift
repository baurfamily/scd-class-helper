import SwiftUI
import SwiftData

enum SummaryKind: String, Hashable {
    case cribs = "Cribs"
    case cribsWithNotes = "Cribs with Notes"
    case diagrams = "Diagrams"
    case intensity = "Intensity"

    var icon: String {
        switch self {
        case .cribs: "list.number"
        case .cribsWithNotes: "note.text"
        case .diagrams: "square.grid.3x1.below.line.grid.1x2"
        case .intensity: "gauge.with.dots.needle.50percent"
        }
    }
}

/// The "Summaries" section of a list: whole-list views of cribs, diagrams and intensity, plus the books needed.
struct SummariesSection: View {
    let listName: String
    let items: [SummaryItem]
    var onPresent: (() -> Void)?
    var onPresentOverview: (() -> Void)?
    @Environment(DatabaseUpdater.self) private var updater

    private var dances: [DanceSummary] { items.compactMap(\.dance) }

    @AppStorage(UserRole.listPresentationKey) private var showsListPresentation = true
    @Query(sort: \BookCollection.createdAt) private var collections: [BookCollection]
    @AppStorage(BookTracking.key) private var trackBooks = true
    @State private var needed: BooksNeeded?
    @Query private var teachingNotes: [DanceTeachingNote]
    @Query(sort: \DanceMusic.createdAt) private var allMusic: [DanceMusic]

    /// The items in list order with the songs picked for each; items without music are left out.
    private var playlist: [RecordingsPlaylistView.Entry] {
        let byKey = Dictionary(grouping: allMusic, by: \.danceID)
        return items.enumerated().compactMap { index, item in
            guard let key = item.dance?.id ?? item.musicKey, let songs = byKey[key] else { return nil }
            return RecordingsPlaylistView.Entry(id: index, title: item.dance?.displayName ?? item.text, isDance: item.dance != nil, songs: songs)
        }
    }
    private var kinds: [SummaryKind] {
        let ids = Set(items.compactMap(\.contentKey))
        let hasNotes = teachingNotes.contains { ids.contains($0.danceID) && TeachingNotesText.hasContent($0) }
        return hasNotes ? [.cribs, .cribsWithNotes, .diagrams, .intensity] : [.cribs, .diagrams, .intensity]
    }

    private var allowed: Set<Int>? { collections.first(where: \.isActive)?.publicationIDs }

    private var booksSummary: String? {
        guard let needed else { return nil }
        var text = needed.books.count == 1 ? "1 book" : "\(needed.books.count) books"
        if !needed.missing.isEmpty { text += " · \(needed.missing.count) not in my collection" }
        return text
    }

    var body: some View {
        Group {
            if !dances.isEmpty || (showsListPresentation && (onPresent != nil || onPresentOverview != nil)) {
                Section(.summaries) {
                    #if os(iOS)
                    if showsListPresentation, let onPresent {
                        Button {
                            onPresent()
                        } label: {
                            Label(LocalizedStringResource("Present List"), systemImage: "tv")
                        }
                    }
                    if showsListPresentation, let onPresentOverview {
                        Button {
                            onPresentOverview()
                        } label: {
                            Label(LocalizedStringResource("Present Overview"), systemImage: "list.bullet.rectangle")
                        }
                    }
                    #endif
                    if !dances.isEmpty {
                        ForEach(kinds, id: \.self) { kind in
                            NavigationLink {
                                ListSummaryView(kind: kind, listName: listName, items: items)
                            } label: {
                                Label(kind.rawValue, systemImage: kind.icon)
                            }
                        }
                        if !playlist.isEmpty {
                            NavigationLink {
                                RecordingsPlaylistView(listName: listName, entries: playlist)
                            } label: {
                                Label(.recordings, systemImage: "music.note.list")
                            }
                        }
                        if trackBooks {
                            NavigationLink {
                                BooksNeededDetail(dances: dances)
                            } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    Label(.booksNeeded, systemImage: "books.vertical")
                                    if let booksSummary {
                                        Text(booksSummary).font(.subheadline).foregroundStyle(.secondary)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
        .task(id: BooksNeededDetail.NeededKey(danceIDs: dances.map(\.id), allowed: allowed, isDatabaseReady: updater.isReady)) {
            guard updater.isReady, trackBooks, !dances.isEmpty else { return }
            needed = try? await DanceDatabase.shared.booksNeeded(for: dances, allowedBooks: allowed)
        }
    }
}

/// One item of a list as the summaries see it: a dance, or a heading, note, break or other program item.
struct SummaryItem: Hashable, Identifiable {
    enum Style: Hashable { case dance, heading, note, activity }

    let id: Int
    var dance: DanceSummary?
    var style: Style
    var text: String
    var notes = ""
    var label = ""
    var symbol = ""
    /// Where a non-dance item's music is stored; dances use their own ID.
    var musicKey: Int?

    /// Where this item's music and teaching notes are stored: the dance's ID, or the item's own key.
    var contentKey: Int? { dance?.id ?? musicKey }
}

extension ClassPlanItem {
    func summaryItem(id: Int) -> SummaryItem {
        if let dance = danceSummary { return SummaryItem(id: id, dance: dance, style: .dance, text: text) }
        let key = itemKey == 0 ? nil : itemKey
        switch kind {
        case .heading: return SummaryItem(id: id, style: .heading, text: text, musicKey: key)
        case .note: return SummaryItem(id: id, style: .note, text: text, musicKey: key)
        default: return SummaryItem(id: id, style: .activity, text: text, label: kind.label, symbol: kind.symbol, musicKey: key)
        }
    }
}

extension DanceListItem {
    func summaryItem(id: Int) -> SummaryItem {
        let notes = (self.notes ?? "").decodingHTMLEntities
        if let dance = danceSummary { return SummaryItem(id: id, dance: dance, style: .dance, text: title, notes: notes) }
        switch kind {
        case .heading: return SummaryItem(id: id, style: .heading, text: title, notes: notes)
        case .other: return SummaryItem(id: id, style: .note, text: title, notes: notes)
        case .step: return SummaryItem(id: id, style: .activity, text: title, notes: notes, label: kind.label, symbol: "shoeprints.fill")
        case .formation: return SummaryItem(id: id, style: .activity, text: title, notes: notes, label: kind.label, symbol: "square.grid.2x2")
        default: return SummaryItem(id: id, style: .activity, text: title, notes: notes, label: kind.label, symbol: "theatermasks")
        }
    }
}

/// One item in a summary, with its loaded details.
struct SummaryEntry: Identifiable {
    let id: Int
    let item: SummaryItem
    let detail: DanceDetail?
    var diagram: DanceDetail.Diagram?
    var teachingNote: TeachingNotesContent?

    var dance: DanceSummary? { item.dance }
}

@Observable
final class SummaryModel {
    var entries: [SummaryEntry] = []
    var images: [Int: PlatformImage] = [:]
    var isLoading = true
    var pdfURL: URL?

    func load(kind: SummaryKind, listName: String, items: [SummaryItem], teachingNotes: [Int: TeachingNotesContent] = [:]) async {
        isLoading = true
        pdfURL = nil
        images = [:]
        var loaded: [SummaryEntry] = []
        if kind == .diagrams {
            let diagrams = (try? await DanceDatabase.shared.diagrams(forDanceIDs: items.compactMap { $0.dance?.id })) ?? [:]
            loaded = items.map { SummaryEntry(id: $0.id, item: $0, detail: nil, diagram: $0.dance.flatMap { diagrams[$0.id] }) }
        } else {
            for item in items {
                let detail = if let dance = item.dance { try? await DanceDatabase.shared.detail(id: dance.id) } else { nil as DanceDetail? }
                let note = kind == .cribsWithNotes ? item.contentKey.flatMap { teachingNotes[$0] } : nil
                loaded.append(SummaryEntry(id: item.id, item: item, detail: detail, diagram: detail?.diagram, teachingNote: note))
            }
        }
        entries = loaded

        if kind == .diagrams { await fetchImages(for: loaded) }
        if Task.isCancelled { return }
        isLoading = false
        pdfURL = SummaryPDF.make(
            fileName: "\(listName.replacingOccurrences(of: "/", with: "-")) – \(kind.rawValue).pdf",
            title: "\(listName) – \(kind.rawValue)",
            blocks: entries.map { AnyView(SummaryBlock(kind: kind, entry: $0, image: images[$0.diagram?.danceID ?? -1])) }
        )
    }

    /// A few at a time, so the page fills in quickly without flooding the server.
    private func fetchImages(for entries: [SummaryEntry]) async {
        var seen = Set<Int>()
        let pending = entries.compactMap(\.diagram).filter { seen.insert($0.danceID).inserted }
        await withTaskGroup(of: (Int, PlatformImage?).self) { group in
            func start(_ diagram: DanceDetail.Diagram) {
                group.addTask {
                    let data = await DiagramStore.shared.imageData(for: diagram)
                    return (diagram.danceID, data.flatMap { PlatformImage(data: $0) })
                }
            }
            for diagram in pending.prefix(4) { start(diagram) }
            var next = 4
            for await (id, image) in group {
                if let image { images[id] = image }
                if next < pending.count, !Task.isCancelled {
                    start(pending[next])
                    next += 1
                }
            }
        }
    }
}

struct ListSummaryView: View {
    let kind: SummaryKind
    let listName: String
    let items: [SummaryItem]

    @State private var model = SummaryModel()
    @State private var openEntry: Int?
    @State private var landscape = false
    @Environment(DatabaseUpdater.self) private var updater
    @Query private var allNotes: [DanceTeachingNote]

    /// Teaching notes with content for the dances in this list.
    private var teachingNotes: [Int: TeachingNotesContent] {
        guard kind == .cribsWithNotes else { return [:] }
        let ids = Set(items.compactMap(\.contentKey))
        var result: [Int: TeachingNotesContent] = [:]
        for note in allNotes where ids.contains(note.danceID) && TeachingNotesText.hasContent(note) {
            result[note.danceID] = TeachingNotesContent(note: note)
        }
        return result
    }

    private struct LoadKey: Equatable {
        let items: [SummaryItem]
        let notes: [Int: TeachingNotesContent]
        let isDatabaseReady: Bool
    }

    var body: some View {
        Group {
            if updater.isReady {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        ForEach(model.entries) { entry in
                            SummaryBlock(kind: kind, entry: entry, image: model.images[entry.diagram?.danceID ?? -1], sideBySide: landscape)
                                .contentShape(Rectangle())
                                .onTapGesture { if kind == .diagrams, entry.diagram != nil { openEntry = entry.id } }
                        }
                        if model.isLoading {
                            ProgressView().frame(maxWidth: .infinity)
                        }
                    }
                    .padding()
                }
            } else {
                DatabaseReadinessView()
            }
        }
        .onGeometryChange(for: Bool.self) { $0.size.width > $0.size.height } action: { landscape = $0 }
        .navigationTitle(kind.rawValue)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            if let url = model.pdfURL {
                ToolbarItem(placement: .primaryAction) {
                    ShareLink(item: url, preview: SharePreview("\(listName) – \(kind.rawValue)"))
                }
            }
        }
        .navigationDestination(item: $openEntry) { start in
            DiagramPagerView(entries: model.entries, start: start)
        }
        .task(id: LoadKey(items: items, notes: teachingNotes, isDatabaseReady: updater.isReady)) {
            guard updater.isReady else { return }
            await model.load(kind: kind, listName: listName, items: items, teachingNotes: teachingNotes)
        }
    }
}

/// A single list item's part of a summary; used on screen and when drawing the PDF.
struct SummaryBlock: View {
    let kind: SummaryKind
    let entry: SummaryEntry
    let image: PlatformImage?
    /// Puts teaching notes beside the crib rather than below it.
    var sideBySide = false

    var body: some View {
        if let dance = entry.dance {
            VStack(alignment: .leading, spacing: 8) {
                switch kind {
                case .cribs, .cribsWithNotes: cribContent(dance)
                case .diagrams: diagramContent(dance)
                case .intensity: intensityContent(dance)
                }
                if !entry.item.notes.isEmpty {
                    Text(entry.item.notes).font(.caption).foregroundStyle(.secondary)
                }
                Divider().padding(.top, 4)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            otherContent
        }
    }

    /// Headings, notes, breaks and other program items, kept in the flow of the list.
    @ViewBuilder
    private var otherContent: some View {
        let item = entry.item
        VStack(alignment: .leading, spacing: 4) {
            switch item.style {
            case .heading:
                Text(item.text).font(.title2.bold()).padding(.top, 8)
            case .note:
                Text(item.text).italic().foregroundStyle(.secondary)
            default:
                Label(item.text.isEmpty ? item.label : item.text, systemImage: item.symbol)
                    .font(.headline)
                if !item.text.isEmpty, !item.label.isEmpty {
                    Text(item.label).font(.caption).foregroundStyle(.secondary)
                }
            }
            if !item.notes.isEmpty {
                Text(item.notes).font(.caption).foregroundStyle(.secondary)
            }
            if let note = entry.teachingNote { teachingNoteBody(note) }
            if item.style != .heading { Divider().padding(.top, 4) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func title(_ dance: DanceSummary) -> some View {
        dance.styledTitle.font(.title3.bold())
    }

    @ViewBuilder
    private func cribContent(_ dance: DanceSummary) -> some View {
        dance.styledTitle.font(.title3.bold())
            .underline(true, color: dance.typeColor ?? .secondary)
        if let note = entry.teachingNote {
            if sideBySide {
                HStack(alignment: .top, spacing: 20) {
                    cribBody(dance).frame(maxWidth: .infinity, alignment: .topLeading)
                    teachingNoteBody(note).frame(maxWidth: .infinity, alignment: .topLeading)
                }
            } else {
                cribBody(dance)
                teachingNoteBody(note)
            }
        } else {
            cribBody(dance)
        }
    }

    private func teachingNoteBody(_ note: TeachingNotesContent) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Teaching Notes").font(.caption).foregroundStyle(.secondary)
            TeachingNotesView(content: note, fonts: .summary)
        }
    }

    @ViewBuilder
    private func cribBody(_ dance: DanceSummary) -> some View {
        if let crib = entry.detail?.cribs.first {
            VStack(alignment: .leading, spacing: 8) {
                Text(.cribTitle(crib.source)).font(.caption).foregroundStyle(.secondary)
                CribTable(crib: crib, bars: entry.detail?.summary.bars ?? dance.bars)
            }
        } else {
            Text(.noCribAvailable).foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private func diagramContent(_ dance: DanceSummary) -> some View {
        // Diagrams carry the dance name and type themselves.
        if let image {
            Image(platformImage: image).resizable().scaledToFit()
        } else if entry.diagram == nil {
            title(dance)
            Text(.noDiagramAvailable).foregroundStyle(.secondary)
        } else {
            title(dance)
            Text(.loadingDiagram).foregroundStyle(.secondary)
        }
    }

    private func intensityContent(_ dance: DanceSummary) -> some View {
        let percent = entry.detail?.intensity ?? -1
        return HStack(spacing: 12) {
            dance.styledTitle.font(.headline)
            Spacer(minLength: 8)
            if percent >= 0 {
                Capsule().fill(.gray.opacity(0.25))
                    .frame(width: 80, height: 8)
                    .overlay(alignment: .leading) {
                        Capsule().fill((dance.typeColor ?? .gray).opacity(0.65)).frame(width: 80 * CGFloat(min(percent, 100)) / 100, height: 8)
                    }
                Text("\(percent)%").font(.headline.monospacedDigit()).frame(width: 52, alignment: .trailing)
            } else {
                Text(.noData).foregroundStyle(.secondary)
            }
        }
    }
}

/// A crib as a table of bars and instructions.
struct CribTable: View {
    let crib: DanceDetail.Crib
    let bars: Int

    var body: some View {
        if let parsed = ParsedCrib(text: crib.text, totalBars: bars) {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(parsed.rows) { row in
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text(row.bars)
                            .font(.callout.monospacedDigit().weight(.semibold))
                            .frame(width: 56, alignment: .leading)
                        VStack(alignment: .leading, spacing: 2) {
                            ForEach(Array(row.lines.enumerated()), id: \.offset) { _, line in
                                Text(line).font(.callout)
                            }
                        }
                        Spacer(minLength: 0)
                    }
                }
                if !parsed.footnote.isEmpty {
                    Text(parsed.footnote).font(.footnote).foregroundStyle(.secondary)
                }
            }
        } else {
            Text(crib.text).font(.callout)
        }
    }
}

/// Draws summary blocks onto letter-size PDF pages without splitting a block across pages.
enum SummaryPDF {
    static func make(fileName: String, title: String, blocks: [AnyView]) -> URL? {
        let pageSize = CGSize(width: 612, height: 792)
        let margin: CGFloat = 40
        let contentWidth = pageSize.width - margin * 2
        let contentHeight = pageSize.height - margin * 2

        let url = URL.temporaryDirectory.appending(path: fileName)
        var box = CGRect(origin: .zero, size: pageSize)
        guard let pdf = CGContext(url as CFURL, mediaBox: &box, nil) else { return nil }

        var used: CGFloat = 0
        var pageOpen = false
        let all = [AnyView(Text(title).font(.title.bold()).padding(.bottom, 8))] + blocks
        for block in all {
            let renderer = ImageRenderer(content: block
                .frame(width: contentWidth, alignment: .leading)
                .environment(\.colorScheme, .light))
            renderer.proposedSize = ProposedViewSize(width: contentWidth, height: nil)
            renderer.render { size, draw in
                // A block taller than a page is scaled down to fit.
                let scale = size.height > contentHeight ? contentHeight / size.height : 1
                let height = size.height * scale
                if !pageOpen || used + height > contentHeight {
                    if pageOpen { pdf.endPDFPage() }
                    pdf.beginPDFPage(nil)
                    pageOpen = true
                    used = 0
                }
                pdf.saveGState()
                pdf.translateBy(x: margin, y: pageSize.height - margin - used - height)
                pdf.scaleBy(x: scale, y: scale)
                draw(pdf)
                pdf.restoreGState()
                used += height
            }
        }
        if pageOpen { pdf.endPDFPage() }
        pdf.closePDF()
        return url
    }
}

/// Steps through the list's diagrams full screen, like the crib viewer.
struct DiagramPagerView: View {
    /// Only the dances; headings and breaks have no diagram to step to.
    let entries: [SummaryEntry]
    @State var index: Int

    init(entries: [SummaryEntry], start: Int) {
        let dances = entries.filter { $0.dance != nil }
        self.entries = dances
        _index = State(initialValue: dances.firstIndex(where: { $0.id == start }) ?? 0)
    }

    var body: some View {
        FullScreenDiagramView(title: entries[index].dance?.displayName ?? "", diagram: entries[index].diagram)
            .toolbar {
                ToolbarItemGroup {
                    Button(.previousDance, systemImage: "chevron.up") { index -= 1 }
                        .disabled(index == 0)
                    Button(.nextDance, systemImage: "chevron.down") { index += 1 }
                        .disabled(index == entries.count - 1)
                }
            }
    }
}

/// A diagram filling the screen, with pinch to zoom and double-tap to reset.
struct FullScreenDiagramView: View {
    let title: String
    let diagram: DanceDetail.Diagram?
    var preloaded: PlatformImage?

    @State private var image: PlatformImage?
    @State private var failed = false
    @State private var zoom: CGFloat = 1
    @State private var committedZoom: CGFloat = 1

    var body: some View {
        GeometryReader { proxy in
            if let image {
                ScrollView([.horizontal, .vertical]) {
                    Image(platformImage: image).resizable().scaledToFit()
                        .frame(width: proxy.size.width * zoom)
                        .frame(minWidth: proxy.size.width, minHeight: proxy.size.height)
                }
                .gesture(
                    MagnifyGesture()
                        .onChanged { zoom = min(max(committedZoom * $0.magnification, 1), 6) }
                        .onEnded { _ in committedZoom = zoom }
                )
                .onTapGesture(count: 2) { withAnimation { zoom = 1; committedZoom = 1 } }
            } else if diagram == nil || failed {
                ContentUnavailableView(.noDiagram, systemImage: "square.grid.3x1.below.line.grid.1x2",
                                       description: Text(.noDiagramWarning))
            } else {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .navigationTitle(title)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        #endif
        .task(id: [diagram?.danceID, preloaded == nil ? 0 : 1]) {
            image = nil
            failed = false
            zoom = 1
            committedZoom = 1
            guard let diagram else { return }
            if let preloaded { image = preloaded; return }
            if let data = await DiagramStore.shared.imageData(for: diagram), let loaded = PlatformImage(data: data) {
                image = loaded
            } else {
                failed = true
            }
        }
    }
}
