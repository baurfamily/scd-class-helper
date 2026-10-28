import SwiftUI

/// Converts between the editor's styled text and the markdown stored with teaching notes.
///
/// Headings map to `#`, `##` and `###` by relative point size, so the stored text carries no
/// absolute sizes and can be restyled later.
enum TeachingNotesMarkdown {
    private static let bullet = "• "

    private struct Style: Equatable {
        var bold: Bool
        var italic: Bool
    }

    private struct StyledCharacter {
        var character: Character
        var style: Style
        var size: CGFloat
    }

    // MARK: - Styled text to markdown

    static func markdown(from text: AttributedString, in context: Font.Context) -> String {
        var lines: [[StyledCharacter]] = [[]]
        for run in text.runs {
            let resolved = (run.font ?? .body).resolve(in: context)
            let style = Style(bold: resolved.isBold, italic: resolved.isItalic)
            for character in text[run.range].characters {
                if character == "\n" {
                    lines.append([])
                } else {
                    lines[lines.count - 1].append(StyledCharacter(character: character, style: style, size: resolved.pointSize))
                }
            }
        }
        let thresholds = [Font.largeTitle, .title, .title2].map { CGFloat($0.resolve(in: context).pointSize) - 0.5 }
        return lines.map { serialize($0, headingThresholds: thresholds) }.joined(separator: "\n")
    }

    private static func serialize(_ line: [StyledCharacter], headingThresholds: [CGFloat]) -> String {
        var line = line
        var prefix = ""
        if line.count >= 2, line[0].character == "•", line[1].character == " " {
            line.removeFirst(2)
            prefix = "- "
        } else if let size = line.filter({ !$0.character.isWhitespace }).map(\.size).max(),
                  let level = headingThresholds.firstIndex(where: { size >= $0 }) {
            prefix = String(repeating: "#", count: level + 1) + " "
        }

        var body = ""
        var index = 0
        while index < line.count {
            let style = line[index].style
            var end = index
            while end < line.count, line[end].style == style { end += 1 }
            body += wrap(String(line[index..<end].map(\.character)), in: style)
            index = end
        }
        if prefix.isEmpty, body.hasPrefix("#") || body.hasPrefix("- ") {
            body = "\\" + body
        }
        return prefix + body
    }

    private static func wrap(_ text: String, in style: Style) -> String {
        let marker = style.bold && style.italic ? "***" : style.bold ? "**" : style.italic ? "*" : ""
        guard !marker.isEmpty,
              let start = text.firstIndex(where: { !$0.isWhitespace }),
              let last = text.lastIndex(where: { !$0.isWhitespace }) else {
            return escape(text)
        }
        // Markers hugging whitespace aren't valid emphasis, so keep spaces outside them.
        let end = text.index(after: last)
        return escape(String(text[..<start])) + marker + escape(String(text[start..<end])) + marker + escape(String(text[end...]))
    }

    private static func escape(_ text: String) -> String {
        text.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "*", with: "\\*")
    }

    // MARK: - Markdown to styled text

    /// Fonts used when rendering markdown, so different screens can size notes differently.
    struct Fonts {
        var body: Font
        var heading1: Font
        var heading2: Font
        var heading3: Font

        static let standard = Fonts(body: .body, heading1: .largeTitle, heading2: .title, heading3: .title2)
        static let summary = Fonts(body: .callout, heading1: .title2, heading2: .title3, heading3: .headline)

        static func scaled(bodySize: CGFloat) -> Fonts {
            Fonts(
                body: .system(size: bodySize),
                heading1: .system(size: bodySize * 2),
                heading2: .system(size: bodySize * 1.65),
                heading3: .system(size: bodySize * 1.3)
            )
        }
    }

    static func attributedString(from markdown: String, fonts: Fonts = .standard) -> AttributedString {
        var result = AttributedString()
        let lines = markdown.components(separatedBy: .newlines)
        for (index, line) in lines.enumerated() {
            result.append(parse(line: line, fonts: fonts))
            if index < lines.count - 1 {
                var newline = AttributedString("\n")
                newline.font = fonts.body
                result.append(newline)
            }
        }
        return result
    }

    /// Inline emphasis only (no headings or bullets), for content such as table cells.
    static func inlineAttributedString(from text: String, base: Font = .body) -> AttributedString {
        parseInline(Substring(text), base: base, prefix: "")
    }

    private static func parse(line: String, fonts: Fonts) -> AttributedString {
        var characters = Substring(line)
        var base = fonts.body
        var prefix = ""

        let hashes = characters.prefix { $0 == "#" }.count
        if (1...6).contains(hashes), characters.dropFirst(hashes).first == " " {
            characters = characters.dropFirst(hashes + 1)
            base = hashes == 1 ? fonts.heading1 : hashes == 2 ? fonts.heading2 : fonts.heading3
        } else if characters.hasPrefix("- ") || characters.hasPrefix("* ") {
            characters = characters.dropFirst(2)
            prefix = bullet
        }
        return parseInline(characters, base: base, prefix: prefix)
    }

    private static func parseInline(_ characters: Substring, base: Font, prefix: String) -> AttributedString {
        var result = AttributedString()
        var bold = false
        var italic = false
        var buffer = ""

        func flush() {
            guard !buffer.isEmpty else { return }
            var piece = AttributedString(buffer)
            var font = base
            if bold { font = font.bold() }
            if italic { font = font.italic() }
            piece.font = font
            result.append(piece)
            buffer = ""
        }

        buffer = prefix
        flush()

        let text = Array(characters)
        var index = 0
        while index < text.count {
            let character = text[index]
            if character == "\\", index + 1 < text.count, "*\\#-".contains(text[index + 1]) {
                buffer.append(text[index + 1])
                index += 2
            } else if character == "*" {
                var count = 0
                while index + count < text.count, text[index + count] == "*" { count += 1 }
                let isClosing = bold || italic
                let isMarker = isClosing
                    ? index > 0 && !text[index - 1].isWhitespace
                    : index + count < text.count && !text[index + count].isWhitespace
                if isMarker {
                    flush()
                    if (count / 2) % 2 == 1 { bold.toggle() }
                    if count % 2 == 1 { italic.toggle() }
                } else {
                    buffer.append(String(repeating: "*", count: count))
                }
                index += count
            } else {
                buffer.append(character)
                index += 1
            }
        }
        flush()
        return result
    }
}
