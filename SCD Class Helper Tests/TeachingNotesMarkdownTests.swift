import SwiftUI
import Testing
@testable import SCD_Class_Helper

struct TeachingNotesMarkdownTests {
    private var context: Font.Context { EnvironmentValues().fontResolutionContext }

    private func roundTrip(_ markdown: String) -> String {
        TeachingNotesMarkdown.markdown(from: TeachingNotesMarkdown.attributedString(from: markdown), in: context)
    }

    @Test func roundTripsHeadingsEmphasisBulletsAndTables() {
        let markdown = """
        # Title
        ## Heading
        ### Subheading
        Plain **bold** and *italic* and ***both***
        - item one
        - **bold item**
        | Bars | Action |
        |---|---|
        | 1-2 | Turn \\* twice |
        \\# not a heading
        \\- not a bullet
        """
        #expect(roundTrip(markdown) == markdown)
    }

    @Test func bulletsDisplayAsEditorBullets() {
        let text = TeachingNotesMarkdown.attributedString(from: "- one\n* two")
        #expect(String(text.characters) == "• one\n• two")
    }

    @Test func spacedAsterisksStayLiteral() {
        let text = TeachingNotesMarkdown.attributedString(from: "5 * 3 * 2")
        #expect(String(text.characters) == "5 * 3 * 2")
    }

    @Test func emphasisKeepsSpacesOutsideMarkers() {
        var text = AttributedString("a bold word b")
        let range = text.range(of: " bold word ")!
        text[range].font = Font.body.bold()
        #expect(TeachingNotesMarkdown.markdown(from: text, in: context) == "a **bold word** b")
    }

    @Test func largerFontsBecomeHeadingsByRelativeSize() {
        var text = AttributedString("Big\nMedium\nSmall\nBody")
        text[text.range(of: "Big")!].font = .largeTitle
        text[text.range(of: "Medium")!].font = .title
        text[text.range(of: "Small")!].font = .title2
        #expect(TeachingNotesMarkdown.markdown(from: text, in: context) == "# Big\n## Medium\n### Small\nBody")
    }
}
