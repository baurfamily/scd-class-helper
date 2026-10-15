import Foundation

/// One appearance of a dance in a book.
nonisolated struct DancePublicationEntry: Hashable {
    let danceID: Int
    let publicationID: Int
    let publicationName: String
    let number: Int
    let page: Int
}

/// The books to bring for a set of dances, and the dances no allowed book contains.
nonisolated struct BooksNeeded {
    struct Entry: Identifiable {
        let id: Int
        let danceName: String
        let number: Int
        let page: Int
    }

    struct Book: Identifiable {
        let id: Int
        let name: String
        let entries: [Entry]
    }

    struct Missing: Identifiable {
        let id: Int
        let danceName: String
        /// Books outside the allowed set that do contain the dance.
        let otherBooks: [String]
    }

    var books: [Book] = []
    var missing: [Missing] = []
}

nonisolated enum BookPlanner {
    /// Chooses the smallest set of allowed books that contains every coverable dance.
    /// `allowedBooks` nil means any book may be used.
    static func plan(dances: [DanceSummary], entries: [DancePublicationEntry], allowedBooks: Set<Int>?) -> BooksNeeded {
        var seen = Set<Int>()
        let dances = dances.filter { seen.insert($0.id).inserted }

        var byDance: [Int: [Int: DancePublicationEntry]] = [:]
        var bookNames: [Int: String] = [:]
        var otherBooks: [Int: Set<String>] = [:]
        for entry in entries {
            guard allowedBooks?.contains(entry.publicationID) ?? true else {
                otherBooks[entry.danceID, default: []].insert(entry.publicationName)
                continue
            }
            bookNames[entry.publicationID] = entry.publicationName
            if let existing = byDance[entry.danceID]?[entry.publicationID], existing.number <= entry.number { continue }
            byDance[entry.danceID, default: [:]][entry.publicationID] = entry
        }

        var result = BooksNeeded()
        var coverers: [Int: [Int]] = [:]
        var bookDances: [Int: Set<Int>] = [:]
        for dance in dances {
            guard let books = byDance[dance.id], !books.isEmpty else {
                result.missing.append(.init(id: dance.id, danceName: dance.displayName, otherBooks: otherBooks[dance.id, default: []].sorted()))
                continue
            }
            coverers[dance.id] = books.keys.sorted()
            for book in books.keys { bookDances[book, default: []].insert(dance.id) }
        }

        let chosen = minimalCover(universe: Set(coverers.keys), coverers: coverers, bookDances: bookDances)

        // A dance in several chosen books is listed under the one that covers the most dances.
        let ranked = chosen.sorted { (bookDances[$0]?.count ?? 0, $1) > (bookDances[$1]?.count ?? 0, $0) }
        var assigned: [Int: [BooksNeeded.Entry]] = [:]
        for dance in dances {
            guard let book = ranked.first(where: { bookDances[$0]?.contains(dance.id) == true }),
                  let entry = byDance[dance.id]?[book] else { continue }
            assigned[book, default: []].append(.init(id: dance.id, danceName: dance.displayName, number: entry.number, page: entry.page))
        }
        result.books = ranked.map { book in
            let entries = assigned[book, default: []].sorted { ($0.number, $0.page) < ($1.number, $1.page) }
            return .init(id: book, name: bookNames[book] ?? "", entries: entries)
        }
        result.books.sort { ($0.entries.count, $1.name) > ($1.entries.count, $0.name) }
        return result
    }

    /// Exact search by increasing size, branching on the dance with the fewest books.
    /// Falls back to the greedy answer if the search gets too large.
    private static func minimalCover(universe: Set<Int>, coverers: [Int: [Int]], bookDances: [Int: Set<Int>]) -> [Int] {
        guard !universe.isEmpty else { return [] }
        let greedy = greedyCover(universe: universe, bookDances: bookDances)
        var budget = 0

        func search(_ uncovered: Set<Int>, _ chosen: [Int], _ limit: Int) -> [Int]? {
            if uncovered.isEmpty { return chosen }
            if chosen.count >= limit || budget <= 0 { return nil }
            budget -= 1
            guard let pivot = uncovered.min(by: { (coverers[$0]?.count ?? 0, $0) < (coverers[$1]?.count ?? 0, $1) }) else { return nil }
            let options = (coverers[pivot] ?? []).sorted {
                (uncovered.intersection(bookDances[$0] ?? []).count, $1) > (uncovered.intersection(bookDances[$1] ?? []).count, $0)
            }
            for book in options {
                if let found = search(uncovered.subtracting(bookDances[book] ?? []), chosen + [book], limit) { return found }
            }
            return nil
        }

        for limit in 1..<max(greedy.count, 1) {
            budget = 100_000
            if let found = search(universe, [], limit) { return found }
            if budget <= 0 { break }
        }
        return greedy
    }

    private static func greedyCover(universe: Set<Int>, bookDances: [Int: Set<Int>]) -> [Int] {
        var uncovered = universe
        var chosen: [Int] = []
        while !uncovered.isEmpty {
            guard let best = bookDances.keys.max(by: {
                (uncovered.intersection(bookDances[$0] ?? []).count, $1) < (uncovered.intersection(bookDances[$1] ?? []).count, $0)
            }) else { break }
            chosen.append(best)
            uncovered.subtract(bookDances[best] ?? [])
        }
        return chosen
    }
}
