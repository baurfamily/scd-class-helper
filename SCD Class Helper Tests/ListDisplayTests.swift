import Foundation
import Testing
@testable import SCD_Class_Helper

struct ListDisplayTests {
    private func item(_ id: Int, title: String = "") -> ListDisplayItem {
        ListDisplayItem(
            id: String(id),
            title: title.isEmpty ? "Item \(id)" : title,
            details: "",
            kindLabel: "",
            symbolName: "",
            typeColor: nil
        )
    }

    @Test func snapshotUsesOnePreviousAndThreeUpcomingItems() {
        let snapshot = ListDisplaySnapshot(
            listName: "Friday Class",
            items: (1...7).map { item($0) },
            selectedItemID: "3"
        )

        #expect(snapshot.previous?.id == "2")
        #expect(snapshot.current?.id == "3")
        #expect(snapshot.upcoming.map(\.id) == ["4", "5", "6"])
    }

    @Test func snapshotTracksExactOccurrenceOfRepeatedDance() {
        let repeatedA = ListDisplayItem(id: "plan:1", title: "Mairi's Wedding", details: "Reel", kindLabel: "", symbolName: "", typeColor: nil)
        let middle = ListDisplayItem(id: "plan:2", title: "Break", details: "", kindLabel: "Programme Item", symbolName: "", typeColor: nil)
        let repeatedB = ListDisplayItem(id: "plan:3", title: "Mairi's Wedding", details: "Reel", kindLabel: "", symbolName: "", typeColor: nil)
        let snapshot = ListDisplaySnapshot(listName: "Ball", items: [repeatedA, middle, repeatedB], selectedItemID: repeatedB.id)

        #expect(snapshot.previous?.id == middle.id)
        #expect(snapshot.current?.id == repeatedB.id)
        #expect(snapshot.upcoming.isEmpty)
    }

    @Test func snapshotHandlesBeginningAndEndWithoutPlaceholders() {
        let items = (1...2).map { item($0) }
        let first = ListDisplaySnapshot(listName: "Class", items: items, selectedItemID: "1")
        let last = ListDisplaySnapshot(listName: "Class", items: items, selectedItemID: "2")

        #expect(first.previous == nil)
        #expect(first.upcoming.map(\.id) == ["2"])
        #expect(last.upcoming.isEmpty)
    }

    @Test func adjacentItemDoesNotWrap() {
        let items = (1...3).map { item($0) }
        let first = ListDisplaySnapshot(listName: "Class", items: items, selectedItemID: "1")
        let last = ListDisplaySnapshot(listName: "Class", items: items, selectedItemID: "3")

        #expect(first.adjacentItemID(offset: -1) == nil)
        #expect(first.adjacentItemID(offset: 1) == "2")
        #expect(last.adjacentItemID(offset: 1) == nil)
    }

    @Test func publicItemsPreserveProgrammeRows() throws {
        let json = """
        {"id": 9, "number": 1, "type": "P", "description": "Tea break",
         "dance": null, "notes": null, "scratch": false, "time": 0, "recordings": []}
        """
        let item = try JSONDecoder().decode(DanceListItem.self, from: Data(json.utf8))

        #expect(item.listDisplayItem.title == "Tea break")
        #expect(item.listDisplayItem.kindLabel == "Programme Item")
        #expect(item.listDisplayItemID == "public:9")
    }
}
