import Foundation

/// The configurable parts of a dance's detail. The summary row (always first on the main page) and
/// "Published In" (always in the Summary drill-down) aren't configurable.
///
/// Summary parts are on the main page when switched on and move to the drill-down when off.
/// The others (cribs, diagram, videos, recordings, links) are only ever on the main page, and hidden when off.
enum DanceDetailSection: String, CaseIterable, Identifiable {
    case intensity
    case details
    case formations
    case steps
    case notes
    case teachingNotes
    case attachments
    case cribs
    case diagram
    case videos
    case recordings
    case links

    static let orderKey = "danceDetailSectionOrder"
    /// Sections switched on: shown on the main page, or hidden for the pinned ones when off.
    static let visibilityKey = "danceDetailVisibleSections"

    static var defaultOrderStorage: String {
        allCases.map(\.rawValue).joined(separator: ",")
    }

    /// Everything on except the descriptive details, which start in the drill-down.
    static let teacherDefault: Set<Self> = Set(allCases).subtracting([.details, .formations, .steps])

    static var defaultVisibleStorage: String { storageValue(for: allCases.filter(teacherDefault.contains)) }

    var id: Self { self }

    /// Part of the summary: sits on the main page or in the Summary drill-down.
    var isSummaryPart: Bool {
        switch self {
        case .intensity, .notes, .teachingNotes, .attachments, .details, .formations, .steps: true
        case .cribs, .diagram, .videos, .recordings, .links: false
        }
    }

    var title: String {
        switch self {
        case .intensity: "Intensity"
        case .notes: "Notes"
        case .teachingNotes: "Teaching Notes"
        case .attachments: "Attachments"
        case .cribs: "Cribs"
        case .diagram: "Diagram"
        case .videos: "Videos"
        case .recordings: "Recordings"
        case .links: "Links"
        case .details: "Details"
        case .formations: "Formations"
        case .steps: "Steps"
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
