import Foundation
import SQLite3

nonisolated struct DanceSummary: Identifiable, Hashable {
    let id: Int
    let name: String
    let type: String
    let bars: Int
    let shape: String
    let devisor: String
    /// Couples dancing at once (the "3" in "3/4L"); 0 when unknown.
    var couples: Int = 0

    var displayName: String { name.movingTrailingArticleToFront }

    /// Items in a plan that aren't dances are shown through a summary whose ID is the item's own (negative) key.
    var isPlanItem: Bool { id < 0 }

    var kind: DanceKind { DanceKind(type) }

    /// R, J or S for the big three; other types are spelled out (e.g. "Step", "Waltz").
    var typeCode: String { kind.label }

    /// e.g. "Findlays' Jig, The (J)".
    var titleWithType: String { typeCode.isEmpty ? displayName : "\(displayName) (\(typeCode))" }

    /// The type, bar count and set shape as one string, e.g. "S32 3/4L".
    var formatCode: String {
        let code = typeCode + (bars > 0 ? (typeCode.count > 1 ? " " : "") + String(bars) : "")
        // The database writes longwise sets as "L4"; the server writes "4L".
        let shape = self.shape.firstMatch(of: #/^L(\d+)$/#).map { "\($0.output.1)L" } ?? self.shape
        let set = couples > 0 && !shape.isEmpty && !shape.contains("/") ? "\(couples)/\(shape)" : shape
        return [code, set].filter { !$0.isEmpty }.joined(separator: " ")
    }
}

/// A dance's type, read from either a database name ("Strathspey") or an API code ("S32").
nonisolated enum DanceKind: Equatable {
    case reel, jig, strathspey, medley
    case other(String)
    case unknown

    init(_ type: String) {
        let lower = type.lowercased()
        if lower.contains(" or ") || lower.contains("(unknown)") { self = .unknown; return }
        let names: [(String, DanceKind)] = [
            ("reel", .reel), ("jig", .jig), ("strathspey", .strathspey), ("medley", .medley),
            ("hornpipe", .other("Hornpipe")), ("waltz", .other("Waltz")), ("march", .other("March")),
            ("step", .other("Step")), ("quadrille", .other("Quadrille")), ("polka", .other("Polka")),
            ("minuet", .other("Minuet")), ("3/4", .other("3/4")), ("listening", .other("Listening")),
        ]
        if let match = names.first(where: { lower.hasPrefix($0.0) }) { self = match.1; return }

        // API codes: a letter then the bar count, e.g. "R32".
        guard let letter = type.first, type.dropFirst().allSatisfy(\.isNumber) else { self = .unknown; return }
        switch letter {
        case "R": self = .reel
        case "J": self = .jig
        case "S": self = .strathspey
        case "M": self = .medley
        case "W": self = .other("Waltz")
        case "h": self = .other("Step")
        case "Q": self = .other("Quadrille")
        case "X": self = .other("March")
        case "P": self = .other("Polka")
        case "L": self = .other("Listening")
        default: self = .unknown
        }
    }

    var label: String {
        switch self {
        case .reel: "R"
        case .jig: "J"
        case .strathspey: "S"
        case .medley: "Medley"
        case .other(let name): name
        case .unknown: ""
        }
    }
}

nonisolated struct PublicationSummary: Identifiable, Hashable {
    let id: Int
    let name: String
    let year: Int
    let isRSCDS: Bool
    let danceCount: Int
}

nonisolated struct PublicationDetail {
    let id: Int
    let name: String
    let shortName: String
    let author: String
    let year: Int
    let isRSCDS: Bool
    let hasTunes: Bool
    let onPaper: Bool
    let notes: String
    let urls: [String]
    let danceCount: Int
}

nonisolated struct DanceDetail {
    struct Crib: Identifiable, Hashable {
        let id: Int
        let sourceID: Int
        let source: String
        let text: String
    }
    struct Publication: Identifiable {
        let id: Int
        let publicationID: Int
        let name: String
        let shortName: String
        let number: Int
        let page: Int
    }
    struct DanceRecording: Identifiable {
        let id: Int
        let name: String
        let artist: String
        let album: String?
    }

    struct Video: Identifiable, Hashable {
        let id: Int
        let url: URL
        let title: String
        let credit: String
        let isEditorsPick: Bool
    }
    struct Link: Identifiable {
        let id: Int
        let url: URL
    }

    /// A diagram image for the dance, hosted by Strathspey.
    struct Diagram {
        let danceID: Int
        let sourceID: Int
        let aspectRatio: Double

        /// Rendered PNG, 900 px wide.
        var pngURL: URL? { URL(string: "https://my.strathspey.org/dd/diagram/kr/\(danceID)/?f=png&w=900") }
    }

    let summary: DanceSummary
    let devised: String?
    let couples: String
    let progression: String
    let notes: String
    let rscdsGrade: Int
    let intensity: Int
    let intensityPerTurn: Int
    let intensityBars: String
    let formations: [String]
    let steps: [String]
    let cribs: [Crib]
    let publications: [Publication]
    let recordings: [DanceRecording]
    let diagram: Diagram?
    let videos: [Video]
    let links: [Link]
}

nonisolated enum DanceDatabaseError: LocalizedError {
    case notInstalled
    case sqlite(String)

    var errorDescription: String? {
        switch self {
        case .notInstalled: "The dance database hasn't been downloaded yet."
        case .sqlite(let message): message
        }
    }
}

/// Read-only access to the local copy of the SCDDB dump.
actor DanceDatabase {
    static let shared = DanceDatabase(fileURL: defaultFileURL)

    static let defaultFileURL: URL = {
        let folder = TestMode.isUITesting ? "SCDDataUITest" : "SCDData"
        return URL.applicationSupportDirectory.appending(path: folder, directoryHint: .isDirectory).appending(path: "scddb.sqlite")
    }()

    /// Where the database file lives; tests point this at a temporary file.
    nonisolated let fileURL: URL

    init(fileURL: URL) {
        self.fileURL = fileURL
        try? FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
    }

    private var db: OpaquePointer?

    nonisolated var isInstalled: Bool { FileManager.default.fileExists(atPath: fileURL.path) }

    // MARK: Import

    /// Builds a fresh database from an SQL dump and swaps it in for the current one.
    /// `progress` is called with the fraction of the dump imported so far.
    func importDump(at sqlURL: URL, progress: (@Sendable (Double) -> Void)? = nil) throws {
        close()
        let tempURL = fileURL.deletingLastPathComponent().appending(path: "import-\(UUID().uuidString).sqlite")
        defer { try? FileManager.default.removeItem(at: tempURL) }

        var handle: OpaquePointer?
        guard sqlite3_open(tempURL.path, &handle) == SQLITE_OK else {
            let message = handle.map { String(cString: sqlite3_errmsg($0)) } ?? "Couldn't create database"
            sqlite3_close(handle)
            throw DanceDatabaseError.sqlite(message)
        }
        // The dump runs "-- START METADATA" straight into the metadata inserts, which would
        // otherwise be read as part of the comment and skipped.
        let script = try String(contentsOf: sqlURL, encoding: .utf8)
            .replacingOccurrences(of: "-- START METADATA", with: "-- START METADATA\n")
        // Statements run one at a time to report progress, so batch them in one transaction unless the dump has its own.
        let needsTransaction = script.range(of: "BEGIN", options: .caseInsensitive) == nil
        do {
            try script.withCString { start in
                func run(_ sql: String) throws {
                    var errorPointer: UnsafeMutablePointer<CChar>?
                    guard sqlite3_exec(handle, sql, nil, nil, &errorPointer) == SQLITE_OK else {
                        let message = errorPointer.map { String(cString: $0) } ?? "Import failed"
                        sqlite3_free(errorPointer)
                        throw DanceDatabaseError.sqlite(message)
                    }
                }
                let total = Double(strlen(start))
                var lastReported = 0.0
                var cursor: UnsafePointer<CChar>? = start
                if needsTransaction { try run("BEGIN") }
                while let current = cursor, current.pointee != 0 {
                    var statement: OpaquePointer?
                    var tail: UnsafePointer<CChar>?
                    guard sqlite3_prepare_v2(handle, current, -1, &statement, &tail) == SQLITE_OK else {
                        throw DanceDatabaseError.sqlite(String(cString: sqlite3_errmsg(handle)))
                    }
                    if let statement {
                        var step = sqlite3_step(statement)
                        while step == SQLITE_ROW { step = sqlite3_step(statement) }
                        let message = String(cString: sqlite3_errmsg(handle))
                        sqlite3_finalize(statement)
                        guard step == SQLITE_DONE else { throw DanceDatabaseError.sqlite(message) }
                    }
                    cursor = tail
                    if let progress, let tail, total > 0 {
                        let fraction = Double(tail - start) / total
                        if fraction - lastReported >= 0.01 {
                            lastReported = fraction
                            progress(min(fraction, 1))
                        }
                    }
                }
                if needsTransaction { try run("COMMIT") }
            }
        } catch {
            sqlite3_close(handle)
            throw error
        }
        sqlite3_exec(handle, "CREATE INDEX IF NOT EXISTS dance_ucname ON dance(ucname)", nil, nil, nil)
        sqlite3_close(handle)

        _ = try FileManager.default.replaceItemAt(fileURL, withItemAt: tempURL)
    }

    /// Installs a ready-made database file after checking it looks like a real dance database
    /// of the expected version.
    func installSnapshot(at url: URL, expectedVersion: String) throws {
        close()
        let tempURL = fileURL.deletingLastPathComponent().appending(path: "snapshot-\(UUID().uuidString).sqlite")
        defer { try? FileManager.default.removeItem(at: tempURL) }
        try FileManager.default.copyItem(at: url, to: tempURL)

        var handle: OpaquePointer?
        guard sqlite3_open_v2(tempURL.path, &handle, SQLITE_OPEN_READONLY, nil) == SQLITE_OK else {
            sqlite3_close(handle)
            throw DanceDatabaseError.sqlite("The shared database couldn't be opened")
        }
        func scalar(_ sql: String) -> String? {
            var statement: OpaquePointer?
            guard sqlite3_prepare_v2(handle, sql, -1, &statement, nil) == SQLITE_OK else { return nil }
            defer { sqlite3_finalize(statement) }
            guard sqlite3_step(statement) == SQLITE_ROW, let text = sqlite3_column_text(statement, 0) else { return nil }
            return String(cString: text)
        }
        let version = scalar("SELECT value FROM metadata WHERE key = 'dump_version'")
        let dances = Int(scalar("SELECT COUNT(*) FROM dance") ?? "") ?? 0
        sqlite3_close(handle)
        guard version == expectedVersion, dances > 1000 else {
            throw DanceDatabaseError.sqlite("The shared database didn't pass validation")
        }
        _ = try FileManager.default.replaceItemAt(fileURL, withItemAt: tempURL)
    }

    func close() {
        if let db { sqlite3_close(db) }
        db = nil
    }

    // MARK: Queries

    func dumpVersion() throws -> String? {
        try query("SELECT value FROM metadata WHERE key = 'dump_version'") { $0.string(0) }.first
    }

    func danceCount() throws -> Int {
        try query("SELECT COUNT(*) FROM dance") { $0.int(0) }.first ?? 0
    }

    /// Publications that contain dances (the ones listed under Books), and how many are RSCDS.
    func publicationCounts() throws -> (total: Int, rscds: Int) {
        try query("SELECT COUNT(*), COALESCE(SUM(rscds != 0), 0) FROM publication WHERE hasdances") { ($0.int(0), $0.int(1)) }.first ?? (0, 0)
    }

    func danceTypes() throws -> [String] {
        try query("SELECT name FROM dancetype WHERE dnctype ORDER BY name") { $0.string(0) }
    }

    func filterOptions() throws -> DanceFilterOptions {
        let shapes = try query(
            "SELECT DISTINCT name FROM shape WHERE id IN (SELECT shape_id FROM dance) AND name NOT IN ('Unknown', 'Other ?') ORDER BY name"
        ) { $0.string(0) }
        return DanceFilterOptions(
            types: try danceTypes(),
            formations: try query(
                "SELECT DISTINCT name FROM formation WHERE id IN (SELECT formation_id FROM dancesformationsmap) ORDER BY name"
            ) { $0.string(0) },
            // "Longwise" (every longwise set) leads the individual set types.
            shapes: [DanceFilter.anyLongwise] + shapes,
            bars: try query(
                "SELECT barsperrepeat FROM dance WHERE barsperrepeat > 0 GROUP BY barsperrepeat HAVING COUNT(*) >= 10 ORDER BY barsperrepeat"
            ) { $0.int(0) }
        )
    }

    func search(text: String, filter: DanceFilter = DanceFilter(), publicationIDs: [Int]? = nil, limit: Int? = nil) throws -> [DanceSummary] {
        var sql = Self.summarySelect + " WHERE 1 = 1"
        var binds: [String] = []
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        if !trimmed.isEmpty {
            sql += " AND (d.ucname LIKE ? OR d.id IN (SELECT dance_id FROM dancealias WHERE ucname LIKE ?))"
            let pattern = "%" + trimmed.uppercased() + "%"
            binds += [pattern, pattern]
        }
        if let type = filter.type {
            sql += " AND dt.name = ?"
            binds.append(type)
        }
        if let formation = filter.formation {
            sql += " AND d.id IN (SELECT m.dance_id FROM dancesformationsmap m JOIN formation f ON f.id = m.formation_id WHERE f.name = ?)"
            binds.append(formation)
        }
        if let shape = filter.shape {
            if shape == DanceFilter.anyLongwise {
                sql += " AND s.name LIKE 'Longwise%'"
            } else {
                sql += " AND s.name = ?"
                binds.append(shape)
            }
        }
        if let intensity = filter.intensity {
            // Integer bounds, so inlining them is safe.
            sql += " AND d.intensity BETWEEN \(intensity.range.lowerBound) AND \(intensity.range.upperBound)"
        }
        if let bars = filter.bars {
            sql += " AND d.barsperrepeat = \(bars)"
        }
        if let publicationIDs {
            // IDs are integers, so inlining them is safe.
            let list = publicationIDs.map(String.init).joined(separator: ",")
            sql += " AND d.id IN (SELECT dance_id FROM dancespublicationsmap WHERE publication_id IN (\(list)))"
        }
        sql += " ORDER BY d.ucname" + (limit.map { " LIMIT \($0)" } ?? "")
        return try query(sql, binds: binds, map: Self.summary)
    }

    func searchPublications(text: String, ids: [Int]? = nil, limit: Int? = nil) throws -> [PublicationSummary] {
        var sql =
            """
            SELECT p.id, p.name, p.year, p.rscds,
                   (SELECT COUNT(DISTINCT m.dance_id) FROM dancespublicationsmap m WHERE m.publication_id = p.id)
            FROM publication p WHERE p.hasdances
            """
        var binds: [String] = []
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        if !trimmed.isEmpty {
            sql += " AND (p.name LIKE ? OR p.shortname LIKE ?)"
            binds += ["%\(trimmed)%", "%\(trimmed)%"]
        }
        if let ids {
            sql += " AND p.id IN (\(ids.map(String.init).joined(separator: ",")))"
        }
        sql += " ORDER BY p.name" + (limit.map { " LIMIT \($0)" } ?? "")
        return try query(sql, binds: binds) {
            PublicationSummary(id: $0.int(0), name: $0.string(1), year: $0.int(2), isRSCDS: $0.int(3) != 0, danceCount: $0.int(4))
        }
    }

    func publicationDetail(id: Int) throws -> PublicationDetail? {
        let urls = try query(
            "SELECT url FROM publicationurl WHERE publication_id = ? AND NOT invalid ORDER BY priority",
            binds: [String(id)]
        ) { $0.string(0) }
        return try query(
            """
            SELECT p.id, p.name, p.shortname, COALESCE(pe.name, ''), p.year, p.rscds, p.hastunes, p.onpaper, p.notes,
                   (SELECT COUNT(DISTINCT m.dance_id) FROM dancespublicationsmap m WHERE m.publication_id = p.id)
            FROM publication p LEFT JOIN person pe ON pe.id = p.devisor_id
            WHERE p.id = ?
            """,
            binds: [String(id)]
        ) {
            PublicationDetail(
                id: $0.int(0), name: $0.string(1), shortName: $0.string(2), author: $0.string(3), year: $0.int(4),
                isRSCDS: $0.int(5) != 0, hasTunes: $0.int(6) != 0, onPaper: $0.int(7) != 0, notes: $0.string(8),
                urls: urls, danceCount: $0.int(9)
            )
        }.first
    }

    /// The smallest set of books containing the given dances; `allowedBooks` nil allows any book.
    func booksNeeded(for dances: [DanceSummary], allowedBooks: Set<Int>?) throws -> BooksNeeded {
        guard !dances.isEmpty else { return BooksNeeded() }
        let list = Set(dances.map(\.id)).map(String.init).joined(separator: ",")
        let entries = try query(
            """
            SELECT m.dance_id, p.id, p.name, MIN(m.number), MIN(m.page)
            FROM dancespublicationsmap m JOIN publication p ON p.id = m.publication_id
            WHERE m.dance_id IN (\(list))
            GROUP BY m.dance_id, p.id
            """
        ) {
            DancePublicationEntry(danceID: $0.int(0), publicationID: $0.int(1), publicationName: $0.string(2), number: $0.int(3), page: $0.int(4))
        }
        return BookPlanner.plan(dances: dances, entries: entries, allowedBooks: allowedBooks)
    }

    /// Finds a publication from an exported ID and title: the ID if the title agrees, else by title.
    func resolvePublication(id: Int, name: String) throws -> (id: Int, name: String)? {
        let byID = try query("SELECT id, name FROM publication WHERE id = ?", binds: [String(id)]) { ($0.int(0), $0.string(1)) }.first
        if let byID, byID.1.caseInsensitiveCompare(name) == .orderedSame { return byID }
        return try query("SELECT id, name FROM publication WHERE name = ? COLLATE NOCASE LIMIT 1", binds: [name]) { ($0.int(0), $0.string(1)) }.first
    }

    /// Finds a dance from an exported ID and name: the ID if the name agrees, else by exact name.
    func resolveDance(id: Int?, name: String) throws -> DanceSummary? {
        if let id, let found = try query(Self.summarySelect + " WHERE d.id = ?", binds: [String(id)], map: Self.summary).first,
           found.name.caseInsensitiveCompare(name) == .orderedSame {
            return found
        }
        return try query(Self.summarySelect + " WHERE d.ucname = ? ORDER BY d.id LIMIT 1", binds: [name.uppercased()], map: Self.summary).first
    }

    /// Dances whose name (or alias) matches a typed name exactly, tolerating a leading article ("The Reel" for "Reel, The").
    /// Falls back to a contains search when nothing matches exactly.
    func matches(forName name: String) throws -> (exact: [DanceSummary], similar: [DanceSummary]) {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return ([], []) }
        // Reduce to the name without its article, then try it with and without the article in either position.
        var core = trimmed.uppercased()
        for article in ["THE", "A", "AN"] {
            if core.hasPrefix(article + " ") { core = String(core.dropFirst(article.count + 1)); break }
            if core.hasSuffix(", " + article) { core = String(core.dropLast(article.count + 2)); break }
        }
        let variants = [core] + ["THE", "A", "AN"].flatMap { ["\(core), \($0)", "\($0) \(core)"] }
        let marks = variants.map { _ in "?" }.joined(separator: ",")
        let exact = try query(
            Self.summarySelect + " WHERE d.ucname IN (\(marks)) OR d.id IN (SELECT dance_id FROM dancealias WHERE ucname IN (\(marks))) ORDER BY d.ucname, d.id",
            binds: variants + variants,
            map: Self.summary
        )
        if !exact.isEmpty { return (exact, []) }

        // Every word must appear somewhere in the name, in any order and ignoring punctuation.
        let words = core.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init)
        guard !words.isEmpty else { return ([], []) }
        let clause = words.map { _ in "(d.ucname LIKE ? OR d.id IN (SELECT dance_id FROM dancealias WHERE ucname LIKE ?))" }.joined(separator: " AND ")
        let similar = try query(
            Self.summarySelect + " WHERE \(clause) ORDER BY d.ucname LIMIT 25",
            binds: words.flatMap { ["%\($0)%", "%\($0)%"] },
            map: Self.summary
        )
        return ([], similar)
    }

    func danceSummary(id: Int) throws -> DanceSummary? {
        try query(Self.summarySelect + " WHERE d.id = ?", binds: [String(id)], map: Self.summary).first
    }

    /// Dances in a publication, in book order.
    func dances(inPublication id: Int) throws -> [DanceSummary] {
        try query(
            Self.summarySelect + """
             JOIN (SELECT dance_id, MIN(number) AS number FROM dancespublicationsmap
                   WHERE publication_id = ? GROUP BY dance_id) pm ON pm.dance_id = d.id
             ORDER BY pm.number, d.ucname
            """,
            binds: [String(id)],
            map: Self.summary
        )
    }

    /// Diagrams for many dances at once, without loading everything else about them.
    func diagrams(forDanceIDs ids: [Int]) throws -> [Int: DanceDetail.Diagram] {
        guard !ids.isEmpty else { return [:] }
        let list = ids.map(String.init).joined(separator: ",")
        let rows = try query("SELECT dance_id, aspect_ratio FROM dancediagram WHERE dance_id IN (\(list)) ORDER BY reliability, id") {
            DanceDetail.Diagram(danceID: $0.int(0), sourceID: DanceDiagramPreferences.keithRoseSourceID, aspectRatio: $0.double(1))
        }
        return Dictionary(rows.map { ($0.danceID, $0) }, uniquingKeysWith: { _, best in best })
    }

    func cribSources() throws -> [DanceCribSource] {
        try query(
            """
            SELECT s.id, s.name, COUNT(c.id)
            FROM dancecribsource s
            LEFT JOIN dancecrib c ON c.source_id = s.id
            GROUP BY s.id, s.name
            HAVING COUNT(c.id) > 0
            ORDER BY s.name COLLATE NOCASE, s.id
            """
        ) { DanceCribSource(id: $0.int(0), name: $0.string(1), cribCount: $0.int(2)) }
    }

    func diagramSources() throws -> [DanceDiagramSource] {
        try query(
            """
            SELECT COUNT(DISTINCT dance_id)
            FROM dancediagram
            HAVING COUNT(DISTINCT dance_id) > 0
            """
        ) {
            DanceDiagramSource(
                id: DanceDiagramPreferences.keithRoseSourceID,
                name: "Keith Rose",
                diagramCount: $0.int(0)
            )
        }
    }

    func detail(id: Int) throws -> DanceDetail? {
        guard let summary = try query(Self.summarySelect + " WHERE d.id = ?", binds: [String(id)], map: Self.summary).first else {
            return nil
        }
        let extra = try query(
            """
            SELECT d.devised, COALESCE(c.name, ''), COALESCE(p.name, ''), d.notes, d.rscds_grade, d.intensity, d.intensity_per_turn, d.intensity_bars
            FROM dance d
            LEFT JOIN couples c ON c.id = d.couples_id
            LEFT JOIN progression p ON p.id = d.progression_id
            WHERE d.id = ?
            """,
            binds: [String(id)]
        ) { ($0.optionalString(0), $0.string(1), $0.string(2), $0.string(3), $0.int(4), $0.int(5), $0.int(6), $0.string(7)) }.first

        let cribs = try query(
            """
            SELECT c.id, c.source_id, s.name, c.text FROM dancecrib c
            JOIN dancecribsource s ON s.id = c.source_id
            WHERE c.dance_id = ? ORDER BY c.reliability DESC, c.id
            """,
            binds: [String(id)]
        ) { DanceDetail.Crib(id: $0.int(0), sourceID: $0.int(1), source: $0.string(2), text: $0.string(3)) }

        let publications = try query(
            """
            SELECT m.id, p.id, p.name, p.shortname, m.number, m.page FROM dancespublicationsmap m
            JOIN publication p ON p.id = m.publication_id
            WHERE m.dance_id = ? ORDER BY p.year, p.name
            """,
            binds: [String(id)]
        ) { DanceDetail.Publication(id: $0.int(0), publicationID: $0.int(1), name: $0.string(2), shortName: $0.string(3), number: $0.int(4), page: $0.int(5)) }

        let formationNames = try query(
            """
            SELECT f.name FROM dancesformationsmap m
            JOIN formation f ON f.id = m.formation_id
            WHERE m.dance_id = ? ORDER BY m.number, m.instancenum
            """,
            binds: [String(id)]
        ) { $0.string(0) }
        var seenFormations = Set<String>()
        let formations = formationNames.filter { seenFormations.insert($0).inserted }

        let steps = try query(
            """
            SELECT s.name FROM dancesstepsmap m
            JOIN step s ON s.id = m.step_id
            WHERE m.dance_id = ? ORDER BY s.name
            """,
            binds: [String(id)]
        ) { $0.string(0) }

        let recordings = try query(
            """
            SELECT m.id, r.name, COALESCE(a.name, ''),
                   (SELECT al.name FROM albumsrecordingsmap am JOIN album al ON al.id = am.album_id
                    WHERE am.recording_id = r.id LIMIT 1)
            FROM dancesrecordingsmap m
            JOIN recording r ON r.id = m.recording_id
            LEFT JOIN person a ON a.id = r.artist_id
            WHERE m.dance_id = ? ORDER BY r.name
            """,
            binds: [String(id)]
        ) { DanceDetail.DanceRecording(id: $0.int(0), name: $0.string(1), artist: $0.string(2), album: $0.optionalString(3)) }

        let diagram = try query(
            "SELECT aspect_ratio FROM dancediagram WHERE dance_id = ? ORDER BY reliability DESC, id LIMIT 1",
            binds: [String(id)]
        ) { DanceDetail.Diagram(danceID: id, sourceID: DanceDiagramPreferences.keithRoseSourceID, aspectRatio: $0.double(0)) }.first

        let videos: [DanceDetail.Video] = try query(
            """
            SELECT id, source, external, comment, credit, editors_pick, number FROM dancevideo
            WHERE dance_id = ? AND published = 1 AND external != '' AND source IN ('Y', 'V')
            ORDER BY editors_pick DESC, quality, number
            """,
            binds: [String(id)]
        ) { row in
            let code = row.string(2)
            let base = row.string(1) == "V" ? "https://vimeo.com/" : "https://www.youtube.com/watch?v="
            guard let url = URL(string: base + code) else { return nil }
            return DanceDetail.Video(id: row.int(0), url: url, title: row.string(4), credit: row.string(3), isEditorsPick: row.int(5) != 0)
        }.compactMap { $0 }

        let links: [DanceDetail.Link] = try query(
            "SELECT id, url FROM danceurl WHERE dance_id = ? AND invalid = 0 ORDER BY priority, id",
            binds: [String(id)]
        ) { row in URL(string: row.string(1)).map { DanceDetail.Link(id: row.int(0), url: $0) } }.compactMap { $0 }

        return DanceDetail(
            summary: summary,
            devised: extra?.0,
            couples: extra?.1 ?? "",
            progression: extra?.2 ?? "",
            notes: extra?.3 ?? "",
            rscdsGrade: extra?.4 ?? 0,
            intensity: extra?.5 ?? -1,
            intensityPerTurn: extra?.6 ?? -1,
            intensityBars: extra?.7 ?? "",
            formations: formations,
            steps: steps,
            cribs: cribs,
            publications: publications,
            recordings: recordings,
            diagram: diagram,
            videos: videos,
            links: links
        )
    }

    // MARK: SQLite plumbing

    private static let summarySelect =
        """
        SELECT d.id, d.name, dt.name, d.barsperrepeat, COALESCE(s.shortname, ''), COALESCE(p.name, ''),
               COALESCE(CAST((SELECT c.name FROM couples c WHERE c.id = d.couples_id) AS INTEGER), 0)
        FROM dance d
        JOIN dancetype dt ON dt.id = d.type_id
        LEFT JOIN shape s ON s.id = d.shape_id
        LEFT JOIN person p ON p.id = d.devisor_id
        """

    private static func summary(_ row: Row) -> DanceSummary {
        DanceSummary(id: row.int(0), name: row.string(1), type: row.string(2), bars: row.int(3), shape: row.string(4), devisor: row.string(5), couples: row.int(6))
    }

    private func open() throws -> OpaquePointer {
        if let db { return db }
        guard isInstalled else { throw DanceDatabaseError.notInstalled }
        var handle: OpaquePointer?
        guard sqlite3_open_v2(fileURL.path, &handle, SQLITE_OPEN_READONLY, nil) == SQLITE_OK else {
            let message = handle.map { String(cString: sqlite3_errmsg($0)) } ?? "Couldn't open database"
            sqlite3_close(handle)
            throw DanceDatabaseError.sqlite(message)
        }
        db = handle
        return handle!
    }

    struct Row {
        let statement: OpaquePointer

        func int(_ column: Int32) -> Int { Int(sqlite3_column_int64(statement, column)) }
        func double(_ column: Int32) -> Double { sqlite3_column_double(statement, column) }
        func string(_ column: Int32) -> String { optionalString(column) ?? "" }
        func optionalString(_ column: Int32) -> String? {
            sqlite3_column_text(statement, column).map { String(cString: $0) }
        }
    }

    private func query<T>(_ sql: String, binds: [String] = [], map: (Row) -> T) throws -> [T] {
        let db = try open()
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK, let statement else {
            throw DanceDatabaseError.sqlite(String(cString: sqlite3_errmsg(db)))
        }
        defer { sqlite3_finalize(statement) }

        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        for (index, value) in binds.enumerated() {
            sqlite3_bind_text(statement, Int32(index + 1), value, -1, transient)
        }
        var results: [T] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            results.append(map(Row(statement: statement)))
        }
        return results
    }
}

extension String {
    /// The database stores names like "Happy Meeting, The"; show "The Happy Meeting".
    nonisolated var movingTrailingArticleToFront: String {
        for article in ["The", "A", "An", "Le", "La", "Les", "Das", "Der", "Die"] where hasSuffix(", \(article)") {
            return "\(article) " + dropLast(article.count + 2)
        }
        return self
    }
}
