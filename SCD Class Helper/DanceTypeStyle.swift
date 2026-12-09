import SwiftUI

/// The informal colour convention for dance types: green jigs, red reels, blue strathspeys, purple medleys.
extension DanceSummary {
    var typeColor: Color? {
        switch kind {
        case .reel: .red
        case .jig: .green
        case .strathspey: .blue
        case .medley: .purple
        case .other(let name): ["Hornpipe": .red, "Waltz": .orange, "March": .orange, "3/4": .orange][name]
        case .unknown: nil
        }
    }

    /// The title with the type letter tinted, e.g. "Findlays' Jig, The (J)".
    var styledTitle: Text {
        guard !typeCode.isEmpty else { return Text(displayName) }
        let letter = Text(" (\(typeCode))")
        return Text("\(displayName)\(typeColor.map { letter.foregroundStyle($0) } ?? letter)")
    }
}

extension View {
    /// An accent-tinted row background that stays legible in light and dark mode.
    func selectionHighlight(_ isSelected: Bool) -> some View {
        listRowBackground(Group {
            if isSelected {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color.accentColor.opacity(0.3))
            } else {
                Color.clear
            }
        })
    }

    /// A slim bar down the leading edge in the dance's type colour.
    func danceTypeStripe(_ dance: DanceSummary) -> some View {
        padding(.leading, 12)
            .overlay(alignment: .leading) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(dance.typeColor ?? .secondary.opacity(0.3))
                    .frame(width: 4)
            }
    }
}
