import Foundation

/// A row from the `/list` endpoint.
nonisolated struct DanceListSummary: Codable, Identifiable, Hashable {
    let id: Int
    let name: String
    let owner: String
    let ownerFullname: String?
    let type: String
    let date: String?
    let itemCount: Int

    enum CodingKeys: String, CodingKey {
        case id, name, owner, type, date
        case ownerFullname = "owner_fullname"
        case itemCount = "item_count"
    }
}

nonisolated struct DanceListPage: Codable {
    let items: [DanceListSummary]
    let count: Int?
}

nonisolated struct DanceList: Codable, Identifiable, Hashable {
    let id: Int
    let name: String
    let owner: String
    let ownerFullname: String?
    let type: String
    let date: String?
    let notes: String?
    let timeBase: String?
    let items: [DanceListItem]

    enum CodingKeys: String, CodingKey {
        case id, name, owner, type, date, notes, items
        case ownerFullname = "owner_fullname"
        case timeBase = "time_base"
    }

    /// Items on the actual list, excluding the "scratch space".
    var listItems: [DanceListItem] { items.filter { !$0.scratch } }
}

nonisolated struct DanceListItem: Codable, Identifiable, Hashable {
    let id: Int
    let number: Int
    let type: String
    let description: String?
    let dance: Dance?
    let notes: String?
    let scratch: Bool
    let time: Int
    let recordings: [Recording]

    var kind: Kind { Kind(rawValue: type) ?? .other }

    enum Kind: String {
        case dance = "D", extra = "X", alternative = "A", step = "S", formation = "F"
        case programme = "P", heading = "H", other = "O"

        /// Bold lead-in for dances that aren't part of the main run.
        var prefix: String? {
            switch self {
            case .extra: "Extra"
            case .alternative: "Alternative"
            default: nil
            }
        }

        var symbol: String {
            switch self {
            case .dance: "figure.dance"
            case .extra: "plus.circle"
            case .alternative: "arrow.triangle.swap"
            case .step: "shoeprints.fill"
            case .formation: "square.grid.2x2"
            case .programme: "theatermasks"
            case .heading: "textformat"
            case .other: "note.text"
            }
        }

        var label: String {
            switch self {
            case .dance: "Dance"
            case .extra: "Extra"
            case .alternative: "Alternative"
            case .step: "Step Practice"
            case .formation: "Formation Practice"
            case .programme: "Programme Item"
            case .heading: "Heading"
            case .other: "Other"
            }
        }
    }

    /// Main text to show for the row.
    var title: String {
        if let dance { return dance.displayname.decodingHTMLEntities }
        return (description ?? "").decodingHTMLEntities
    }
}

nonisolated struct Dance: Codable, Hashable {
    let id: Int
    let name: String
    let displayname: String
    let type: String?
    let set: String?
    let source: String?
}

nonisolated struct Recording: Codable, Identifiable, Hashable {
    let id: Int
    let name: String
    let artist: String?
    let album: String?
    let type: String?
}

nonisolated enum DanceListType: String, CaseIterable, Identifiable {
    case any, function, `class`, informational, other, unknown

    var id: String { rawValue }
    var label: String { self == .any ? "Any Type" : rawValue.capitalized }
}

extension String {
    /// The API may return characters escaped as HTML entities.
    nonisolated var decodingHTMLEntities: String {
        guard contains("&") else { return self }
        var result = self
        let named = ["&lt;": "<", "&gt;": ">", "&quot;": "\"", "&apos;": "'", "&#39;": "'", "&nbsp;": " "]
        for (entity, value) in named { result = result.replacingOccurrences(of: entity, with: value) }

        let pattern = /&#(x?)([0-9A-Fa-f]+);/
        result = result.replacing(pattern) { match in
            let radix = match.output.1.isEmpty ? 10 : 16
            guard let code = UInt32(match.output.2, radix: radix), let scalar = Unicode.Scalar(code) else {
                return String(match.output.0)
            }
            return String(Character(scalar))
        }
        return result.replacingOccurrences(of: "&amp;", with: "&")
    }
}
