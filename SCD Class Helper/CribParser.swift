import Foundation

/// A crib broken into bar ranges and instructions, for showing as a two-column table.
nonisolated struct ParsedCrib {
    struct Row: Identifiable {
        let id: Int
        let bars: String
        let lines: [String]
    }

    let rows: [Row]
    let footnote: String

    /// Returns nil when the text doesn't look like a bar-by-bar crib.
    init?(text: String, totalBars: Int) {
        let withHeader = #/^\s*(\d+)\s*[–—-]\s*(\d*)\s*::?\s*(.*)$/#
        let headerOnly = #/^\s*(\d+)\s*[–—-]\s*(\d*)\s*()$/#

        struct Draft { var start: Int; var end: Int?; var lines: [String] }
        var drafts: [Draft] = []
        var footLines: [String] = []
        var inRow = false

        for rawLine in text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init) {
            var line = rawLine.replacingOccurrences(of: "**", with: "").trimmingCharacters(in: .whitespaces)
            if line == "{{explanation}}" { continue }

            let header = line.wholeMatch(of: withHeader).map { ($0.output.1, $0.output.2, $0.output.3) }
                ?? line.wholeMatch(of: headerOnly).map { ($0.output.1, $0.output.2, $0.output.3) }
            if let (start, end, rest) = header {
                drafts.append(Draft(start: Int(start) ?? 0, end: Int(end), lines: []))
                inRow = true
                let first = rest.trimmingCharacters(in: .whitespaces)
                if !first.isEmpty { drafts[drafts.count - 1].lines.append(first) }
                continue
            }
            if line.isEmpty {
                inRow = false
                continue
            }
            if line.hasPrefix(":") { line = String(line.dropFirst()).trimmingCharacters(in: .whitespaces) }
            guard !line.isEmpty else { continue }

            if inRow, !drafts.isEmpty {
                if line.hasPrefix("_while_") || drafts[drafts.count - 1].lines.isEmpty {
                    drafts[drafts.count - 1].lines.append(line.replacingOccurrences(of: "_while_", with: "while"))
                } else if line.hasPrefix("while ") {
                    drafts[drafts.count - 1].lines.append(line)
                } else {
                    drafts[drafts.count - 1].lines[drafts[drafts.count - 1].lines.count - 1] += " " + line
                }
            } else if !drafts.isEmpty {
                footLines.append(line)
            }
        }

        guard drafts.count >= 2 else { return nil }
        rows = drafts.enumerated().map { index, draft in
            let end = draft.end ?? (index + 1 < drafts.count ? drafts[index + 1].start - 1 : totalBars)
            let bars = end > draft.start ? "\(draft.start)–\(end)" : (end == draft.start ? "\(draft.start)" : "\(draft.start)–")
            return Row(id: index, bars: bars, lines: draft.lines)
        }
        footnote = footLines.joined(separator: " ")
    }
}
