import Foundation

/// Builds the plain-text body used to share a list (e.g. by email) with the people coming to class.
nonisolated struct ListShare {
    struct Entry {
        enum Kind { case dance, heading, other }
        var kind: Kind
        var title: String
        /// e.g. "Reel", "Strathspey"; empty when unknown.
        var typeName = ""
        /// e.g. "R32 3/4L".
        var format = ""
        var prefix: String?
        var danceID: Int?
        /// What a non-dance item is, e.g. "Step Practice".
        var label = ""
    }

    let name: String
    let subtitle: String
    let notes: String
    let entries: [Entry]
    /// The list's own page on the server, when it has one.
    var listURL: URL?

    static func danceURL(id: Int) -> URL? { URL(string: "https://my.strathspey.org/dd/dance/\(id)/") }
    static func listURL(id: Int) -> URL? { URL(string: "https://my.strathspey.org/dd/list/\(id)/") }

    var subject: String { name }

    /// Whether the list has anything besides dances to include.
    var hasNonDanceItems: Bool { entries.contains { $0.kind != .dance } }

    /// Whether the list has extra or alternative dances.
    var hasExtras: Bool { entries.contains { $0.kind == .dance && $0.prefix != nil } }

    /// IDs of the dances that would be shared.
    func danceIDs(includingExtras: Bool) -> [Int] {
        entries.compactMap { entry in
            guard entry.kind == .dance, includingExtras || entry.prefix == nil else { return nil }
            return entry.danceID
        }
    }

    /// Blocks of text are separated by blank lines; URLs sit on their own line so mail apps make them tappable.
    func body(includingNonDance: Bool, includingExtras: Bool = true) -> String {
        var blocks = [[name, subtitle].filter { !$0.isEmpty }.joined(separator: "\n")]
        if !notes.isEmpty { blocks.append(notes) }
        var number = 0
        for entry in entries {
            switch entry.kind {
            case .heading:
                if includingNonDance, !entry.title.isEmpty { blocks.append(entry.title.uppercased()) }
            case .dance:
                if entry.prefix != nil && !includingExtras { continue }
                var line: String
                if let prefix = entry.prefix {
                    line = "\(prefix): \(entry.title)"
                } else {
                    number += 1
                    line = "\(number). \(entry.title)"
                }
                let type = [entry.typeName, entry.format].filter { !$0.isEmpty }.joined(separator: " – ")
                if !type.isEmpty { line += " (\(type))" }
                if let id = entry.danceID, let url = Self.danceURL(id: id) { line += "\n\(url.absoluteString)" }
                blocks.append(line)
            case .other:
                guard includingNonDance, !entry.title.isEmpty else { continue }
                blocks.append(entry.label.isEmpty ? entry.title : "\(entry.label)\n\(entry.title)")
            }
        }
        if let listURL { blocks.append("Full list:\n\(listURL.absoluteString)") }
        return blocks.joined(separator: "\n\n")
    }
}

extension DanceKind {
    /// A readable name for sharing, e.g. "Reel"; empty when the type is unknown.
    nonisolated var fullName: String {
        switch self {
        case .reel: "Reel"
        case .jig: "Jig"
        case .strathspey: "Strathspey"
        case .medley: "Medley"
        case .other(let name): name
        case .unknown: ""
        }
    }
}

extension ListShare {
    init(plan: ClassPlan) {
        let entries: [Entry] = plan.sortedItems.compactMap { item in
            if let dance = item.danceSummary {
                return Entry(kind: .dance, title: dance.displayName, typeName: dance.kind.fullName, format: dance.formatCode,
                             prefix: item.kind == .extra ? "Extra" : item.kind == .alternative ? "Alternative" : nil, danceID: dance.id)
            }
            switch item.kind {
            case .heading: return Entry(kind: .heading, title: item.text)
            default: return Entry(kind: .other, title: item.text, label: item.kind.label)
            }
        }
        self.init(name: plan.name,
                  subtitle: "\(plan.kind.label) · \(plan.date.formatted(date: .long, time: .omitted))",
                  notes: plan.notes, entries: entries)
    }

