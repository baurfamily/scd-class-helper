import Foundation

/// Rules for deciding which songs might suit a dance. Kept free of MusicKit so they can be tested.
nonisolated enum MusicMatching {
    /// Where a song matched a dance, best first.
    enum Category: Int, CaseIterable, Identifiable {
        case official
        case nameAndSize
        case nameOnly
        case typeAndSize

        var id: Int { rawValue }

        var title: String {
            switch self {
            case .official: "Official Recordings"
            case .nameAndSize: "Same Name, with Size"
            case .nameOnly: "Same Name, Other Bands"
            case .typeAndSize: "Matching Type and Size"
            }
        }

        var footer: String {
            switch self {
            case .official: "Same name and band as a recording listed for the dance."
            case .nameAndSize: "Same name as a listed recording, and a size like 8x32 that fits the dance."
            case .nameOnly: "Same name as a listed recording, by another band."
            case .typeAndSize: "Titled by dance type and size, like “Reel 8x32”."
            }
        }
    }

    /// What a song is checked against.
    struct Target {
        /// The recordings listed for the dance.
        var recordings: [(name: String, artist: String)]
        var kind: DanceKind
        var bars: Int
        /// The first numbers of a size that fit the dance, e.g. 4 and 8 for a four-couple formation.
        var firstNumbers: Set<Int>
    }

    static func category(title: String, artist: String, target: Target) -> Category? {
        let named = target.recordings.filter { titleMatches(title, recording: $0.name) }
        if named.contains(where: { artistMatches(artist, recordingArtist: $0.artist) }) { return .official }
        if !named.isEmpty {
            return hasSize(in: title, target: target) ? .nameAndSize : .nameOnly
        }
        return hasTypeAndSize(in: title, target: target) ? .typeAndSize : nil
    }

    // MARK: Text

    static func normalized(_ text: String) -> String {
        text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }

    static func titleMatches(_ songTitle: String, recording: String) -> Bool {
        let wanted = normalized(recording)
        guard !wanted.isEmpty else { return false }
        // Pad so "reel" doesn't match inside a longer word.
        return " \(normalized(songTitle)) ".contains(" \(wanted) ")
    }

    private static let ignoredArtistWords: Set<String> = [
        "and", "his", "her", "the", "with", "band", "orchestra", "ceilidh", "scottish", "country", "dance",
    ]

    static func artistMatches(_ songArtist: String, recordingArtist: String) -> Bool {
        let wanted = Set(normalized(recordingArtist).split(separator: " ").map(String.init)).subtracting(ignoredArtistWords)
        guard !wanted.isEmpty else { return false }
        let have = Set(normalized(songArtist).split(separator: " ").map(String.init))
        return wanted.intersection(have).count >= min(2, wanted.count)
    }

    /// Turns "Hunter, Alastair & his Caledonian Ceilidh Band" into "Alastair Hunter".
    static func searchableArtist(_ artist: String) -> String {
        var name = artist
        for separator in [" & ", " and his ", " and her ", " with "] {
            if let range = name.range(of: separator, options: .caseInsensitive) {
                name = String(name[..<range.lowerBound])
            }
        }
        let parts = name.split(separator: ",", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
        if parts.count == 2 { name = "\(parts[1]) \(parts[0])" }
        return name.trimmingCharacters(in: .whitespaces)
    }

    // MARK: Sizes

    /// The couples in the formation, from a shape like "3/4L", "4L" or "L4"; otherwise the dance's own couples.
    static func formationCouples(shape: String, couples: Int) -> Int {
        let digits = { (text: Substring) in Int(text.prefix(while: \.isNumber)) }
        if let slash = shape.lastIndex(of: "/"), let value = digits(shape[shape.index(after: slash)...]) { return value }
        if let value = digits(shape[...]) { return value }
        if let match = shape.firstMatch(of: #/^L(\d+)/#), let value = Int(match.output.1) { return value }
        return couples
    }

    /// A size's first number is the couples in the formation, or twice that.
    static func firstNumbers(shape: String, couples: Int) -> Set<Int> {
        let count = formationCouples(shape: shape, couples: couples)
        return count > 0 ? [count, count * 2] : []
    }

    private static let sizePattern = #"(\d{1,2})\s*[x×X]\s*(\d{2,3})"#

    static func hasSize(in text: String, target: Target) -> Bool {
        sizes(in: text).contains { fits($0, target) }
    }

    private static func sizes(in text: String) -> [(first: Int, bars: Int)] {
        numberPairs(matching: sizePattern, in: text)
    }

    /// The first two capture groups of each match, read as numbers.
    private static func numberPairs(matching pattern: String, in text: String) -> [(first: Int, bars: Int)] {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else { return [] }
        return regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { match in
            guard match.numberOfRanges >= 3,
                  let firstRange = Range(match.range(at: 1), in: text), let barsRange = Range(match.range(at: 2), in: text),
                  let first = Int(text[firstRange]), let bars = Int(text[barsRange]) else { return nil }
            return (first, bars)
        }
    }

    private static func fits(_ size: (first: Int, bars: Int), _ target: Target) -> Bool {
        (target.bars == 0 || size.bars == target.bars)
            && (target.firstNumbers.isEmpty || target.firstNumbers.contains(size.first))
    }

    // MARK: Type and size

    /// How a dance type is written in titles, most specific first: "Reel", "R".
    static func typeWords(_ kind: DanceKind) -> [String] {
        switch kind {
        case .reel: ["Reel", "R"]
        case .jig: ["Jig", "J"]
        case .strathspey: ["Strathspey", "Strath", "S"]
        case .medley: ["Medley", "M"]
        case .other(let name): [name]
        case .unknown: []
        }
    }

    /// "Reel 8x32", "R 8x32", "(R8x32)", "8x32 Reel" and so on.
    static func hasTypeAndSize(in text: String, target: Target) -> Bool {
        let words = typeWords(target.kind)
        guard !words.isEmpty else { return false }
        let alternatives = words.map(NSRegularExpression.escapedPattern(for:)).joined(separator: "|")
        let separator = #"[^A-Za-z0-9]*"#
        let patterns = [
            #"(?<![A-Za-z])(?:\#(alternatives))\#(separator)\#(sizePattern)"#,
            #"\#(sizePattern)\#(separator)(?:\#(alternatives))(?![A-Za-z])"#,
        ]
        return patterns.contains { pattern in
            numberPairs(matching: pattern, in: text).contains { fits($0, target) }
        }
    }

    /// Searches that might turn up songs titled by type and size, e.g. "Reel 8x32".
    static func typeQueries(target: Target) -> [String] {
        guard target.bars > 0 else { return [] }
        let words = typeWords(target.kind)
        return target.firstNumbers.sorted(by: >).flatMap { first in
            words.prefix(2).map { "\($0) \(first)x\(target.bars)" }
        }
    }
}
