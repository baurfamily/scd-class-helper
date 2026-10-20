import Foundation
import SwiftData
import Testing
@testable import SCD_Class_Helper

@MainActor
struct PersonalDataTests {
    /// A context doesn't keep its container alive, so tests hold on to the containers they create.
    private static var containers: [ModelContainer] = []

    private func makeContext() throws -> ModelContext {
        let schema = Schema([SavedList.self, ClassPlan.self, ClassPlanItem.self, OwnedPublication.self, BookCollection.self, CollectionBook.self, ListSubscription.self, SubscribedList.self, DanceAttachment.self])
        let container = try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        Self.containers.append(container)
        return container.mainContext
    }

    private func dance(_ id: Int, _ name: String, type: String = "Reel") -> DanceSummary {
        DanceSummary(id: id, name: name, type: type, bars: 32, shape: "3L", devisor: "Someone")
    }

    @Test func appendKeepsOrder() throws {
        let context = try makeContext()
        let plan = ClassPlan(name: "Class")
        context.insert(plan)
        plan.append(ClassPlanItem(kind: .heading, text: "A"))
        plan.append(ClassPlanItem(dance: dance(1, "B")))
        plan.append(ClassPlanItem(kind: .note, text: "C"))
        #expect(plan.sortedItems.map(\.text) == ["A", "B", "C"])
        #expect(plan.sortedItems.map(\.order) == [0, 1, 2])
    }

