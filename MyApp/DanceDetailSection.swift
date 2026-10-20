import Foundation

enum DanceDetailSection: String, CaseIterable, Identifiable {
    case summary
    case cribs
    case diagram
    case videos
    case recordings
    case links
    case publications

    static let orderKey = "danceDetailSectionOrder"
    static let visibilityKey = "danceDetailVisibleSections"

    static var defaultOrderStorage: String {
        allCases.map(\.rawValue).joined(separator: ",")
    }

    var id: Self { self }

    var title: String {
        switch self {
        case .summary: "Summary"
        case .cribs: "Cribs"
        case .diagram: "Diagram"
        case .videos: "Videos"
        case .recordings: "Recordings"
        case .links: "Links"
        case .publications: "Published In"
        }
    }

    static func ordered(from storage: String) -> [Self] {
        var seen = Set<Self>()
        return (storage.split(separator: ",").compactMap { Self(rawValue: String($0)) } + allCases)
            .filter { seen.insert($0).inserted }
    }

    static func visible(from storage: String) -> Set<Self> {
        Set(storage.split(separator: ",").compactMap { Self(rawValue: String($0)) })
    }

    static func storageValue(for sections: [Self]) -> String {
        sections.map(\.rawValue).joined(separator: ",")
    }
}
