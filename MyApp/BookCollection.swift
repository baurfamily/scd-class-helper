import Foundation
import SwiftData

/// Whether book collections are used at all: the Books tab, "My Books Only", and books needed.
enum BookTracking {
    static let key = "trackBooks"
}

/// A named set of owned books. Exactly one collection is active at a time.
@Model
final class BookCollection {
    var name: String = ""
    var isActive: Bool = false
    var createdAt: Date = Date.now

    @Relationship(deleteRule: .cascade, inverse: \CollectionBook.collection)
    // CloudKit requires relationships to be optional; use `bookList` for the non-optional view.
    var books: [CollectionBook]? = []
    var bookList: [CollectionBook] { books ?? [] }

    init(name: String, isActive: Bool = false) {
        self.name = name
        self.isActive = isActive
        self.createdAt = .now
    }

    var publicationIDs: Set<Int> { Set(bookList.map(\.publicationID)) }

    func contains(_ publicationID: Int) -> Bool {
        bookList.contains { $0.publicationID == publicationID }
    }

    func toggle(publicationID: Int, name: String, in context: ModelContext) {
        if let existing = bookList.first(where: { $0.publicationID == publicationID }) {
            context.delete(existing)
        } else {
            books = bookList + [CollectionBook(publicationID: publicationID, name: name)]
        }
    }
}

@Model
final class CollectionBook {
    var publicationID: Int = 0
    var name: String = ""
    var collection: BookCollection?

    init(publicationID: Int, name: String) {
        self.publicationID = publicationID
        self.name = name
    }
}

enum CollectionStore {
    /// Makes sure a collection exists and exactly one is active, and moves any
    /// books from the earlier single "owned" list into a collection.
    @MainActor
    static func prepare(_ context: ModelContext) {
        var collections = (try? context.fetch(FetchDescriptor<BookCollection>(sortBy: [SortDescriptor(\.createdAt)]))) ?? []

        let legacy = (try? context.fetch(FetchDescriptor<OwnedPublication>())) ?? []
        if !legacy.isEmpty {
            let collection = collections.first ?? BookCollection(name: "My Books", isActive: true)
            if collections.isEmpty {
                context.insert(collection)
                collections = [collection]
            }
            for old in legacy {
                if !collection.contains(old.publicationID) {
                    collection.books = collection.bookList + [CollectionBook(publicationID: old.publicationID, name: old.name)]
                }
                context.delete(old)
            }
        }

        if collections.isEmpty {
            context.insert(BookCollection(name: "My Books", isActive: true))
        } else if collections.filter(\.isActive).count != 1 {
            let keep = collections.first(where: \.isActive) ?? collections[0]
            for collection in collections { collection.isActive = collection === keep }
        }
    }

    @MainActor
    static func activate(_ collection: BookCollection, among all: [BookCollection]) {
        for other in all { other.isActive = other === collection }
    }

    static func uniqueName(_ base: String, existing: [String]) -> String {
        guard existing.contains(base) else { return base }
        var n = 2
        while existing.contains("\(base) (\(n))") { n += 1 }
        return "\(base) (\(n))"
    }
}
