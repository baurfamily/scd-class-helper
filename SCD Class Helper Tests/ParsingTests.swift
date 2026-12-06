import Foundation
import Testing
@testable import SCD_Class_Helper

struct DanceKindTests {
    @Test(arguments: [
        ("Reel", DanceKind.reel), ("Jig", .jig), ("Strathspey", .strathspey), ("Medley", .medley),
        ("R32", .reel), ("J32", .jig), ("S32", .strathspey), ("M64", .medley),
        ("Hornpipe", .other("Hornpipe")), ("Waltz", .other("Waltz")), ("W24", .other("Waltz")),
        ("h32", .other("Step")), ("Step", .other("Step")),
        ("Reel or Jig", .unknown), ("", .unknown),
    ])
    func parses(type: String, expected: DanceKind) {
        #expect(DanceKind(type) == expected)
    }

    @Test func labelsSpellOutUncommonTypes() {
        #expect(DanceKind.reel.label == "R")
        #expect(DanceKind.jig.label == "J")
        #expect(DanceKind.strathspey.label == "S")
        #expect(DanceKind.other("Waltz").label == "Waltz")
        #expect(DanceKind.unknown.label == "")
    }

    @Test func colorsFollowConvention() {
        func summary(_ type: String) -> DanceSummary { DanceSummary(id: 1, name: "X", type: type, bars: 32, shape: "", devisor: "") }
        #expect(summary("Reel").typeColor != nil)
        #expect(summary("R32").typeColor == summary("Reel").typeColor)
        #expect(summary("J32").typeColor == summary("Jig").typeColor)
        #expect(summary("S32").typeColor == summary("Strathspey").typeColor)
        #expect(summary("Reel").typeColor != summary("Jig").typeColor)
        #expect(summary("Reel").typeColor != summary("Strathspey").typeColor)
        #expect(summary("Reel or Jig").typeColor == nil)
    }

    @Test func titleShowsTypeAndMovesArticle() {
        let dance = DanceSummary(id: 2, name: "Beta Strathspey, The", type: "Strathspey", bars: 32, shape: "", devisor: "")
        #expect(dance.titleWithType == "The Beta Strathspey (S)")
        let unknown = DanceSummary(id: 3, name: "Mystery", type: "", bars: 0, shape: "", devisor: "")
        #expect(unknown.titleWithType == "Mystery")
    }
}

struct TextHelperTests {
    @Test func movesTrailingArticle() {
        #expect("Happy Meeting, The".movingTrailingArticleToFront == "The Happy Meeting")
        #expect("Plain Name".movingTrailingArticleToFront == "Plain Name")
    }

    @Test func decodesEntities() {
        #expect("Tom &amp; Jerry".decodingHTMLEntities == "Tom & Jerry")
        #expect("Caf&#233;".decodingHTMLEntities == "Café")
        #expect("&#x41;".decodingHTMLEntities == "A")
        #expect("&quot;Quoted&quot;".decodingHTMLEntities == "\"Quoted\"")
        #expect("&amp;lt;".decodingHTMLEntities == "&lt;")
        #expect("no entities".decodingHTMLEntities == "no entities")
    }

    @Test func staleSnapshots() {
        let now = Calendar(identifier: .gregorian).date(from: DateComponents(year: 2025, month: 2, day: 10))!
        #expect(SharedSnapshot.isStale("20250101", now: now))
        #expect(!SharedSnapshot.isStale("20250206", now: now))
        #expect(!SharedSnapshot.isStale("garbage", now: now))
    }
}

struct DanceDetailSectionTests {
    @Test func defaultsToStandardOrderWithDetailsInTheSummary() {
        #expect(DanceDetailSection.ordered(from: "") == DanceDetailSection.allCases)
        #expect(DanceDetailSection.visible(from: DanceDetailSection.defaultVisibleStorage) == DanceDetailSection.teacherDefault)
        #expect(!DanceDetailSection.teacherDefault.contains(.details))
    }

