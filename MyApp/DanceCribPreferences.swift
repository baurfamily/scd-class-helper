import Foundation

nonisolated struct DanceCribSource: Identifiable, Hashable {
    let id: Int
    let name: String
    let cribCount: Int
}

nonisolated struct DanceDiagramSource: Identifiable, Hashable {
    let id: Int
    let name: String
    let diagramCount: Int
}

nonisolated enum DanceCribPreferences {
    static let orderKey = "danceCribSourceOrder"
    static let excludedKey = "danceCribExcludedSources"

    struct OrderedCrib: Identifiable {
        let index: Int
        let crib: DanceDetail.Crib

        var id: Int { crib.id }
    }

    nonisolated enum DanceDiagramPreferences {
        static let orderKey = "danceDiagramSourceOrder"
        static let excludedKey = "danceDiagramExcludedSources"
        static let keithRoseSourceID = 1

        static func orderedSources(_ sources: [DanceDiagramSource], from storage: String) -> [DanceDiagramSource] {
            let byID = Dictionary(uniqueKeysWithValues: sources.map { ($0.id, $0) })
            var seen = Set<Int>()
            let stored = storage.split(separator: ",").compactMap { Int($0) }
                .compactMap { id -> DanceDiagramSource? in
                    guard seen.insert(id).inserted else { return nil }
                    return byID[id]
                }
            let remaining = sources.filter { seen.insert($0.id).inserted }
                .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
            return stored + remaining
        }

        static func excludedSourceIDs(from storage: String) -> Set<Int> {
            Set(storage.split(separator: ",").compactMap { Int($0) })
        }

        static func storageValue(for sourceIDs: [Int]) -> String {
            sourceIDs.map(String.init).joined(separator: ",")
        }
    }

    static func orderedSources(_ sources: [DanceCribSource], from storage: String) -> [DanceCribSource] {
        let byID = Dictionary(uniqueKeysWithValues: sources.map { ($0.id, $0) })
        var seen = Set<Int>()
        let stored = storage.split(separator: ",").compactMap { Int($0) }
            .compactMap { id -> DanceCribSource? in
                guard seen.insert(id).inserted else { return nil }
                return byID[id]
            }
        let remaining = sources.filter { seen.insert($0.id).inserted }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        return stored + remaining
    }

    static func excludedSourceIDs(from storage: String) -> Set<Int> {
        Set(storage.split(separator: ",").compactMap { Int($0) })
    }

    static func storageValue(for sourceIDs: [Int]) -> String {
        sourceIDs.map(String.init).joined(separator: ",")
    }

    static func orderedCribs(
        _ cribs: [DanceDetail.Crib],
        order: String,
        excluded: Set<Int>
    ) -> [OrderedCrib] {
        let ranks = Dictionary(
            uniqueKeysWithValues: orderedSourceIDs(from: order).enumerated().map { ($0.element, $0.offset) }
        )
        return cribs.enumerated()
            .filter { !excluded.contains($0.element.sourceID) }
            .map { OrderedCrib(index: $0.offset, crib: $0.element) }
            .sorted {
                let leftRank = ranks[$0.crib.sourceID] ?? Int.max
                let rightRank = ranks[$1.crib.sourceID] ?? Int.max
                return leftRank == rightRank ? $0.index < $1.index : leftRank < rightRank
            }
    }

    private static func orderedSourceIDs(from storage: String) -> [Int] {
        var seen = Set<Int>()
        return storage.split(separator: ",").compactMap { Int($0) }.filter { seen.insert($0).inserted }
    }
}
