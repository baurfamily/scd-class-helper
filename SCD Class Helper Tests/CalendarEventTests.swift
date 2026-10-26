import Foundation
import Testing
@testable import SCD_Class_Helper

struct CalendarEventTests {
    @Test func eventUsesAllDayRangeAndEscapesText() throws {
        let date = try #require(Calendar.current.date(from: DateComponents(year: 2026, month: 6, day: 15)))
        let event = CalendarEventExport.ics(
            title: "Class, One",
            date: date,
            description: "First line\nSecond; line",
            identifier: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!,
            timestamp: date
        )

        #expect(event.contains("DTSTART;VALUE=DATE:20260615"))
        #expect(event.contains("DTEND;VALUE=DATE:20260616"))
        #expect(event.contains("SUMMARY:Class\\, One"))
        #expect(event.contains("DESCRIPTION:First line\\nSecond\\; line"))
        #expect(event.hasSuffix("END:VCALENDAR\r\n"))
    }

    @Test func longUtf8LinesAreFoldedWithoutSplittingCharacters() {
        let event = CalendarEventExport.ics(
            title: String(repeating: "踊", count: 40),
            date: .now,
            description: "",
            identifier: UUID(),
            timestamp: .now
        )
        #expect(event.components(separatedBy: "\r\n").allSatisfy { $0.utf8.count <= 75 })
    }
}
