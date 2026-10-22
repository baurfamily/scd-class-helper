import Foundation
import Testing
@testable import SCD_Class_Helper

struct MusicMatchingTests {
    private func target(kind: DanceKind = .reel, bars: Int = 32, shape: String = "3/4L", couples: Int = 3) -> MusicMatching.Target {
        MusicMatching.Target(
            recordings: [("Flowers of Edinburgh", "Hunter, Alastair & his Caledonian Ceilidh Band")],
            kind: kind,
            bars: bars,
            firstNumbers: MusicMatching.firstNumbers(shape: shape, couples: couples)
        )
    }

    @Test(arguments: [("3/4L", 3, 4), ("4L", 3, 4), ("L4", 3, 4), ("3L", 3, 3), ("", 3, 3), ("", 0, 0)])
    func formationCouples(shape: String, couples: Int, expected: Int) {
        #expect(MusicMatching.formationCouples(shape: shape, couples: couples) == expected)
    }

    @Test func sizesUseCouplesOrTwiceThat() {
        #expect(MusicMatching.firstNumbers(shape: "4L", couples: 3) == [4, 8])
        #expect(MusicMatching.firstNumbers(shape: "3L", couples: 3) == [3, 6])
    }

    @Test func officialRecordingNeedsNameAndBand() {
        let result = MusicMatching.category(title: "Flowers of Edinburgh", artist: "Alastair Hunter", target: target())
        #expect(result == .official)
    }

    @Test func sameNameOtherBand() {
        #expect(MusicMatching.category(title: "Flowers of Edinburgh", artist: "Some Band", target: target()) == .nameOnly)
        #expect(MusicMatching.category(title: "Flowers of Edinburgh (8x32)", artist: "Some Band", target: target()) == .nameAndSize)
    }

    @Test func wrongSizeFallsBackToNameOnly() {
        #expect(MusicMatching.category(title: "Flowers of Edinburgh 6x32", artist: "Some Band", target: target()) == .nameOnly)
        #expect(MusicMatching.category(title: "Flowers of Edinburgh 8x40", artist: "Some Band", target: target()) == .nameOnly)
    }

    @Test(arguments: ["Reel 8x32", "R 8x32", "Some Tune (R 8 x 32)", "Some Tune [Reel (4x32)]", "Tune - R8x32", "8x32 Reel"])
    func typeAndSizeMatches(title: String) {
        #expect(MusicMatching.category(title: title, artist: "Anyone", target: target()) == .typeAndSize)
    }

    @Test(arguments: ["Jig 8x32", "Reel 8x40", "Reel 5x32", "Brass Reeling 8x32", "Some Tune"])
    func typeAndSizeRejects(title: String) {
        #expect(MusicMatching.category(title: title, artist: "Anyone", target: target()) == nil)
    }

    @Test func artistNamesAreCleanedForSearch() {
        #expect(MusicMatching.searchableArtist("Hunter, Alastair & his Caledonian Ceilidh Band") == "Alastair Hunter")
        #expect(MusicMatching.searchableArtist("Muriel Johnstone") == "Muriel Johnstone")
    }

    @Test func typeQueriesCoverBothSizes() {
        #expect(MusicMatching.typeQueries(target: target()) == ["Reel 8x32", "R 8x32", "Reel 4x32", "R 4x32"])
    }
}
