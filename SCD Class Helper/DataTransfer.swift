import SwiftUI
import SwiftData
import UniformTypeIdentifiers

/// The JSON file format used to back up and share collections and classes.
nonisolated struct ExportFile: Codable {
    static let currentVersion = 1

    struct Book: Codable {
        let id: Int
        let name: String
    }
    struct Collection: Codable {
        let name: String
        let books: [Book]
    }
    struct Item: Codable {
        let kind: String
        let text: String
        let danceID: Int?
        let type: String?
        let bars: Int?
        let shape: String?
        let devisor: String?
    }
    struct Class: Codable {
        let name: String
        let date: Date
        let notes: String
        let items: [Item]
        var kind: String?
    }

    var format = "scd-class-helper"
    var version = ExportFile.currentVersion
    var collections: [Collection] = []
    var classes: [Class] = []
}

nonisolated struct ExportDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }

    var file: ExportFile

    init(file: ExportFile = ExportFile()) { self.file = file }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else { throw CocoaError(.fileReadCorruptFile) }
        file = try ExportCoding.decode(data)
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: try ExportCoding.encode(file))
    }
}

nonisolated enum ExportCoding {
    static func encode(_ file: ExportFile) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(file)
    }

    static func decode(_ data: Data) throws -> ExportFile {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let file = try decoder.decode(ExportFile.self, from: data)
        guard file.format == "scd-class-helper" else { throw ImportError.notOurFile }
        guard file.version <= ExportFile.currentVersion else { throw ImportError.newerVersion }
        return file
    }
}

/// Reads a book list exported as CSV (`Type,ID,Parent ID,Item,Source,Extra Info`).
/// `P` rows are publications (ID is the publication id, Item its name) and become one collection.
/// `D` rows are the dances inside those books, so they're already covered by the books and are ignored.
nonisolated enum CSVImport {
    static func decode(_ data: Data, collectionName: String) throws -> ExportFile {
        guard let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) else {
            throw ImportError.notReadable
        }
        let rows = parse(text)
        guard let header = rows.first?.map({ $0.trimmingCharacters(in: .whitespaces).lowercased() }),
              let typeColumn = header.firstIndex(of: "type"),
              let idColumn = header.firstIndex(of: "id"),
              let itemColumn = header.firstIndex(of: "item") else {
            throw ImportError.notOurFile
        }

        var books: [ExportFile.Book] = []
        var seen = Set<Int>()
        for row in rows.dropFirst() where row.count > max(typeColumn, idColumn, itemColumn) {
            guard row[typeColumn].trimmingCharacters(in: .whitespaces).uppercased() == "P",
                  let id = Int(row[idColumn].trimmingCharacters(in: .whitespaces)),
                  seen.insert(id).inserted else { continue }
            books.append(.init(id: id, name: row[itemColumn]))
        }
        guard !books.isEmpty else { throw ImportError.noBooksInCSV }

        var file = ExportFile()
        file.collections = [.init(name: collectionName, books: books)]
        return file
    }

    /// A small RFC 4180 parser: quoted fields, doubled quotes, and commas or newlines inside quotes.
    static func parse(_ text: String) -> [[String]] {
        var rows: [[String]] = []
        var row: [String] = []
        var field = ""
        var inQuotes = false
        var iterator = text.unicodeScalars.makeIterator()
        var pending: Unicode.Scalar? = nil

        func endRow() {
            row.append(field)
            field = ""
            if !(row.count == 1 && row[0].isEmpty) { rows.append(row) }
            row = []
        }

        while let scalar = pending ?? iterator.next() {
            pending = nil
            if inQuotes {
                if scalar == "\"" {
                    if let next = iterator.next() {
                        if next == "\"" { field.unicodeScalars.append("\"") } else { inQuotes = false; pending = next }
                    } else {
                        inQuotes = false
                    }
                } else {
                    field.unicodeScalars.append(scalar)
                }
            } else {
                switch scalar {
                case "\"": inQuotes = true
                case ",": row.append(field); field = ""
                case "\n": endRow()
                case "\r":
                    if let next = iterator.next(), next != "\n" { pending = next }
                    endRow()
                default: field.unicodeScalars.append(scalar)
                }
            }
        }
        if !field.isEmpty || !row.isEmpty { endRow() }
        if var first = rows.first, let value = first.first, value.hasPrefix("\u{FEFF}") {
            first[0] = String(value.dropFirst())
            rows[0] = first
        }
        return rows
    }
}

nonisolated enum ImportError: LocalizedError {
    case notOurFile, newerVersion, notReadable, noBooksInCSV

    var errorDescription: String? {
        switch self {
        case .notReadable: "This file couldn't be read as text."
        case .noBooksInCSV: "No books were found in this CSV file."
        case .notOurFile: "This file wasn't exported from SCD Class Helper."
        case .newerVersion: "This file was made by a newer version of the app."
        }
    }
}

