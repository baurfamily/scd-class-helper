import Foundation
import Testing
@testable import SCD_Class_Helper

struct TeachingNotesTableTests {
    @Test func splitsProseAndTable() {
        let markdown = """
        Intro text

        | Bars | Move |
        |------|:----:|
        | 1-8 | Circle |
        | 9-16 |

        Outro
        """
        #expect(TeachingNotesBlock.parse(markdown) == [
            .text("Intro text"),
            .table(header: ["Bars", "Move"], rows: [["1-8", "Circle"], ["9-16", ""]]),
            .text("Outro"),
        ])
    }

    @Test func smartPunctuationSeparatorStillMakesTable() {
        let markdown = "| Bars | Action |\n|—-|—-|\n| 1-2 | Turn |\n| 3–4 | Cross |"
        #expect(TeachingNotesBlock.parse(markdown) == [
            .table(header: ["Bars", "Action"], rows: [["1-2", "Turn"], ["3–4", "Cross"]]),
        ])
    }

    @Test func pipeWithoutSeparatorStaysText() {
        #expect(TeachingNotesBlock.parse("a | b") == [.text("a | b")])
    }
}