    init(list: DanceList, ownerName: String? = nil) {
        let displayOwner = [ownerName, list.ownerFullname]
            .compactMap { $0 }
            .first { !$0.isEmpty } ?? list.owner
        let entries: [Entry] = list.listItems.flatMap { item -> [Entry] in
            var result: [Entry]
            if let summary = item.danceSummary {
                result = [Entry(kind: .dance, title: summary.displayName, typeName: summary.kind.fullName, format: summary.formatCode,
                                prefix: item.kind.prefix, danceID: summary.id)]
            } else if item.kind == .heading {
                result = [Entry(kind: .heading, title: item.title)]
            } else {
                result = [Entry(kind: .other, title: item.title, label: item.kind.label)]
            }
            if let notes = item.notes, !notes.isEmpty { result.append(Entry(kind: .other, title: notes.decodingHTMLEntities, label: "Note")) }
            return result
        }
        self.init(name: list.name.decodingHTMLEntities,
                  subtitle: [ListKind(apiType: list.type).label, list.date, list.owner.isEmpty ? nil : "by \(displayOwner)"]
                      .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "),
                  notes: (list.notes ?? "").decodingHTMLEntities, entries: entries, listURL: Self.listURL(id: list.id))
    }
}

import SwiftUI
import SwiftData
import UniformTypeIdentifiers

/// One thing handed to the share sheet: the list text or an attachment file.
struct ShareItem: Transferable {
    var text: String?
    var fileURL: URL?

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .data) { item in
            SentTransferredFile(item.fileURL ?? URL(fileURLWithPath: "/dev/null"))
        }
        .exportingCondition { $0.fileURL != nil }
        ProxyRepresentation(exporting: { $0.text ?? "" })
            .exportingCondition { $0.text != nil }
    }
}

/// Asks what to include, then offers the system share sheet for the list text.
struct ShareListSheet: View {
    let share: ListShare
    @Environment(\.dismiss) private var dismiss
    @Query private var allAttachments: [DanceAttachment]
    @AppStorage("shareIncludesNonDance") private var includeNonDance = true
    @AppStorage("shareIncludesExtras") private var includeExtras = true
    @AppStorage("shareIncludesAttachments") private var includeAttachments = false
    #if os(macOS)
    @State private var pickerDelegate: SharePickerDelegate?
    #endif

    private var shareText: String {
        share.body(includingNonDance: includeNonDance, includingExtras: includeExtras)
    }

    private var attachments: [DanceAttachment] {
        let ids = Set(share.danceIDs(includingExtras: includeExtras))
        return allAttachments.filter { ids.contains($0.danceID) && !$0.pdfData.isEmpty }
            .sorted { $0.createdAt < $1.createdAt }
    }

    private var hasAnyAttachments: Bool {
        let ids = Set(share.danceIDs(includingExtras: true))
        return allAttachments.contains { ids.contains($0.danceID) && !$0.pdfData.isEmpty }
    }

    /// The text, plus each attachment written to a temporary file when requested.
    private var items: [ShareItem] {
        var result = [ShareItem(text: shareText)]
        guard includeAttachments else { return result }
        let folder = FileManager.default.temporaryDirectory.appending(path: "ShareAttachments", directoryHint: .isDirectory)
        for (index, attachment) in attachments.enumerated() {
            var name = attachment.filename.isEmpty ? "Attachment \(index + 1)" : attachment.filename
            if let type = UTType(attachment.contentTypeIdentifier), let ext = type.preferredFilenameExtension,
               !name.lowercased().hasSuffix(".\(ext)") {
                name += ".\(ext)"
            }
            let directory = folder.appending(path: "\(attachment.danceID)-\(index)", directoryHint: .isDirectory)
            let url = directory.appending(path: name)
            do {
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                try attachment.pdfData.write(to: url)
                result.append(ShareItem(fileURL: url))
            } catch {
                continue
            }
        }
        return result
    }