    @Test func danceAttachmentsPersistTheirTypeAndMarkup() throws {
        let context = try makeContext()
        let pdfData = Data("%PDF-1.7 test".utf8)
        let markupData = Data("marked-up pages".utf8)
        context.insert(DanceAttachment(danceID: 42, filename: "Instructions.pdf", pdfData: pdfData, markupData: markupData))
        context.insert(DanceAttachment(
            danceID: 43,
            filename: "Notes.txt",
            pdfData: Data("dance notes".utf8),
            contentTypeIdentifier: "public.plain-text"
        ))
        try context.save()

        let descriptor = FetchDescriptor<DanceAttachment>(predicate: #Predicate { $0.danceID == 42 })
        let attachment = try #require(try context.fetch(descriptor).first)
        #expect(attachment.filename == "Instructions.pdf")
        #expect(attachment.pdfData == pdfData)
        #expect(attachment.markupData == markupData)
        #expect(attachment.contentTypeIdentifier == "com.adobe.pdf")

        let textDescriptor = FetchDescriptor<DanceAttachment>(predicate: #Predicate { $0.danceID == 43 })
        let textAttachment = try #require(try context.fetch(textDescriptor).first)
        #expect(textAttachment.contentTypeIdentifier == "public.plain-text")
        #expect(textAttachment.pdfData == Data("dance notes".utf8))
    }

    @Test func moveReorders() throws {
        let context = try makeContext()
        let plan = ClassPlan(name: "Class")
        context.insert(plan)
        for text in ["A", "B", "C"] { plan.append(ClassPlanItem(kind: .note, text: text)) }
        plan.move(from: IndexSet(integer: 2), to: 0)
        #expect(plan.sortedItems.map(\.text) == ["C", "A", "B"])
    }

    @Test func deleteRenumbers() throws {
        let context = try makeContext()
        let plan = ClassPlan(name: "Class")
        context.insert(plan)
        for text in ["A", "B", "C"] { plan.append(ClassPlanItem(kind: .note, text: text)) }
        plan.delete(at: IndexSet(integer: 1), in: context)
        try context.save()
        #expect(plan.sortedItems.map(\.text) == ["A", "C"])
        #expect(plan.sortedItems.map(\.order) == [0, 1])
    }

    @Test func danceItemsKeepASnapshot() throws {
        let item = ClassPlanItem(dance: dance(7, "Seven", type: "J32"))
        let summary = try #require(item.danceSummary)
        #expect(summary.id == 7)
        #expect(summary.kind == .jig)
        #expect(ClassPlanItem(kind: .heading, text: "H").danceSummary == nil)
    }

    @Test func copyingPublicListKeepsEverything() throws {
        let json = """
        {"id": 5, "name": "Friday &amp; Class", "owner": "me", "type": "Class", "date": "2025-03-14", "notes": "Bring shoes",
         "time_base": null, "items": [
          {"id": 1, "number": 1, "type": "H", "description": "Warm up", "dance": null, "notes": null, "scratch": false, "time": 0, "recordings": []},
          {"id": 2, "number": 2, "type": "D", "description": null, "notes": "Slowly",
           "dance": {"id": 10, "name": "Alpha Reel", "displayname": "Alpha Reel", "type": "R32", "set": null, "source": null},
           "scratch": false, "time": 0, "recordings": []},
          {"id": 3, "number": 3, "type": "D", "description": null, "notes": null,
           "dance": {"id": 11, "name": "Scratch", "displayname": "Scratch", "type": "J32", "set": null, "source": null},
           "scratch": true, "time": 0, "recordings": []},
          {"id": 4, "number": 4, "type": "P", "description": "Tea", "dance": null, "notes": null, "scratch": false, "time": 0, "recordings": []}
        ]}
        """
        let list = try JSONDecoder().decode(DanceList.self, from: Data(json.utf8))
        let plan = ClassPlan(copying: list)
        #expect(plan.name == "Friday & Class")
        #expect(plan.kind == .class)
        #expect(plan.notes == "Bring shoes")
        // The scratch item is left out and the dance's notes become a note item.
        #expect(plan.sortedItems.map(\.kind) == [.heading, .dance, .note, .programme])
        #expect(plan.sortedItems.map(\.text) == ["Warm up", "Alpha Reel", "Slowly", "Tea"])
        #expect(plan.sortedItems[1].danceSummary?.kind == .reel)
    }

    @Test func sharingPublicListMakesImportableFile() throws {
        let json = """
        {"id": 5, "name": "Friday &amp; Class", "owner": "me", "type": "Class", "date": "2025-03-14", "notes": null,
         "time_base": null, "items": [
          {"id": 2, "number": 1, "type": "D", "description": null, "notes": null,
           "dance": {"id": 10, "name": "Alpha Reel", "displayname": "Alpha Reel", "type": "R32", "set": null, "source": null},
           "scratch": false, "time": 0, "recordings": []}
        ]}
        """
        let list = try JSONDecoder().decode(DanceList.self, from: Data(json.utf8))
        let shared = DataTransfer.makeFile(list: list)
        #expect(shared.classes.first?.name == "Friday & Class")
        let decoded = try ExportCoding.decode(try ExportCoding.encode(shared))
        #expect(decoded.classes.count == 1)
        #expect(decoded.classes[0].items.map(\.danceID) == [10])
    }

    @Test func listKindFromAPIType() {
        #expect(ListKind(apiType: "Class") == .class)
        #expect(ListKind(apiType: "Function") == .function)
        #expect(ListKind(apiType: "Weird") == .unknown)
    }

    @Test func collectionsAlwaysHaveOneActive() throws {
        let context = try makeContext()
        CollectionStore.prepare(context)
        var collections = try context.fetch(FetchDescriptor<BookCollection>())
        #expect(collections.count == 1)
        #expect(collections.first?.isActive == true)

        context.insert(BookCollection(name: "Second", isActive: true))
        CollectionStore.prepare(context)
        collections = try context.fetch(FetchDescriptor<BookCollection>())
        #expect(collections.filter(\.isActive).count == 1)
    }

    @Test func legacyOwnedBooksMoveIntoACollection() throws {
        let context = try makeContext()
        context.insert(OwnedPublication(publicationID: 3, name: "Old Book"))
        CollectionStore.prepare(context)
        let collection = try #require(try context.fetch(FetchDescriptor<BookCollection>()).first)
        #expect(collection.contains(3))
        #expect(try context.fetch(FetchDescriptor<OwnedPublication>()).isEmpty)
    }

    @Test func toggleAddsAndRemovesBooks() throws {
        let context = try makeContext()
        let collection = BookCollection(name: "Mine")
        context.insert(collection)
        collection.toggle(publicationID: 1, name: "One", in: context)
        #expect(collection.publicationIDs == [1])
        collection.toggle(publicationID: 1, name: "One", in: context)
        try context.save()
        #expect(collection.publicationIDs.isEmpty)
    }

    @Test func uniqueNames() {
        #expect(CollectionStore.uniqueName("A", existing: []) == "A")
        #expect(CollectionStore.uniqueName("A", existing: ["A"]) == "A (2)")
        #expect(CollectionStore.uniqueName("A", existing: ["A", "A (2)"]) == "A (3)")
    }

    @Test func csvImportBuildsCollectionFromPublicationRows() throws {
        let csv = "Type,ID,Parent ID,Item,Source,Extra Info\r\n"
            + "P,1,17762,Book 1,RSCDS,\r\n"
            + "P,36,17591,\"Book 36 (Frae A' The Airts, Vol 1)\",RSCDS,\r\n"
            + "P,1,17762,Book 1,RSCDS,\r\n"
            + "D,29,17781,\"Across \"\"the\"\" Brandywine\",\"Boyd, Iain\",\r\n"
        let file = try CSVImport.decode(Data(csv.utf8), collectionName: "erics-books")
        let collection = try #require(file.collections.first)
        #expect(file.collections.count == 1)
        #expect(file.classes.isEmpty)
        #expect(collection.name == "erics-books")
        #expect(collection.books.map(\.id) == [1, 36])
        #expect(collection.books[1].name == "Book 36 (Frae A' The Airts, Vol 1)")
    }

    @Test func csvImportRejectsOtherCSVFiles() {
        #expect(throws: ImportError.self) { try CSVImport.decode(Data("a,b\n1,2\n".utf8), collectionName: "x") }
        #expect(throws: ImportError.self) { try CSVImport.decode(Data("Type,ID,Item\nD,1,Foo\n".utf8), collectionName: "x") }
    }
}
