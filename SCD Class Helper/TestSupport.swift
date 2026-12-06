import Foundation
import SwiftData

/// Debug-only switches used by the automated tests. In release builds nothing here is active.
enum TestMode {
    /// Set by the UI tests with the `-UITesting` launch argument. The app then uses a small built-in
    /// dance database and in-memory personal data, and never touches the network or iCloud.
    nonisolated static let isUITesting: Bool = {
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains("-UITesting")
        #else
        false
        #endif
    }()

    /// Keeps the fixture app in the first-launch database download state for UI testing.
    nonisolated static let isSimulatingDatabaseDownload: Bool = {
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains("-SimulateDatabaseDownload")
        #else
        false
        #endif
    }()

    nonisolated static let showsFirstRunOnboarding: Bool = {
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains("-ShowOnboarding")
        #else
        false
        #endif
    }()

    nonisolated static let startsWithEmptyPersonalData: Bool = {
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains("-EmptyPersonalData")
        #else
        false
        #endif
    }()
}

#if DEBUG

/// A tiny dance database with the same tables and columns the app reads, shared by the unit and UI tests.
///
/// Dances: 1 Alpha Reel, 2 "Beta Strathspey, The", 3 Gamma Jig (little data), 4 Delta Waltz.
/// Books: 1 holds dances 1-3; 2 holds dances 2-4.
nonisolated enum TestFixture {
    static let version = "20991231"

    static let diagramPNG = Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAPAAAACgCAYAAAAy2+FlAAABbElEQVR42u3TMQ0AAAjAMOSgCXU4BRFcJD1qYMkiqwf4KUQAAwMGBgwMBgYMDBgYMDAYGDAwYGAwMGBgwMCAgcHAgIEBAwMGBgMDBgYMDAYGDAwYGDAwGBgwMGBgwMBgYMDAgIHBwICBAQMDBgYDAwYGDAwGFgEMDBgYMDAYGDAwYGDAwGBgwMCAgcHAgIEBAwMGBgMDBgYMDBgYDAwYGDAwGBgwMGBgwMBgYMDAgIEBA4OBAQMDBgYDAwYGDAwYGAwMGBgwMBgYMDBgYMDAYGDAwICBAQODgQEDAwYGAwMGBgwMGBgMDBgYMDBgYDAwYGDAwGBgwMCAgQEDg4EBAwMGBgwMBgYMDBgYDAwYGDAwYGAwMGBgwMBgYMDAgIEBA4OBAQMDBgYMDAYGDAwYGAwMGBgwMGBgMDBgYMDAgIHBwICBAQODgQEDAwYGDAwGBgwMGBgMLAIYGDAwYGAwMGBgwMCAgcHAgIGBmwUpaGiyVngO+gAAAABJRU5ErkJggg==")!

    static let sql = #"""
    CREATE TABLE metadata (id INTEGER PRIMARY KEY, key TEXT, value TEXT);
    CREATE TABLE dancetype (id INTEGER, name TEXT, short_name TEXT, rectype INTEGER, dnctype INTEGER);
    CREATE TABLE shape (id INTEGER, name TEXT, shortname TEXT);
    CREATE TABLE person (id INTEGER, name TEXT);
    CREATE TABLE couples (id INTEGER, name TEXT);
    CREATE TABLE progression (id INTEGER, name TEXT);
    CREATE TABLE dance (
        id INTEGER, name TEXT, ucname TEXT, barsperrepeat INTEGER, intensity INTEGER, intensity_per_turn INTEGER,
        intensity_bars TEXT, devised TEXT, notes TEXT, couples_id INTEGER, devisor_id INTEGER, progression_id INTEGER,
        shape_id INTEGER, type_id INTEGER, rscds_grade INTEGER);
    CREATE TABLE dancealias (id INTEGER, name TEXT, ucname TEXT, status INTEGER, dance_id INTEGER);
    CREATE TABLE dancecribsource (id INTEGER, name TEXT);
    CREATE TABLE dancecrib (id INTEGER, text TEXT, reliability INTEGER, dance_id INTEGER, source_id INTEGER);
    CREATE TABLE publication (
        id INTEGER, name TEXT, shortname TEXT, rscds INTEGER, hasdances INTEGER, hastunes INTEGER, onpaper INTEGER,
        year INTEGER, notes TEXT, devisor_id INTEGER);
    CREATE TABLE publicationurl (id INTEGER, url TEXT, priority INTEGER, publication_id INTEGER, invalid INTEGER);
    CREATE TABLE dancespublicationsmap (id INTEGER, number INTEGER, dance_id INTEGER, publication_id INTEGER, page INTEGER);
    CREATE TABLE formation (id INTEGER, name TEXT);
    CREATE TABLE dancesformationsmap (id INTEGER, number INTEGER, instancenum INTEGER, dance_id INTEGER, formation_id INTEGER);
    CREATE TABLE step (id INTEGER, name TEXT);
    CREATE TABLE dancesstepsmap (id INTEGER, dance_id INTEGER, step_id INTEGER);
    CREATE TABLE recording (id INTEGER, name TEXT, artist_id INTEGER);
    CREATE TABLE dancesrecordingsmap (id INTEGER, dance_id INTEGER, recording_id INTEGER);
    CREATE TABLE album (id INTEGER, name TEXT);
    CREATE TABLE albumsrecordingsmap (id INTEGER, album_id INTEGER, recording_id INTEGER);
    CREATE TABLE dancediagram (id INTEGER, reliability INTEGER, dance_id INTEGER, aspect_ratio REAL);
    CREATE TABLE dancevideo (
        id INTEGER, number INTEGER, quality TEXT, comment TEXT, published INTEGER, source TEXT, external TEXT,
        dance_id INTEGER, credit TEXT, editors_pick INTEGER);
    CREATE TABLE danceurl (id INTEGER, url TEXT, priority INTEGER, dance_id INTEGER, invalid INTEGER);

    INSERT INTO metadata VALUES (1, 'dump_version', '20991231');
    INSERT INTO dancetype VALUES (1, 'Reel', 'R', 0, 1), (2, 'Strathspey', 'S', 0, 1), (3, 'Jig', 'J', 0, 1), (4, 'Waltz', 'W', 0, 1);
    INSERT INTO shape VALUES (1, 'Longwise 3 couples', '3L'), (2, 'Square set', 'Sq');
    INSERT INTO person VALUES (1, 'Test Devisor'), (2, 'Test Band');
    INSERT INTO couples VALUES (1, '3 couples');
    INSERT INTO progression VALUES (1, '2 3 1');

    INSERT INTO dance VALUES
      (1, 'Alpha Reel', 'ALPHA REEL', 32, 70, 55, '800 888 440 888', '2001-05-01', 'A lively test reel.', 1, 1, 1, 1, 1, 0),
      (2, 'Beta Strathspey, The', 'BETA STRATHSPEY, THE', 32, 45, 40, '888 800 888 440', '1999-01-01', '', 1, 1, 1, 1, 2, 0),
      (3, 'Gamma Jig', 'GAMMA JIG', 32, -1, -1, '', NULL, '', NULL, 1, NULL, 1, 3, 0),
      (4, 'Delta Waltz', 'DELTA WALTZ', 24, 30, 30, '88 44 88', NULL, '', 1, 1, 1, 2, 4, 0);
    INSERT INTO dancealias VALUES (1, 'Alfa Reel', 'ALFA REEL', 1, 1);

    INSERT INTO dancecribsource VALUES (1, 'RSCDS'), (2, 'Test Cribs');
    INSERT INTO dancecrib VALUES
      (1, '1-8 :: 1s turn RH and cast
    9-16 :: 1s dance a reel of three on the sides
    17-24 :: 1s set and link
    25-32 :: 1s dance the figure of eight', 5, 1, 1),
      (2, 'First couple dance down and up again.', 3, 1, 2),
      (3, '1-8 :: 1s set and cast
    9-16 :: 2s set and cast', 5, 2, 1),
      (4, 'Gamma crib text.', 5, 3, 1);

    INSERT INTO publication VALUES
      (1, 'Test Book One', 'TB1', 1, 1, 0, 1, 2000, '', 1),
      (2, 'Test Book Two', 'TB2', 0, 1, 1, 1, 2010, '', 1);
    INSERT INTO publicationurl VALUES (1, 'https://example.com/book-one', 1, 1, 0);
    INSERT INTO dancespublicationsmap VALUES
      (1, 1, 1, 1, 10), (2, 2, 2, 1, 12), (3, 3, 3, 1, 14),
      (4, 1, 2, 2, 5), (5, 2, 3, 2, 7), (6, 3, 4, 2, 9);

    INSERT INTO formation VALUES (1, 'Reel of three'), (2, 'Set and link');
    INSERT INTO dancesformationsmap VALUES (1, 1, 1, 1, 1), (2, 2, 1, 1, 2);
    INSERT INTO step VALUES (1, 'Pas de Basque'), (2, 'Strathspey travelling step');
    INSERT INTO dancesstepsmap VALUES (1, 1, 1), (2, 2, 2);

    INSERT INTO recording VALUES (1, 'Alpha Tune Set', 2), (2, 'Another Tune Set', 2);
    INSERT INTO album VALUES (1, 'Test Album');
    INSERT INTO albumsrecordingsmap VALUES (1, 1, 1);
    INSERT INTO dancesrecordingsmap VALUES (1, 1, 1), (2, 1, 2), (3, 2, 1);

    INSERT INTO dancediagram VALUES (1, 5, 1, 1.5), (2, 5, 2, 1.5), (3, 3, 2, 1.2);

    INSERT INTO dancevideo VALUES
      (1, 1, 'B', 'Demo', 1, 'Y', 'vid1AAAAAAA', 1, 'Club A', 0),
      (2, 2, 'A', 'Best quality', 1, 'Y', 'vid2AAAAAAA', 1, 'Club B', 0),
      (3, 3, 'C', 'Low quality', 1, 'V', '123456', 1, 'Club C', 0),
      (4, 4, 'B', 'Another', 1, 'Y', 'vid4AAAAAAA', 1, 'Club D', 0),
      (5, 5, 'A', 'Also good', 1, 'Y', 'vid5AAAAAAA', 1, 'Club E', 0),
      (6, 6, 'B', 'Sixth', 1, 'Y', 'vid6AAAAAAA', 1, 'Club F', 0),
      (7, 1, 'A', 'Unpublished', 0, 'Y', 'vid7AAAAAAA', 1, 'Club G', 0),
      (8, 1, 'A', 'Beta video', 1, 'Y', 'vid8AAAAAAA', 2, 'Club H', 0),
      (9, 2, 'B', 'Beta video two', 1, 'Y', 'vid9AAAAAAA', 2, 'Club I', 0);

    INSERT INTO danceurl VALUES (1, 'https://example.com/alpha', 1, 1, 0), (2, 'https://example.com/broken', 2, 1, 1);
    """#

    /// Writes the fixture SQL to a temporary file, ready for `DanceDatabase.importDump`.
    static func writeSQL() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appending(path: "fixture-\(UUID().uuidString).sql")
        try sql.write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    /// Installs the fixture into the given database.
    static func install(into database: DanceDatabase) async throws {
        let file = try writeSQL()
        defer { try? FileManager.default.removeItem(at: file) }
        try await database.importDump(at: file)
    }

    static let publicListSummary = DanceListSummary(
        id: 9100,
        name: "Fixture Public Class",
        owner: "fixtureteacher",
        ownerFullname: "Fixture Teacher",
        type: "Class",
        date: "2026-12-05",
        itemCount: 2
    )

    static let publicList = DanceList(
        id: 9100,
        name: "Fixture Public Class",
        owner: "fixtureteacher",
        ownerFullname: "Fixture Teacher",
        type: "Class",
        date: "2026-12-05",
        notes: "A locally served UI-test list.",
        timeBase: nil,
        items: [
            DanceListItem(
                id: 1,
                number: 1,
                type: "D",
                description: nil,
                dance: Dance(id: 1, name: "Alpha Reel", displayname: "Alpha Reel", type: "R32", set: "3L", source: nil),
                notes: nil,
                scratch: false,
                time: 0,
                recordings: []
            ),
            DanceListItem(
                id: 2,
                number: 2,
                type: "D",
                description: nil,
                dance: Dance(id: 2, name: "Beta Strathspey, The", displayname: "The Beta Strathspey", type: "S32", set: "3L", source: nil),
                notes: nil,
                scratch: false,
                time: 0,
                recordings: []
            )
        ]
    )

    /// A class with dances of each type, a heading, a break, a note and a step practice, in this order.
    @MainActor
    static func seedPersonalData(_ context: ModelContext) {
        let plan = ClassPlan(name: "Test Class", notes: "Fixture class")
        plan.append(ClassPlanItem(kind: .heading, text: "Warm Up"))
        plan.append(ClassPlanItem(dance: DanceSummary(id: 1, name: "Alpha Reel", type: "Reel", bars: 32, shape: "3L", devisor: "Test Devisor")))
        plan.append(ClassPlanItem(kind: .programme, text: "Tea Break"))
        plan.append(ClassPlanItem(dance: DanceSummary(id: 2, name: "Beta Strathspey, The", type: "Strathspey", bars: 32, shape: "3L", devisor: "Test Devisor")))
        plan.append(ClassPlanItem(kind: .note, text: "Thank the pianist"))
        // API-style type code, as items copied from public lists have.
        plan.append(ClassPlanItem(dance: DanceSummary(id: 3, name: "Gamma Jig", type: "J32", bars: 32, shape: "3L", devisor: "Test Devisor")))
        plan.append(ClassPlanItem(kind: .step, text: "Pas de Basque"))
        context.insert(plan)

        let subscription = ListSubscription(owner: "fixtureteacher", ownerName: "Fixture Teacher")
        context.insert(subscription)
        func summary(_ id: Int, _ name: String, _ date: String) -> DanceListSummary {
            DanceListSummary(id: id, name: name, owner: "fixtureteacher", ownerFullname: "Fixture Teacher", type: "Class", date: date, itemCount: 8)
        }
        context.insert(SubscribedList(summary: summary(9001, "Subscribed Spring Class", "2026-04-01"), isDismissed: false))
        context.insert(SubscribedList(summary: summary(9002, "Subscribed Autumn Class", "2026-10-01"), isDismissed: false))
        context.insert(SubscribedList(summary: summary(9003, "Subscribed Hidden Class", "2026-06-01"), isDismissed: true))
        try? context.save()
    }
}

#endif
