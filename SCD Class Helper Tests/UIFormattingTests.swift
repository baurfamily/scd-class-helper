import Foundation
import Testing
@testable import SCD_Class_Helper

struct UIFormattingTests {
    @Test func danceCountShowsTotalOnlyForBookFilter() {
        let count = 1200.formatted()
        let total = 23000.formatted()
        #expect(DanceSearchView.DanceSearchCount.subtitle(resultCount: 1200, totalCount: 23000, isBookFiltered: true) == "\(count) (out of \(total)) dances")
        #expect(DanceSearchView.DanceSearchCount.subtitle(resultCount: 1200, totalCount: 23000, isBookFiltered: false) == "\(count) dances")
    }
}
