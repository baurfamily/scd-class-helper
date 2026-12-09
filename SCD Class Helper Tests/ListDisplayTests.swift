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

    @Test func overviewCentersSelectionAndKeepsValidRowsAtListEdges() {
        let items = (1...7).map { item($0) }

        let middle = ListDisplaySnapshot(listName: "Class", items: items, selectedItemID: "4")
        let first = ListDisplaySnapshot(listName: "Class", items: items, selectedItemID: "1")
        let last = ListDisplaySnapshot(listName: "Class", items: items, selectedItemID: "7")

        #expect(middle.overviewItems(maximumCount: 5).map(\.id) == ["2", "3", "4", "5", "6"])
        #expect(first.overviewItems(maximumCount: 5).map(\.id) == ["1", "2", "3", "4", "5"])
        #expect(last.overviewItems(maximumCount: 5).map(\.id) == ["3", "4", "5", "6", "7"])
    }

    @Test func overviewShowsOnlyTheRowsAvailableInAShortList() {
        let items = (1...3).map { item($0) }
        let snapshot = ListDisplaySnapshot(listName: "Class", items: items, selectedItemID: "2")

        #expect(snapshot.overviewItems(maximumCount: 5).map(\.id) == ["1", "2", "3"])
    }

    @Test func overviewTreatsHeadingsAsPageBreaks() {
        let items = [
            item(1),
            item(2),
            ListDisplayItem(id: "3", title: "Second Half", details: "", kindLabel: "", symbolName: "", typeColor: nil, isHeading: true),
            item(4),
            item(5),
            item(6),
            item(7)
        ]

        let beforeHeading = ListDisplaySnapshot(
            listName: "Class",
            items: items,
            selectedItemID: "2"
        )
        let onHeading = ListDisplaySnapshot(
            listName: "Class",
            items: items,
            selectedItemID: "3"
        )
        let afterHeading = ListDisplaySnapshot(
            listName: "Class",
            items: items,
            selectedItemID: "6"
        )

        #expect(beforeHeading.overviewItems(maximumCount: 5).map(\.id) == ["1", "2"])
        #expect(beforeHeading.overviewHeading == nil)
        #expect(onHeading.overviewItems(maximumCount: 4).map(\.id) == ["4", "5", "6", "7"])
        #expect(onHeading.overviewHeading?.id == "3")
        #expect(afterHeading.overviewItems(maximumCount: 3).map(\.id) == ["5", "6", "7"])
        #expect(afterHeading.overviewHeading?.title == "Second Half")
    }

    @Test func overviewDensityControlsRowsWithoutRequiringExactlyFive() {
        #expect(OverviewRowSize.visibleRowCount(
            availableHeight: 720,
            size: .compact,
            usesAccessibilitySizes: false
        ) == 7)
        #expect(OverviewRowSize.visibleRowCount(
            availableHeight: 720,
            size: .standard,
            usesAccessibilitySizes: false
        ) == 5)
        #expect(OverviewRowSize.visibleRowCount(
            availableHeight: 720,
            size: .large,
            usesAccessibilitySizes: false
        ) == 5)
        #expect(OverviewRowSize.visibleRowCount(
            availableHeight: 720,
            size: .extraLarge,
            usesAccessibilitySizes: false
        ) == 3)
        #expect(OverviewRowSize.visibleRowCount(
            availableHeight: 500,
            size: .standard,
            usesAccessibilitySizes: true
        ) == 3)
    }

    @Test func rowSizesChangeTileHeightInBothDirections() {
        let available: CGFloat = 640

        #expect(OverviewRowSize.compact.preferredRowHeight(for: available) <
                OverviewRowSize.standard.preferredRowHeight(for: available))
        #expect(OverviewRowSize.standard.preferredRowHeight(for: available) <
                OverviewRowSize.large.preferredRowHeight(for: available))
        #expect(OverviewRowSize.large.preferredRowHeight(for: available) <
                OverviewRowSize.extraLarge.preferredRowHeight(for: available))
        #expect(OverviewRowSize.large.preferredRowHeight(for: available) > 138)
    }

    @Test @MainActor func displayStateForwardsOverviewSelectionToController() {
        let items = (1...3).map { item($0) }
        var selectedID: String?

        ListDisplayState.shared.show(
            listName: "Class",
            items: items,
            selectedItemID: "1",
            onSelect: { selectedID = $0 }
        )
        ListDisplayState.shared.select(itemID: "3")

        #expect(ListDisplayState.shared.snapshot?.selectedItemID == "3")
        #expect(selectedID == "3")
        ListDisplayState.shared.clear()
    }

    @Test @MainActor func presentationSessionUsesTheSameConfigurationAcrossSurfaces() {
        let appearance = PresentationAppearance(
            rowSize: .large,
            backgroundColor: .black,
            fontColor: .white,
            backgroundImageURL: nil,
            backgroundImageRevision: 0
        )
        let session = ListPresentationSession.shared
        session.start(
            listKey: "plan:test",
            mode: .overview,
            destination: .externalDisplay,
            appearance: appearance
        )

        #expect(session.isActive(for: "plan:test"))
        #expect(session.mode == .overview)
        #expect(session.destination == .externalDisplay)
        #expect(session.appearance == appearance)

        session.update(mode: .focused, appearance: appearance)
        #expect(session.mode == .focused)
        session.stop()
        #expect(!session.isActive(for: "plan:test"))
    }

    @Test @MainActor func externalPresentationFollowsAnOpenedList() {
        let appearance = PresentationAppearance(
            rowSize: .standard,
            backgroundColor: .black,
            fontColor: .white,
            backgroundImageURL: nil,
            backgroundImageRevision: 0
        )
        let session = ListPresentationSession.shared
        let newKey = "test:\(UUID().uuidString)"
        session.start(
            listKey: "plan:old",
            mode: .focused,
            destination: .externalDisplay,
            appearance: appearance
        )

        session.followIfActive(listKey: newKey)

        #expect(session.isActive(for: newKey))
        #expect(session.destination == .externalDisplay)
        session.stop()
        ListPresentationConfigurationStore.shared.removeConfiguration(for: newKey)
    }

    @Test @MainActor func listPresentationConfigurationDefaultsCanBeStoredPerList() {
        let store = ListPresentationConfigurationStore.shared
        let key = "test:\(UUID().uuidString)"
        var configuration = store.configuration(for: key, destination: .thisDevice)
        configuration.mode = .overview
        configuration.rowSize = .compact
        configuration.fontColor = .white
        configuration.backgroundColor = .black
        configuration.backgroundImageOpacity = 0.8
        configuration.tileOpacity = 0.25
        configuration.tileColor = PresentationRGBA(red: 0.2, green: 0.3, blue: 0.4)

        store.save(configuration, for: key)

        #expect(store.configuration(for: key, destination: .thisDevice) == configuration)
        store.removeConfiguration(for: key)
    }

    @Test func presentationConfigurationReadsPreOpacityDefaults() throws {
        let json = """
        {
          "mode": "overview",
          "destination": "thisDevice",
          "rowSize": "standard",
          "backgroundColor": {"red": 0, "green": 0, "blue": 0, "alpha": 1},
          "fontColor": {"red": 1, "green": 1, "blue": 1, "alpha": 1},
          "imageSource": "appDefault"
        }
        """
        let configuration = try JSONDecoder().decode(
            ListPresentationConfiguration.self,
            from: Data(json.utf8)
        )

        #expect(configuration.backgroundImageOpacity == 0.65)
        #expect(configuration.tileOpacity == 0.15)
        #expect(configuration.tileColor == configuration.fontColor)
        #expect(configuration.secondaryTileOpacity == 0.055)
    }

    @Test @MainActor func classPlanHasStablePresentationIdentity() {
        let plan = ClassPlan(name: "Friday Class")
        let original = plan.presentationKey
        plan.presentationKey = ""
        plan.ensurePresentationKey()
        let generated = plan.presentationKey
        plan.ensurePresentationKey()

        #expect(!original.isEmpty)
        #expect(!generated.isEmpty)
        #expect(plan.presentationKey == generated)
    }

    @Test func compactDanceDetailsUseFormatCode() {
        let summary = DanceSummary(
            id: 1,
            name: "Alpha Reel, The",
            type: "Jig",
            bars: 32,
            shape: "L4",
            devisor: "",
            couples: 3
        )

        #expect(summary.listDisplayCompactDetails == "J32 3/4L")
    }

    @Test func presentationColorStorageAndContrastAreStable() throws {
        let original = PresentationRGBA(red: 0.2, green: 0.4, blue: 0.8)
        let restored = try #require(PresentationRGBA(storageValue: original.storageValue))

        #expect(restored == original)
        #expect(PresentationRGBA.white.contrastRatio(against: .black) > 20)
        #expect(PresentationRGBA.white.contrastRatio(against: .white) == 1)
    }

    @Test func headingsDoNotRepeatTheirItemTypeInPresentation() throws {
        let json = """
        {"id": 10, "number": 1, "type": "H", "description": "After Tea",
         "dance": null, "notes": null, "scratch": false, "time": 0, "recordings": []}
        """
        let item = try JSONDecoder().decode(DanceListItem.self, from: Data(json.utf8))

        #expect(item.listDisplayItem.title == "After Tea")
        #expect(item.listDisplayItem.kindLabel.isEmpty)
        #expect(item.listDisplayItem.isHeading)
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