    var body: some View {
        NavigationStack {
            Form {
                if share.hasNonDanceItems {
                    Toggle("Include non-dance items", isOn: $includeNonDance)
                }
                if share.hasExtras {
                    Toggle("Include extra and alternative dances", isOn: $includeExtras)
                }
                if hasAnyAttachments {
                    Toggle("Include dance attachments (\(attachments.count))", isOn: $includeAttachments)
                }
                Section("Preview") {
                    Text(shareText)
                        .font(.callout)
                        .textSelection(.enabled)
                }
            }
            .formStyle(.grouped)
            .navigationTitle("Share List")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                #if os(macOS)
                // Composes Mail directly and closes this dialog right away.
                ToolbarItem {
                    Button("Email", systemImage: "envelope") { composeEmail() }
                }
                #endif
                ToolbarItem(placement: .confirmationAction) {
                    #if os(macOS)
                    Button("Share", systemImage: "square.and.arrow.up") { showPicker() }
                    #else
                    Button("Share", systemImage: "square.and.arrow.up") { presentActivitySheet() }
                    #endif
                }
            }
        }
        .frame(minWidth: 380, minHeight: 420)
    }

        #if !os(macOS)
    /// Presents the system share sheet as plain text plus any attachment files, and closes this dialog once sharing completes.
    private func presentActivitySheet() {
        guard let root = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene })
            .flatMap(\.windows).first(where: \.isKeyWindow)?.rootViewController else { return }
        var top = root
        while let presented = top.presentedViewController { top = presented }

        let source = TextActivityItem(text: shareText, subject: share.subject)
        let controller = UIActivityViewController(activityItems: [source] + items.compactMap(\.fileURL), applicationActivities: nil)
        controller.completionWithItemsHandler = { _, completed, _, _ in
            if completed { dismiss() }
        }
        controller.popoverPresentationController?.sourceView = top.view
        controller.popoverPresentationController?.sourceRect = CGRect(x: top.view.bounds.midX, y: top.view.bounds.maxY - 1, width: 1, height: 1)
        top.present(controller, animated: true)
    }
    #endif

    #if os(macOS)
    /// Plain text, so Mail uses its own default font; followed by any attachment files.
    private var emailPayload: [Any] {
        [shareText] + items.compactMap(\.fileURL)
    }

    private func composeEmail() {
        let payload = emailPayload
        guard let service = NSSharingService(named: .composeEmail) else { return }
        service.subject = share.subject
        if service.canPerform(withItems: payload) {
            service.perform(withItems: payload)
            dismiss()
        }
    }

    /// Shows the share menu; the dialog closes once the item has actually been shared.
    private func showPicker() {
        guard let view = NSApp.keyWindow?.contentView else { return }
        let delegate = SharePickerDelegate(subject: share.subject) { dismiss() }
        pickerDelegate = delegate
        // Plain text works for every service (Notes, Messages, ...); only Mail needs the link-carrying version.
        let picker = NSSharingServicePicker(items: [shareText] + items.compactMap(\.fileURL))
        picker.delegate = delegate
        let anchor = NSRect(x: view.bounds.maxX - 60, y: view.bounds.maxY - 1, width: 1, height: 1)
        picker.show(relativeTo: anchor, of: view, preferredEdge: .minY)
    }
    #endif
}

#if !os(macOS)
/// The list text as a share item that also supplies an email subject.
final class TextActivityItem: NSObject, UIActivityItemSource {
    let text: String
    let subject: String

    init(text: String, subject: String) {
        self.text = text
        self.subject = subject
    }

    func activityViewControllerPlaceholderItem(_ activityViewController: UIActivityViewController) -> Any { text }

    func activityViewController(_ activityViewController: UIActivityViewController, itemForActivityType activityType: UIActivity.ActivityType?) -> Any? { text }

    func activityViewController(_ activityViewController: UIActivityViewController, subjectForActivityType activityType: UIActivity.ActivityType?) -> String { subject }
}
#endif

#if os(macOS)
/// Closes the share dialog after a service finishes sharing, and sets the email subject.
final class SharePickerDelegate: NSObject, NSSharingServicePickerDelegate, NSSharingServiceDelegate {
    let subject: String
    let onShared: () -> Void

    init(subject: String, onShared: @escaping () -> Void) {
        self.subject = subject
        self.onShared = onShared
    }

    func sharingServicePicker(_ picker: NSSharingServicePicker, delegateFor sharingService: NSSharingService) -> NSSharingServiceDelegate? {
        sharingService.subject = subject
        return self
    }

    func sharingService(_ sharingService: NSSharingService, didShareItems items: [Any]) {
        onShared()
    }
}
#endif
