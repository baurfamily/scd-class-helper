import Foundation
import SwiftData
import SwiftUI

/// The kinds of list, matching the dance database.
nonisolated enum ListKind: String, CaseIterable, Identifiable, Codable {
    case function, `class`, informational, other, unknown

    var id: String { rawValue }
    var label: String { rawValue.capitalized }

    var symbol: String {
        switch self {
        case .class: "graduationcap"
        case .function: "party.popper"
        case .informational: "info.circle"
        case .other: "tag"
        case .unknown: "questionmark.circle"
        }
    }

    /// Maps the API's list type string (e.g. "Class") to a kind.
    init(apiType: String) {
        self = ListKind(rawValue: apiType.lowercased()) ?? .unknown
    }
}

/// A list the teacher is planning (usually a class): an ordered list of dances, headings and notes. is planning: an ordered list of dances, headings and notes.
@Model
final class ClassPlan {
    var name: String = ""
    var date: Date = Date.now
    var notes: String = ""
    var createdAt: Date = Date.now
    var kindRaw: String = ListKind.class.rawValue
    var presentationKey: String = ""

    var kind: ListKind {
        get { ListKind(rawValue: kindRaw) ?? .unknown }
        set { kindRaw = newValue.rawValue }
    }

    @Relationship(deleteRule: .cascade, inverse: \ClassPlanItem.plan)
    // CloudKit requires relationships to be optional; use `itemList` for the non-optional view.
    var items: [ClassPlanItem]? = []
    var itemList: [ClassPlanItem] { items ?? [] }

    init(name: String, date: Date = .now, notes: String = "", kind: ListKind = .class) {
        self.name = name
        self.kindRaw = kind.rawValue
        self.date = date
        self.notes = notes
        self.createdAt = .now
        self.presentationKey = UUID().uuidString
    }

    func ensurePresentationKey() {
        if presentationKey.isEmpty { presentationKey = UUID().uuidString }
    }

    /// An editable local copy of a public list.
    convenience init(copying list: DanceList) {
        let date = list.date.flatMap { try? Date($0, strategy: .iso8601.year().month().day()) } ?? .now
        self.init(name: list.name.decodingHTMLEntities, date: date,
                  notes: (list.notes ?? "").decodingHTMLEntities, kind: ListKind(apiType: list.type))
        for item in list.listItems {
            if let summary = item.danceSummary {
                append(ClassPlanItem(dance: summary, kind: item.kind == .extra ? .extra : item.kind == .alternative ? .alternative : .dance))
            } else if !item.title.isEmpty {
                let kind: ClassPlanItem.Kind = switch item.kind {
                case .heading: .heading
                case .step: .step
                case .formation: .formation
                case .programme: .programme
                default: .note
                }
                append(ClassPlanItem(kind: kind, text: item.title))
            }
            if let notes = item.notes, !notes.isEmpty {
                append(ClassPlanItem(kind: .note, text: notes.decodingHTMLEntities))
            }
        }
    }

    var sortedItems: [ClassPlanItem] { itemList.sorted { $0.order < $1.order } }

    func append(_ item: ClassPlanItem) {
        item.order = (itemList.map(\.order).max() ?? -1) + 1
        items = itemList + [item]
    }

    func move(from source: IndexSet, to destination: Int) {
        var sorted = sortedItems
        sorted.move(fromOffsets: source, toOffset: destination)
        for (index, item) in sorted.enumerated() { item.order = index }
    }

    func delete(at offsets: IndexSet, in context: ModelContext) {
        let sorted = sortedItems
        for index in offsets {
            sorted[index].deleteAttachedContent(in: context)
            context.delete(sorted[index])
        }
        let remaining = sorted.enumerated().filter { !offsets.contains($0.offset) }.map(\.element)
        for (index, item) in remaining.enumerated() { item.order = index }
    }
}

@Model
final class ClassPlanItem {
    enum Kind: String, Codable, CaseIterable, Identifiable {
        case dance, heading, note, extra, step, formation, programme, alternative

        var id: String { rawValue }

        /// Order shown in the Add menu.
        static let addMenu: [Kind] = [.dance, .extra, .alternative, .step, .formation, .programme, .heading, .note]

        /// Items that point at a dance in the database.
        var hasDance: Bool { self == .dance || self == .extra || self == .alternative }

        var label: String {
            switch self {
            case .dance: "Dance"
            case .alternative: "Alternative Dance"
            case .heading: "Heading"
            case .note: "Note"
            case .extra: "Extra Dance"
            case .step: "Step Practice"
            case .formation: "Formation Practice"
            case .programme: "Programme Item"
            }
        }