    @Test func restoresMissingAndInvalidOrderEntries() {
        #expect(DanceDetailSection.ordered(from: "videos,unknown,summary,videos") == [
            .videos, .intensity, .details, .formations, .steps, .notes, .teachingNotes, .attachments,
            .cribs, .diagram, .recordings, .links
        ])
    }

    @Test func visibilityCanSelectSectionsIndependently() {
        #expect(DanceDetailSection.visible(from: "intensity,recordings") == [.intensity, .recordings])
        #expect(DanceDetailSection.visible(from: "").isEmpty)
    }

    @Test func onlySummaryPartsCanMoveToTheDrillDown() {
        #expect(DanceDetailSection.allCases.filter { !$0.isSummaryPart } == [.cribs, .diagram, .videos, .recordings, .links])
    }

    @Test func dancersKeepIntensityButNotTeachingToolsOnTheMainPage() throws {
        let defaults = try #require(UserDefaults(suiteName: "UserRoleTests"))
        defer { defaults.removePersistentDomain(forName: "UserRoleTests") }
        UserRole.dancer.apply(to: defaults)
        let stored = defaults.string(forKey: DanceDetailSection.visibilityKey) ?? ""
        #expect(DanceDetailSection.visible(from: stored) == [.intensity, .cribs, .diagram, .videos, .links])
        #expect(!defaults.bool(forKey: BookTracking.key))
        #expect(defaults.string(forKey: UserRole.selectedRoleKey) == UserRole.dancer.rawValue)
        UserRole.teacher.apply(to: defaults)
        #expect(defaults.bool(forKey: BookTracking.key))
        #expect(defaults.string(forKey: UserRole.selectedRoleKey) == UserRole.teacher.rawValue)
        let teacher = defaults.string(forKey: DanceDetailSection.visibilityKey) ?? ""
        #expect(DanceDetailSection.visible(from: teacher) == DanceDetailSection.teacherDefault)
    }
}

struct DanceCribPreferencesTests {
    private let sources = [
        DanceCribSource(id: 1, name: "RSCDS", cribCount: 10),
        DanceCribSource(id: 2, name: "E-cribs", cribCount: 20),
        DanceCribSource(id: 3, name: "MiniCribs", cribCount: 30),
    ]

    @Test func ordersSourcesByPreferenceAndAppendsNewSources() {
        #expect(DanceCribPreferences.orderedSources(sources, from: "2,1,2") == [
            sources[1], sources[0], sources[2]
        ])
    }

    @Test func prioritizesEnabledCribsAndPreservesSourceOrder() {
        let cribs = [
            DanceDetail.Crib(id: 10, sourceID: 1, source: "RSCDS", text: "First"),
            DanceDetail.Crib(id: 20, sourceID: 2, source: "E-cribs", text: "Second"),
            DanceDetail.Crib(id: 21, sourceID: 2, source: "E-cribs", text: "Third"),
            DanceDetail.Crib(id: 30, sourceID: 3, source: "MiniCribs", text: "Fourth"),
        ]

        let ordered = DanceCribPreferences.orderedCribs(cribs, order: "2,1,3", excluded: [3])

        #expect(ordered.map(\.id) == [20, 21, 10])
        #expect(ordered.map(\.index) == [1, 2, 0])
    }
}

struct DanceDiagramPreferencesTests {
    @Test func ordersSourcesAndDefaultsToEnabled() {
        let sources = [DanceDiagramSource(id: 1, name: "Keith Rose", diagramCount: 10)]
        #expect(DanceDiagramPreferences.orderedSources(sources, from: "").map(\.id) == [1])
        #expect(DanceDiagramPreferences.excludedSourceIDs(from: "").isEmpty)
        #expect(DanceDiagramPreferences.excludedSourceIDs(from: "1,invalid") == [1])
    }
}

