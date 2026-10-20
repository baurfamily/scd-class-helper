import Foundation
import Testing
@testable import SCD_Class_Helper

/// Runs queries against the fixture database, a tiny copy with the same tables the app reads.
struct DanceDatabaseTests {
    private func makeDatabase() async throws -> DanceDatabase {
        let url = FileManager.default.temporaryDirectory
            .appending(path: "dbtest-\(UUID().uuidString)", directoryHint: .isDirectory)
            .appending(path: "scddb.sqlite")
        let database = DanceDatabase(fileURL: url)
        try await TestFixture.install(into: database)
        return database
    }

    @Test func importReportsVersionAndCount() async throws {
        let db = try await makeDatabase()
        #expect(try await db.dumpVersion() == TestFixture.version)
        #expect(try await db.danceCount() == 4)
    }

    @Test func missingDatabaseThrows() async {
        let url = FileManager.default.temporaryDirectory.appending(path: "none-\(UUID().uuidString)/scddb.sqlite")
        let db = DanceDatabase(fileURL: url)
        await #expect(throws: DanceDatabaseError.self) { try await db.danceCount() }
    }

    @Test func searchByNameIsCaseInsensitive() async throws {
        let db = try await makeDatabase()
        let results = try await db.search(text: "alpha")
        #expect(results.map(\.id) == [1])
        #expect(results.first?.kind == .reel)
    }

    @Test func searchFindsAliases() async throws {
        let db = try await makeDatabase()
        #expect(try await db.search(text: "alfa").map(\.id) == [1])
    }

    @Test func searchFiltersByTypeAndBook() async throws {
        let db = try await makeDatabase()
        #expect(try await db.search(text: "", filter: DanceFilter(type: "Jig")).map(\.id) == [3])
        #expect(try await db.search(text: "", publicationIDs: [2]).map(\.id) == [2, 4, 3])
        #expect(try await db.search(text: "", limit: 2).count == 2)
    }

    @Test func searchSortsByName() async throws {
        let db = try await makeDatabase()
        #expect(try await db.search(text: "").map(\.id) == [1, 2, 4, 3].sorted { name($0) < name($1) })
    }

    private func name(_ id: Int) -> String { ["", "ALPHA", "BETA", "GAMMA", "DELTA"][id] }

    @Test func typesListsDanceTypes() async throws {
        let db = try await makeDatabase()
        #expect(try await db.danceTypes() == ["Jig", "Reel", "Strathspey", "Waltz"])
    }

    @Test func searchFiltersByFormation() async throws {
        let db = try await makeDatabase()
        #expect(try await db.search(text: "", filter: DanceFilter(formation: "Reel of three")).map(\.id) == [1])
        #expect(try await db.search(text: "", filter: DanceFilter(formation: "Nothing")).isEmpty)
    }

    @Test func searchFiltersBySetType() async throws {
        let db = try await makeDatabase()
        #expect(try await db.search(text: "", filter: DanceFilter(shape: DanceFilter.anyLongwise)).map(\.id) == [1, 2, 3])
        #expect(try await db.search(text: "", filter: DanceFilter(shape: "Square set")).map(\.id) == [4])
    }

    @Test func searchFiltersByIntensityBand() async throws {
        let db = try await makeDatabase()
        #expect(try await db.search(text: "", filter: DanceFilter(intensity: .low)).map(\.id) == [2, 4])
        #expect(try await db.search(text: "", filter: DanceFilter(intensity: .medium)).isEmpty)
        #expect(try await db.search(text: "", filter: DanceFilter(intensity: .high)).map(\.id) == [1])
        #expect(try await db.search(text: "", filter: DanceFilter(intensity: .veryHigh)).isEmpty)
    }

    @Test func searchCombinesFiltersAndBars() async throws {
        let db = try await makeDatabase()
        #expect(try await db.search(text: "", filter: DanceFilter(bars: 24)).map(\.id) == [4])
        #expect(try await db.search(text: "", filter: DanceFilter(type: "Reel", intensity: .low)).isEmpty)
        #expect(try await db.search(text: "", filter: DanceFilter(type: "Reel", shape: DanceFilter.anyLongwise)).map(\.id) == [1])
    }

    @Test func filterOptionsListWhatTheDatabaseHas() async throws {
        let db = try await makeDatabase()
        let options = try await db.filterOptions()
        #expect(options.types == ["Jig", "Reel", "Strathspey", "Waltz"])
        #expect(options.formations == ["Reel of three", "Set and link"])
        #expect(options.shapes == [DanceFilter.anyLongwise, "Longwise 3 couples", "Square set"])
    }

    @Test func intensityBandsCoverTheWholeScale() {
        let covered = IntensityLevel.allCases.flatMap { Array($0.range) }
        #expect(covered == Array(0...100))
    }

    @Test func publicationsAndTheirDances() async throws {
        let db = try await makeDatabase()
        let books = try await db.searchPublications(text: "", ids: nil)
        #expect(books.map(\.name) == ["Test Book One", "Test Book Two"])
        #expect(books.map(\.danceCount) == [3, 3])
        #expect(try await db.dances(inPublication: 2).map(\.id) == [2, 3, 4])
        let detail = try #require(try await db.publicationDetail(id: 1))
        #expect(detail.urls == ["https://example.com/book-one"])
        #expect(detail.isRSCDS)
    }

