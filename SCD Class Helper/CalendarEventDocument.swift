import Foundation
import SwiftUI
import UniformTypeIdentifiers

nonisolated struct CalendarEventDocument: FileDocument {
    static let contentType = UTType(filenameExtension: "ics") ?? .data
    static var readableContentTypes: [UTType] { [contentType] }

    let contents: Data

    init(title: String, date: Date, description: String, identifier: UUID = UUID(), timestamp: Date = .now) {
        contents = Data(CalendarEventExport.ics(
            title: title,
            date: date,
            description: description,
            identifier: identifier,
            timestamp: timestamp
        ).utf8)
    }

    init(configuration: ReadConfiguration) throws {
        guard let contents = configuration.file.regularFileContents else {
            throw CocoaError(.fileReadCorruptFile)
        }
        self.contents = contents
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: contents)
    }
}

import EventKit
#if os(macOS)
import AppKit
#else
import EventKitUI
import UIKit
#endif

/// Adds an all-day event to Calendar: the system "new event" sheet (with calendar picker) on iOS,
/// a direct save to the default calendar on macOS.
@MainActor
enum CalendarEventPresenter {
    private static let store = EKEventStore()
    #if !os(macOS)
    private static let editDelegate = EditDelegate()
    #endif

    static func present(title: String, date: Date, description: String) {
        #if os(macOS)
        Task { await save(title: title, date: date, description: description) }
        #else
        let event = makeEvent(title: title, date: date, description: description)
        guard let root = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene })
            .flatMap(\.windows).first(where: \.isKeyWindow)?.rootViewController else { return }
        var top = root
        while let presented = top.presentedViewController { top = presented }
        let controller = EKEventEditViewController()
        controller.eventStore = store
        controller.event = event
        controller.editViewDelegate = editDelegate
        top.present(controller, animated: true)
        #endif
    }

    private static func makeEvent(title: String, date: Date, description: String) -> EKEvent {
        let event = EKEvent(eventStore: store)
        event.title = title
        event.notes = description
        event.isAllDay = true
        let day = Calendar.current.startOfDay(for: date)
        event.startDate = day
        event.endDate = day
        event.calendar = store.defaultCalendarForNewEvents
        return event
    }

    #if os(macOS)
    private static func save(title: String, date: Date, description: String) async {
        do {
            guard try await store.requestWriteOnlyAccessToEvents() else {
                return show("Calendar access is turned off. Allow it in System Settings > Privacy & Security > Calendars.")
            }
            try store.save(makeEvent(title: title, date: date, description: description), span: .thisEvent)
            show("Added “\(title)” to your calendar.")
        } catch {
            show("Couldn't add to Calendar: \(error.localizedDescription)")
        }
    }

    private static func show(_ message: String) {
        let alert = NSAlert()
        alert.messageText = message
        alert.runModal()
    }
    #else
    private final class EditDelegate: NSObject, EKEventEditViewDelegate {
        func eventEditViewController(_ controller: EKEventEditViewController, didCompleteWith action: EKEventEditViewAction) {
            controller.dismiss(animated: true)
        }
    }
    #endif
}

nonisolated enum CalendarEventExport {
    static func ics(title: String, date: Date, description: String, identifier: UUID, timestamp: Date) -> String {
        let start = Calendar.current.startOfDay(for: date)
        let end = Calendar.current.date(byAdding: .day, value: 1, to: start) ?? start
        let startDate = dateString(start)
        let endDate = dateString(end)
        let stamp = timestampString(timestamp)
        let lines = [
            "BEGIN:VCALENDAR",
            "VERSION:2.0",
            "PRODID:-//SCD Class Helper//EN",
            "CALSCALE:GREGORIAN",
            "BEGIN:VEVENT",
            "UID:\(identifier.uuidString)@scd-class-helper",
            "DTSTAMP:\(stamp)",
            "DTSTART;VALUE=DATE:\(startDate)",
            "DTEND;VALUE=DATE:\(endDate)",
            "SUMMARY:\(escape(title))",
            "DESCRIPTION:\(escape(description))",
            "END:VEVENT",
            "END:VCALENDAR"
        ]
        return lines.map(fold).joined(separator: "\r\n") + "\r\n"
    }

    private static func escape(_ value: String) -> String {
        value.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\r\n", with: "\\n")
            .replacingOccurrences(of: "\n", with: "\\n")
            .replacingOccurrences(of: "\r", with: "\\n")
            .replacingOccurrences(of: ";", with: "\\;")
            .replacingOccurrences(of: ",", with: "\\,")
    }

    private static func dateString(_ date: Date) -> String {
        let components = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d%02d%02d", components.year ?? 0, components.month ?? 0, components.day ?? 0)
    }

    private static func fold(_ line: String) -> String {
        var folded = ""
        var byteCount = 0
        for character in line {
            let value = String(character)
            let size = value.utf8.count
            if byteCount + size > 75 {
                folded += "\r\n "
                byteCount = 1
            }
            folded += value
            byteCount += size
        }
        return folded
    }

    private static func timestampString(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyyMMdd'T'HHmmss'Z'"
        return formatter.string(from: date)
    }
}
