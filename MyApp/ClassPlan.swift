import Foundation
import SwiftData
import SwiftUI

/// A class the teacher is planning: an ordered list of dances, headings and notes.
@Model
final class ClassPlan {
    var name: String
    var date: Date
    var notes: String
    var createdAt: Date

    @Relationship(deleteRule: .cascade, inverse: \ClassPlanItem.plan)
    var items: [ClassPlanItem] = []

    init(name: String, date: Date = .now, notes: String = "") {
        self.name = name
        self.date = date
        self.notes = notes
        self.createdAt = .now
    }

    var sortedItems: [ClassPlanItem] { items.sorted { $0.order < $1.order } }

    func append(_ item: ClassPlanItem) {
        item.order = (items.map(\.order).max() ?? -1) + 1
        items.append(item)
    }

    func move(from source: IndexSet, to destination: Int) {
        var sorted = sortedItems
        sorted.move(fromOffsets: source, toOffset: destination)
        for (index, item) in sorted.enumerated() { item.order = index }
    }

    func delete(at offsets: IndexSet, in context: ModelContext) {
        let sorted = sortedItems
        for index in offsets { context.delete(sorted[index]) }
        let remaining = sorted.enumerated().filter { !offsets.contains($0.offset) }.map(\.element)
        for (index, item) in remaining.enumerated() { item.order = index }
    }
}

@Model
final class ClassPlanItem {
    enum Kind: String, Codable {
        case dance, heading, note
    }

    var kind: Kind
    var order: Int
    var text: String
    var plan: ClassPlan?

    // Snapshot of the dance, so the plan still reads well if the database changes.
    var danceID: Int?
    var danceType: String
    var danceBars: Int
    var danceShape: String
    var danceDevisor: String

    init(kind: Kind, text: String, order: Int = 0) {
        self.kind = kind
        self.text = text
        self.order = order
        self.danceType = ""
        self.danceBars = 0
        self.danceShape = ""
        self.danceDevisor = ""
    }

    convenience init(dance: DanceSummary) {
        self.init(kind: .dance, text: dance.name)
        danceID = dance.id
        danceType = dance.type
        danceBars = dance.bars
        danceShape = dance.shape
        danceDevisor = dance.devisor
    }

    var danceSummary: DanceSummary? {
        guard kind == .dance, let danceID else { return nil }
        return DanceSummary(id: danceID, name: text, type: danceType, bars: danceBars, shape: danceShape, devisor: danceDevisor)
    }
}