struct CribParserTests {
    @Test func parsesBarRanges() throws {
        let text = """
        1-8 :: 1s turn RH and cast
        9-16 :: 1s dance a reel of three
        while 2s set

        17-32 :: Repeat
        """
        let crib = try #require(ParsedCrib(text: text, totalBars: 32))
        #expect(crib.rows.map(\.bars) == ["1–8", "9–16", "17–32"])
        #expect(crib.rows[1].lines == ["1s dance a reel of three", "while 2s set"])
    }

    @Test func fillsMissingEndFromNextRow() throws {
        let crib = try #require(ParsedCrib(text: "1- :: First\n9- :: Second", totalBars: 16))
        #expect(crib.rows.map(\.bars) == ["1–8", "9–16"])
    }

    @Test func collectsFootnote() throws {
        let crib = try #require(ParsedCrib(text: "1-8 :: A\n9-16 :: B\n\nRepeat from new positions", totalBars: 16))
        #expect(crib.footnote == "Repeat from new positions")
    }

    @Test func rejectsFreeformText() {
        #expect(ParsedCrib(text: "First couple dance down and up again.", totalBars: 32) == nil)
        #expect(ParsedCrib(text: "", totalBars: 32) == nil)
    }
}

struct IntensityTests {
    @Test func parsesProfile() throws {
        let profile = try #require(IntensityProfile("800 888 440 888"))
        #expect(profile.couples == 3)
        #expect(profile.phrases.count == 4)
        #expect(profile.percent(couple: 0, bars: 32) == 88)
        #expect(profile.percent(couple: 2, bars: 32) == 50)
    }

    @Test func rejectsBadProfiles() {
        #expect(IntensityProfile("") == nil)
        #expect(IntensityProfile("800") == nil)
        #expect(IntensityProfile("800 88") == nil)
    }

    @Test func summaryText() {
        #expect(IntensitySummary.text(perTurn: 40, wholeDance: 70) == "40% (1 turn), 70% (whole dance)")
        #expect(IntensitySummary.text(perTurn: -1, wholeDance: 70) == "70% (whole dance)")
        #expect(IntensitySummary.text(perTurn: -1, wholeDance: -1) == "")
    }
}

struct BookPlannerTests {
    private func dance(_ id: Int) -> DanceSummary {
        DanceSummary(id: id, name: "Dance \(id)", type: "Reel", bars: 32, shape: "", devisor: "")
    }

    private func entry(_ dance: Int, _ book: Int, number: Int = 1) -> DancePublicationEntry {
        DancePublicationEntry(danceID: dance, publicationID: book, publicationName: "Book \(book)", number: number, page: number)
    }

    @Test func picksFewestBooks() {
        let entries = [entry(1, 1), entry(2, 1), entry(2, 2), entry(3, 2), entry(3, 3), entry(1, 3)]
        let plan = BookPlanner.plan(dances: [dance(1), dance(2), dance(3)], entries: entries, allowedBooks: nil)
        #expect(plan.books.count == 2)
        #expect(plan.missing.isEmpty)
        #expect(plan.books.flatMap(\.entries).count == 3)
    }

    @Test func reportsMissingDancesWithOtherBooks() {
        let plan = BookPlanner.plan(dances: [dance(1), dance(2)], entries: [entry(1, 1), entry(2, 2)], allowedBooks: [1])
        #expect(plan.books.map(\.id) == [1])
        #expect(plan.missing.map(\.id) == [2])
        #expect(plan.missing.first?.otherBooks == ["Book 2"])
    }

    @Test func ignoresDuplicateDances() {
        let plan = BookPlanner.plan(dances: [dance(1), dance(1)], entries: [entry(1, 1)], allowedBooks: nil)
        #expect(plan.books.first?.entries.count == 1)
    }

    @Test func emptyInput() {
        let plan = BookPlanner.plan(dances: [], entries: [], allowedBooks: nil)
        #expect(plan.books.isEmpty && plan.missing.isEmpty)
    }
}