    @Test func detailIncludesRelatedData() async throws {
        let db = try await makeDatabase()
        let detail = try #require(try await db.detail(id: 1))
        #expect(detail.summary.name == "Alpha Reel")
        #expect(detail.intensity == 70)
        #expect(detail.intensityPerTurn == 55)
        #expect(detail.intensityBars == "800 888 440 888")
        #expect(detail.formations == ["Reel of three", "Set and link"])
        #expect(detail.steps == ["Pas de Basque"])
        #expect(detail.publications.map(\.number) == [1])
        #expect(detail.diagram?.aspectRatio == 1.5)
        #expect(detail.recordings.count == 2)
        #expect(detail.recordings.first?.album == "Test Album")
    }

    @Test func cribsAreBestFirst() async throws {
        let db = try await makeDatabase()
        let cribs = try #require(try await db.detail(id: 1)).cribs
        #expect(cribs.map(\.source) == ["RSCDS", "Test Cribs"])
        #expect(cribs.map(\.sourceID) == [1, 2])
    }

    @Test func cribSourcesIncludeAvailableCounts() async throws {
        let db = try await makeDatabase()
        #expect(try await db.cribSources() == [
            DanceCribSource(id: 1, name: "RSCDS", cribCount: 3),
            DanceCribSource(id: 2, name: "Test Cribs", cribCount: 1),
        ])
    }

    @Test func diagramSourcesIncludeAvailableCounts() async throws {
        let db = try await makeDatabase()
        #expect(try await db.diagramSources() == [
            DanceDiagramSource(id: DanceDiagramPreferences.keithRoseSourceID, name: "Keith Rose", diagramCount: 2)
        ])
    }

    @Test func videosAreBestQualityFirst() async throws {
        let db = try await makeDatabase()
        let videos = try #require(try await db.detail(id: 1)).videos
        // Quality A, then B, then C; unpublished videos are left out.
        #expect(videos.map(\.id) == [2, 5, 1, 4, 6, 3])
        #expect(videos.last?.url.absoluteString == "https://vimeo.com/123456")
        #expect(videos.first?.url.absoluteString == "https://www.youtube.com/watch?v=vid2AAAAAAA")
    }

    @Test func linksSkipInvalidOnes() async throws {
        let db = try await makeDatabase()
        let links = try #require(try await db.detail(id: 1)).links
        #expect(links.map(\.url.absoluteString) == ["https://example.com/alpha"])
    }

    @Test func sparseDanceHasPlaceholders() async throws {
        let db = try await makeDatabase()
        let detail = try #require(try await db.detail(id: 3))
        #expect(detail.intensity == -1)
        #expect(detail.devised == nil)
        #expect(detail.diagram == nil)
        #expect(detail.videos.isEmpty && detail.links.isEmpty && detail.recordings.isEmpty)
    }

    @Test func unknownDanceIsNil() async throws {
        let db = try await makeDatabase()
        #expect(try await db.detail(id: 999) == nil)
    }

    @Test func diagramBatchPicksBestPerDance() async throws {
        let db = try await makeDatabase()
        let diagrams = try await db.diagrams(forDanceIDs: [1, 2, 3])
        #expect(Set(diagrams.keys) == [1, 2])
        #expect(diagrams[1]?.aspectRatio == 1.5)
        #expect(try await db.diagrams(forDanceIDs: []).isEmpty)
    }

    @Test func booksNeededUsesAllowedBooks() async throws {
        let db = try await makeDatabase()
        let all = try await db.search(text: "")
        let any = try await db.booksNeeded(for: all, allowedBooks: nil)
        #expect(any.books.count == 2)
        #expect(any.missing.isEmpty)

        let onlyOne = try await db.booksNeeded(for: all, allowedBooks: [1])
        #expect(onlyOne.books.map(\.id) == [1])
        #expect(onlyOne.missing.map(\.danceName) == ["Delta Waltz"])
        #expect(onlyOne.missing.first?.otherBooks == ["Test Book Two"])
    }

    @Test func resolvesDancesAndBooksFromExports() async throws {
        let db = try await makeDatabase()
        #expect(try await db.resolveDance(id: 1, name: "alpha reel")?.id == 1)
        // The ID no longer matches, so fall back to the name.
        #expect(try await db.resolveDance(id: 999, name: "Gamma Jig")?.id == 3)
        #expect(try await db.resolveDance(id: 1, name: "Nonexistent") == nil)
        #expect(try await db.resolvePublication(id: 2, name: "Test Book Two")?.id == 2)
        #expect(try await db.resolvePublication(id: 99, name: "test book one")?.id == 1)
    }

    @Test func snapshotValidationRejectsWrongVersion() async throws {
        let source = try await makeDatabase()
        let target = DanceDatabase(fileURL: FileManager.default.temporaryDirectory
            .appending(path: "snap-\(UUID().uuidString)/scddb.sqlite"))
        await #expect(throws: DanceDatabaseError.self) {
            try await target.installSnapshot(at: source.fileURL, expectedVersion: "1")
        }
        // The fixture is deliberately small, so it also fails the size check.
        await #expect(throws: DanceDatabaseError.self) {
            try await target.installSnapshot(at: source.fileURL, expectedVersion: TestFixture.version)
        }
        #expect(!target.isInstalled)
    }
}