        var symbol: String {
            switch self {
            case .dance: "figure.dance"
            case .heading: "textformat"
            case .note: "note.text"
            case .extra: "plus.circle"
            case .alternative: "arrow.triangle.swap"
            case .step: "shoeprints.fill"
            case .formation: "square.grid.2x2"
            case .programme: "theatermasks"
            }
        }
    }

    var kind: Kind = Kind.note
    var order: Int = 0
    var text: String = ""
    var plan: ClassPlan?

    /// Stands in for a dance ID so non-dance items can have their own music, teaching notes and attachments.
    /// Negative, so it can't collide with a dance; 0 means an older item that hasn't been given one yet.
    var itemKey: Int = 0

    // Snapshot of the dance, so the plan still reads well if the database changes.
    var danceID: Int?
    var danceType: String = ""
    var danceBars: Int = 0
    var danceShape: String = ""
    var danceDevisor: String = ""
    var danceCouples: Int = 0

    init(kind: Kind, text: String, order: Int = 0) {
        self.kind = kind
        self.text = text
        self.order = order
        self.itemKey = Self.newKey()
        self.danceType = ""
        self.danceBars = 0
        self.danceShape = ""
        self.danceDevisor = ""
    }

    convenience init(dance: DanceSummary, kind: Kind = .dance) {
        self.init(kind: kind, text: dance.name)
        danceID = dance.id
        danceType = dance.type
        danceBars = dance.bars
        danceShape = dance.shape
        danceDevisor = dance.devisor
        danceCouples = dance.couples
    }

    private static func newKey() -> Int { -Int.random(in: 1...(1 << 53)) }

    /// Makes sure items from before keys existed have one before anything is attached to them.
    func ensureItemKey() {
        if itemKey == 0 { itemKey = Self.newKey() }
    }

    /// Removes the music, teaching notes and attachments that belong to this item.
    func deleteAttachedContent(in context: ModelContext) {
        guard itemKey != 0, !kind.hasDance else { return }
        let key = itemKey
        for song in (try? context.fetch(FetchDescriptor<DanceMusic>(predicate: #Predicate { $0.danceID == key }))) ?? [] { context.delete(song) }
        for note in (try? context.fetch(FetchDescriptor<DanceTeachingNote>(predicate: #Predicate { $0.danceID == key }))) ?? [] { context.delete(note) }
        for file in (try? context.fetch(FetchDescriptor<DanceAttachment>(predicate: #Predicate { $0.danceID == key }))) ?? [] { context.delete(file) }
    }

    /// A copy of a non-dance item with its own key, carrying its music, teaching notes and attachments along.
    func duplicate(in context: ModelContext) -> ClassPlanItem {
        let copy = ClassPlanItem(kind: kind, text: text)
        guard itemKey != 0, !kind.hasDance else { return copy }
        let key = itemKey, newKey = copy.itemKey
        for song in (try? context.fetch(FetchDescriptor<DanceMusic>(predicate: #Predicate { $0.danceID == key }))) ?? [] {
            let clone = DanceMusic(danceID: newKey, songID: song.songID, isLibrary: song.isLibrary, title: song.title, artistName: song.artistName, albumTitle: song.albumTitle)
            clone.createdAt = song.createdAt
            context.insert(clone)
        }
        for note in (try? context.fetch(FetchDescriptor<DanceTeachingNote>(predicate: #Predicate { $0.danceID == key }))) ?? [] {
            context.insert(DanceTeachingNote(danceID: newKey, markdown: note.markdown, richTextData: note.richTextData))
        }
        for file in (try? context.fetch(FetchDescriptor<DanceAttachment>(predicate: #Predicate { $0.danceID == key }))) ?? [] {
            context.insert(DanceAttachment(danceID: newKey, filename: file.filename, pdfData: file.pdfData, contentTypeIdentifier: file.contentTypeIdentifier, markupData: file.markupData))
        }
        return copy
    }

    /// The key music, notes and attachments are stored under: the dance's ID, or this item's own key.
    var contentKey: Int { danceID.flatMap { kind.hasDance ? $0 : nil } ?? itemKey }

    /// What the list selects when this isn't a dance, so it opens, steps and swipes like one.
    var selectionSummary: DanceSummary? {
        guard !kind.hasDance, itemKey != 0 else { return nil }
        return DanceSummary(id: itemKey, name: text, type: "", bars: 0, shape: "", devisor: "")
    }

    var danceSummary: DanceSummary? {
        guard kind.hasDance, let danceID else { return nil }
        return DanceSummary(id: danceID, name: text, type: danceType, bars: danceBars, shape: danceShape, devisor: danceDevisor, couples: danceCouples)
    }
}