@MainActor
enum DataTransfer {
    static func makeFile(collections: [BookCollection] = [], classes: [ClassPlan] = []) -> ExportFile {
        var file = ExportFile()
        file.collections = collections.map { collection in
            .init(name: collection.name, books: collection.bookList.sorted { $0.name < $1.name }.map { .init(id: $0.publicationID, name: $0.name) })
        }
        file.classes = classes.map { plan in
            .init(name: plan.name, date: plan.date, notes: plan.notes, items: plan.sortedItems.map { item in
                .init(
                    kind: item.kind.rawValue, text: item.text, danceID: item.danceID,
                    type: item.danceType, bars: item.danceBars, shape: item.danceShape, devisor: item.danceDevisor
                )
            }, kind: plan.kind.rawValue)
        }
        return file
    }

    /// A public list, in the same format as one of the user's own.
    static func makeFile(list: DanceList) -> ExportFile {
        makeFile(classes: [ClassPlan(copying: list)])
    }

    /// Adds everything in the file as new collections and classes; nothing existing is overwritten.
    static func importFile(_ file: ExportFile, into context: ModelContext) async -> String {
        var collectionNames = ((try? context.fetch(FetchDescriptor<BookCollection>())) ?? []).map(\.name)
        var classNames = ((try? context.fetch(FetchDescriptor<ClassPlan>())) ?? []).map(\.name)
        var unmatchedBooks = 0
        var unmatchedDances = 0

        for exported in file.collections {
            let collection = BookCollection(name: CollectionStore.uniqueName(exported.name, existing: collectionNames))
            collectionNames.append(collection.name)
            context.insert(collection)
            for book in exported.books {
                if let match = try? await DanceDatabase.shared.resolvePublication(id: book.id, name: book.name) {
                    if !collection.contains(match.id) {
                        collection.books = collection.bookList + [CollectionBook(publicationID: match.id, name: match.name)]
                    }
                } else {
                    unmatchedBooks += 1
                }
            }
        }

        for exported in file.classes {
            let plan = ClassPlan(name: CollectionStore.uniqueName(exported.name, existing: classNames), date: exported.date, notes: exported.notes,
                            kind: exported.kind.flatMap(ListKind.init(rawValue:)) ?? .class)
            classNames.append(plan.name)
            context.insert(plan)
            for item in exported.items {
                guard let kind = ClassPlanItem.Kind(rawValue: item.kind) else { continue }
                if kind.hasDance {
                    if let dance = try? await DanceDatabase.shared.resolveDance(id: item.danceID, name: item.text) {
                        plan.append(ClassPlanItem(dance: dance, kind: kind))
                    } else {
                        unmatchedDances += 1
                        plan.append(ClassPlanItem(kind: .note, text: "Not found: \(item.text)"))
                    }
                } else {
                    plan.append(ClassPlanItem(kind: kind, text: item.text))
                }
            }
        }

        var parts = ["Imported \(file.collections.count) collection(s) and \(file.classes.count) class(es)."]
        if unmatchedBooks > 0 { parts.append("\(unmatchedBooks) book(s) weren't found in the database.") }
        if unmatchedDances > 0 { parts.append("\(unmatchedDances) dance(s) weren't found and became notes.") }
        return parts.joined(separator: " ")
    }
}

/// Presents a file importer and reports the result.
private struct ImportDataModifier: ViewModifier {
    @Binding var isPresented: Bool
    @Environment(\.modelContext) private var modelContext
    @State private var message: String?

    func body(content: Content) -> some View {
        content
            .fileImporter(isPresented: $isPresented, allowedContentTypes: [.json, .commaSeparatedText]) { result in
                Task { await handle(result) }
            }
            .alert("Import", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("OK") {}
            } message: {
                Text(message ?? "")
            }
    }

    private func handle(_ result: Result<URL, Error>) async {
        do {
            let url = try result.get()
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            let data = try Data(contentsOf: url)
            let file = url.pathExtension.lowercased() == "csv"
                ? try CSVImport.decode(data, collectionName: url.deletingPathExtension().lastPathComponent)
                : try ExportCoding.decode(data)
            message = await DataTransfer.importFile(file, into: modelContext)
            Telemetry.shared.event("data.import", attributes: ["data.format": url.pathExtension.lowercased() == "csv" ? "csv" : "json"])
        } catch {
            Telemetry.shared.error("data.import.failed", error)
            message = error.localizedDescription
        }
    }
}

/// Presents a file exporter whenever `document` is set.
private struct ExportDataModifier: ViewModifier {
    @Binding var document: ExportDocument?
    let filename: String

    func body(content: Content) -> some View {
        content.fileExporter(
            isPresented: Binding(get: { document != nil }, set: { if !$0 { document = nil } }),
            document: document ?? ExportDocument(),
            contentType: .json,
            defaultFilename: filename
        ) { _ in document = nil }
    }
}

extension View {
    func importDataFile(isPresented: Binding<Bool>) -> some View {
        modifier(ImportDataModifier(isPresented: isPresented))
    }

    func exportDataFile(document: Binding<ExportDocument?>, filename: String) -> some View {
        modifier(ExportDataModifier(document: document, filename: filename))
    }
}
