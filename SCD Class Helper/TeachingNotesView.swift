import SwiftUI

/// A block of teaching-notes markdown: either prose or a GitHub-style table.
enum TeachingNotesBlock: Equatable {
    case text(String)
    case table(header: [String], rows: [[String]])

    /// Splits markdown into prose and pipe-table blocks.
    static func parse(_ markdown: String) -> [TeachingNotesBlock] {
        let lines = markdown.components(separatedBy: .newlines)
        var blocks: [TeachingNotesBlock] = []
        var textLines: [String] = []
        var index = 0

        func flushText() {
            let text = textLines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            if !text.isEmpty { blocks.append(.text(text)) }
            textLines = []
        }

        while index < lines.count {
            if index + 1 < lines.count,
               lines[index].contains("|"),
               isSeparator(lines[index + 1]) {
                let header = cells(of: lines[index])
                var rows: [[String]] = []
                var next = index + 2
                while next < lines.count, lines[next].contains("|") {
                    var row = cells(of: lines[next])
                    if row.count < header.count {
                        row += Array(repeating: "", count: header.count - row.count)
                    }
                    rows.append(Array(row.prefix(header.count)))
                    next += 1
                }
                flushText()
                blocks.append(.table(header: header, rows: rows))
                index = next
            } else {
                textLines.append(lines[index])
                index += 1
            }
        }
        flushText()
        return blocks
    }

    private static func cells(of line: String) -> [String] {
        var trimmed = line.trimmingCharacters(in: .whitespaces)
        if trimmed.hasPrefix("|") { trimmed.removeFirst() }
        if trimmed.hasSuffix("|") { trimmed.removeLast() }
        return trimmed.components(separatedBy: "|").map { $0.trimmingCharacters(in: .whitespaces) }
    }

    private static func isSeparator(_ line: String) -> Bool {
        // Smart punctuation may have turned hyphens into en/em dashes or minus signs.
        let normalized = line.map { "—–−‐‑".contains($0) ? "-" : $0 }
        guard normalized.contains("-") else { return false }
        let allowed = Set("|-: \t")
        let text = String(normalized)
        return text.allSatisfy { allowed.contains($0) } && cells(of: text).allSatisfy { !$0.isEmpty }
    }
}

/// A value copy of a note's stored text, usable as an `Equatable` task key.
struct TeachingNotesContent: Equatable {
    var markdown: String
    var richTextData: Data

    init(note: DanceTeachingNote) {
        markdown = note.markdown
        richTextData = note.richTextData
    }

    var isMarkdown: Bool { richTextData.isEmpty }
}

/// Renders teaching notes, including markdown tables, which `Text` can't display.
struct TeachingNotesView: View {
    let content: TeachingNotesContent?
    var fonts: TeachingNotesMarkdown.Fonts = .standard

    init(note: DanceTeachingNote?, fonts: TeachingNotesMarkdown.Fonts = .standard) {
        self.content = note.map { TeachingNotesContent(note: $0) }
        self.fonts = fonts
    }

    init(content: TeachingNotesContent?, fonts: TeachingNotesMarkdown.Fonts = .standard) {
        self.content = content
        self.fonts = fonts
    }

    private enum Piece {
        case text(AttributedString)
        case table(header: [String], rows: [[String]])
    }

    var body: some View {
        let pieces = pieces()
        let tableFont = dominantFont()
        VStack(alignment: .leading, spacing: 12) {
            ForEach(Array(pieces.enumerated()), id: \.offset) { _, piece in
                switch piece {
                case .text(let text):
                    Text(text)
                        .frame(maxWidth: .infinity, alignment: .leading)
                case .table(let header, let rows):
                    table(header: header, rows: rows, font: tableFont)
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    /// Rich-text notes carry explicit font sizes, so tables borrow the font of the most common run
    /// to match the surrounding prose.
    private func dominantFont() -> Font {
        guard let content, !content.isMarkdown else { return fonts.body }
        let attributed = TeachingNotesText.attributedString(from: content)
        var counts: [(font: Font, count: Int)] = []
        for run in attributed.runs {
            guard let font = run.font else { continue }
            counts.append((font, attributed[run.range].characters.count))
        }
        return counts.max { $0.count < $1.count }?.font ?? .body
    }

    /// The editor stores notes as rich text, so tables are detected in the plain text and
    /// the surrounding prose keeps its formatting.
    private func pieces() -> [Piece] {
        guard let content else { return [] }
        let attributed = TeachingNotesText.attributedString(from: content, fonts: fonts)
        let isMarkdown = content.isMarkdown
        let plain = isMarkdown ? content.markdown : String(attributed.characters)
        let blocks = TeachingNotesBlock.parse(plain)
        guard blocks.contains(where: { if case .table = $0 { true } else { false } }) else {
            return [.text(attributed)]
        }

        var result: [Piece] = []
        var cursor = plain.startIndex
        for block in blocks {
            switch block {
            case .table(let header, let rows):
                result.append(.table(header: header, rows: rows))
            case .text(let text):
                guard let range = plain.range(of: text, range: cursor..<plain.endIndex) else {
                    result.append(.text(AttributedString(text)))
                    continue
                }
                cursor = range.upperBound
                if isMarkdown {
                    result.append(.text(TeachingNotesMarkdown.attributedString(from: text, fonts: fonts)))
                } else {
                    let start = attributed.index(attributed.startIndex, offsetByCharacters: plain.distance(from: plain.startIndex, to: range.lowerBound))
                    let end = attributed.index(start, offsetByCharacters: text.count)
                    result.append(.text(AttributedString(attributed[start..<end])))
                }
            }
        }
        return result
    }

    private func table(header: [String], rows: [[String]], font: Font) -> some View {
        // Short leading columns (e.g. bar numbers) keep their natural width; the rest wrap.
        let compact = header.indices.map { column in
            column < header.count - 1
                && ([header] + rows).allSatisfy { $0.indices.contains(column) ? $0[column].count <= 12 : true }
        }
        return Grid(alignment: .topLeading, horizontalSpacing: 12, verticalSpacing: 6) {
            GridRow {
                ForEach(Array(header.enumerated()), id: \.offset) { column, cell in
                    cellText(cell, font: font.bold(), compact: compact[column])
                }
            }
            Divider()
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                GridRow {
                    ForEach(Array(row.enumerated()), id: \.offset) { column, cell in
                        cellText(cell, font: font, compact: compact[column])
                    }
                }
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 6))
    }

    @ViewBuilder
    private func cellText(_ cell: String, font: Font, compact: Bool) -> some View {
        let text = Text(TeachingNotesMarkdown.inlineAttributedString(from: cell, base: font))
        if compact {
            text.fixedSize(horizontal: true, vertical: false)
        } else {
            text.fixedSize(horizontal: false, vertical: true)
        }
    }
}
