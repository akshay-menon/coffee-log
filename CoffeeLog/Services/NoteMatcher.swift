import Foundation

/// How near one of the taster's notes is to one of the producer's.
nonisolated enum NoteMatchLevel: Int, Comparable {
    /// Nothing in the same family.
    case none
    /// The same flavor family: Black tea for Jasmine, or just "berry" for Blueberry.
    case approximate
    /// Nearly the same flavor: Lime for Lemon, Chocolate for Milk chocolate.
    case close
    /// The same flavor, allowing for plurals, spelling and other names for it.
    case exact

    static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }

    /// Credit out of 1.
    var score: Double {
        switch self {
        case .none: 0
        case .approximate: 0.5
        case .close: 0.8
        case .exact: 1
        }
    }
}

/// How one of the producer's (roaster's) notes lines up with what the taster found.
nonisolated struct NoteMatch: Identifiable {
    let producerNote: String
    let level: NoteMatchLevel
    /// The taster's note or word that it lines up with ("Raspberry", "berry").
    let because: String?
    /// The taster's note that matched, when the match came from a note rather than the description.
    let yourNote: String?

    var id: String { producerNote }
}

/// Compares a producer's notes with the taster's notes and description, grading how near each one is.
///
/// Each thing the taster said backs at most one producer note, nearest pairs first, so a single
/// "Raspberry" can't count for both Blueberry and Strawberry. Flavors they said were absent ("not smoky")
/// don't count.
///
/// Works from a list of flavor families, so a different vocabulary (e.g. a wine aroma wheel) can be
/// passed in later.
nonisolated enum NoteMatcher {
    static func match(
        producerNotes: [String],
        yourNotes: [String],
        description: String,
        families: [FlavorCategory] = FlavorWheel.categories
    ) -> [NoteMatch] {
        let candidates = yourNotes.map { Candidate(text: $0, isNote: true) }
            + mentions(in: description, besides: yourNotes, producerNotes: producerNotes, families: families)
                .map { Candidate(text: $0, isNote: false) }

        var pairs: [(producer: Int, candidate: Int, level: NoteMatchLevel)] = []
        for (p, note) in producerNotes.enumerated() {
            for (c, candidate) in candidates.enumerated() {
                let level = nearness(note, candidate.text, in: families)
                if level > .none { pairs.append((p, c, level)) }
            }
        }
        // Nearest first; notes come before words from the description, in the order given.
        pairs.sort { ($1.level, $0.candidate, $0.producer) < ($0.level, $1.candidate, $1.producer) }

        var found: [Int: (candidate: Int, level: NoteMatchLevel)] = [:]
        var used = Set<Int>()
        for pair in pairs where found[pair.producer] == nil && !used.contains(pair.candidate) {
            found[pair.producer] = (pair.candidate, pair.level)
            used.insert(pair.candidate)
        }

        return producerNotes.enumerated().map { p, note in
            guard let hit = found[p] else {
                return NoteMatch(producerNote: note, level: .none, because: nil, yourNote: nil)
            }
            let candidate = candidates[hit.candidate]
            return NoteMatch(producerNote: note, level: hit.level, because: candidate.text,
                             yourNote: candidate.isNote ? candidate.text : nil)
        }
    }

    /// Overall similarity from 0 to 1: the average credit across the producer's notes.
    static func score(_ matches: [NoteMatch]) -> Double {
        matches.isEmpty ? 0 : matches.map(\.level.score).reduce(0, +) / Double(matches.count)
    }

    /// How near two flavors are.
    static func nearness(
        _ a: String, _ b: String, in families: [FlavorCategory] = FlavorWheel.categories
    ) -> NoteMatchLevel {
        let first = words(a), second = words(b)
        guard !first.isEmpty, !second.isEmpty else { return .none }
        if first == second { return .exact }

        let placeA = place(first, in: families), placeB = place(second, in: families)
        // Two different names from the wheel are never a misspelling of each other.
        if !(placeA?.isNamed == true && placeB?.isNamed == true), isMisspelling(first, second) { return .exact }
        if isVariety(first, second) { return .close }

        guard let placeA, let placeB, placeA.family == placeB.family else { return .none }
        if let group = placeA.group, group == placeB.group { return .close }
        return .approximate
    }

    /// The family a note belongs to: by name on the wheel, or by family words inside a custom note
    /// ("Red berries" → Berry).
    static func family(of note: String, in families: [FlavorCategory] = FlavorWheel.categories) -> FlavorCategory? {
        place(words(note), in: families).map { families[$0.family] }
    }

    // MARK: - Nearness

    private struct Candidate {
        let text: String
        let isNote: Bool
    }

    /// Where a flavor sits: its family, its group of near neighbors if known, and whether it's a name on the wheel.
    private struct Place {
        let family: Int
        let group: Int?
        let isNamed: Bool
    }

    /// The longest name or family word inside the note decides, so "Orange blossom" is floral, not citrus.
    private static func place(_ note: [String], in families: [FlavorCategory]) -> Place? {
        var best: (length: Int, place: Place)?
        func consider(_ phrase: String, family: Int, group: Int?) {
            let phrase = words(phrase)
            guard phrase.count > (best?.length ?? 0), contains(note, phrase) else { return }
            best = (phrase.count, Place(family: family, group: group, isNamed: group != nil && phrase == note))
        }
        for (f, family) in families.enumerated() {
            for (g, group) in family.groups.enumerated() {
                for name in group { consider(name, family: f, group: g) }
            }
        }
        for (f, family) in families.enumerated() {
            for keyword in family.keywords { consider(keyword, family: f, group: nil) }
        }
        return best?.place
    }

    /// "Chocolate" and "Dark chocolate", or "Blueberry" and "Blueberry jam".
    private static func isVariety(_ a: [String], _ b: [String]) -> Bool {
        if a.last == b.last, let last = a.last, !tooGeneral.contains(last) { return true }
        let (short, long) = a.count < b.count ? (a, b) : (b, a)
        return long.starts(with: short) && long.dropFirst(short.count).allSatisfy(preparations.contains)
    }

    private static let tooGeneral: Set<String> = ["fruit", "note", "flavor", "flavour", "sweetness", "acidity", "like"]
    private static let preparations: Set<String> = [
        "jam", "jelly", "juice", "compote", "syrup", "candy", "zest", "peel", "pie", "tart", "sorbet", "yogurt",
    ]

    /// One letter off, or two in longer names.
    private static func isMisspelling(_ a: [String], _ b: [String]) -> Bool {
        let a = Array(a.joined(separator: " ")), b = Array(b.joined(separator: " "))
        let shorter = min(a.count, b.count)
        guard shorter >= 5, a.first == b.first else { return false }
        return editDistance(a, b) <= (shorter >= 9 ? 2 : 1)
    }

    private static func editDistance(_ a: [Character], _ b: [Character]) -> Int {
        var row = Array(0...b.count)
        for i in 1...a.count {
            var diagonal = row[0]
            row[0] = i
            for j in 1...b.count {
                let next = min(row[j] + 1, row[j - 1] + 1, diagonal + (a[i - 1] == b[j - 1] ? 0 : 1))
                diagonal = row[j]
                row[j] = next
            }
        }
        return row[b.count]
    }

    // MARK: - Description

    private static let negations: Set<String> = [
        "no", "not", "without", "never", "zero", "lack", "lacking", "isn't", "wasn't", "didn't", "don't", "couldn't",
    ]

    /// Flavors mentioned in the description that aren't already among the notes. General words like "berry"
    /// are left out when a specific flavor from that family is there.
    private static func mentions(
        in description: String, besides notes: [String], producerNotes: [String], families: [FlavorCategory]
    ) -> [String] {
        let names = Set((families.flatMap(\.notes) + producerNotes).map { words($0) })
        let general = Set(families.flatMap(\.keywords).map { words($0) }).subtracting(names)
        let phrases = (Array(names) + Array(general)).sorted { $0.count > $1.count }

        // Clause by clause, so in "not smoky, lots of blueberry" the "not" only covers smoky.
        let clauses = description.lowercased()
            .replacingOccurrences(of: "\\b(but|and|though)\\b", with: ",", options: .regularExpression)
            .components(separatedBy: CharacterSet(charactersIn: ".,;:!?\n()"))
        var found: [[String]] = []
        for clause in clauses.map({ words($0) }) {
            var taken = Set<Int>()
            for phrase in phrases where !phrase.isEmpty && phrase.count <= clause.count {
                for start in 0...(clause.count - phrase.count) {
                    let range = start..<(start + phrase.count)
                    guard Array(clause[range]) == phrase, taken.isDisjoint(with: range) else { continue }
                    taken.formUnion(range)
                    let isAbsent = clause[max(0, start - 4)..<start].contains(where: negations.contains)
                    if !isAbsent, !found.contains(phrase) { found.append(phrase) }
                }
            }
        }

        let known = notes.map { words($0) }
        let specific = found.filter { names.contains($0) && !known.contains($0) }
        let covered = Set((known + specific).compactMap { place($0, in: families)?.family })
        let loose = found.filter { general.contains($0) && !covered.contains(place($0, in: families)?.family ?? -1) }
        return (specific + loose).map { $0.joined(separator: " ") }
    }

    // MARK: - Words

    /// Other names for the same flavor.
    private static let sameAs: [String: String] = [
        "cassis": "blackcurrant", "black currant": "blackcurrant", "cacao": "cocoa", "cocoa nib": "cocoa",
        "caramelized": "caramel", "caramelised": "caramel", "caramelly": "caramel", "tangerine": "mandarin", "clementine": "mandarin",
        "mandarin orange": "mandarin", "passionfruit": "passion fruit", "whisky": "whiskey", "bourbon": "whiskey",
        "panela": "brown sugar", "demerara": "brown sugar", "demerara sugar": "brown sugar", "wine": "winey",
        "smoke": "smoky", "aniseed": "anise", "star anise": "anise", "nectarine": "peach",
    ]

    /// Lowercased, roughly singular words, with other names for a flavor replaced by the wheel's.
    private static func words(_ text: String) -> [String] {
        let result = text.lowercased()
            .replacingOccurrences(of: "’", with: "'")
            .components(separatedBy: CharacterSet.letters.union(CharacterSet(charactersIn: "'")).inverted)
            .filter { !$0.isEmpty }
            .map(singular)
        guard let name = sameAs[result.joined(separator: " ")] else { return result }
        return name.components(separatedBy: " ")
    }

    private static func singular(_ word: String) -> String {
        if word == "molasses" || word.hasSuffix("us") || word.hasSuffix("is") { return word }
        if word.hasSuffix("ies"), word.count > 4 { return String(word.dropLast(3)) + "y" }
        if word.hasSuffix("ches") || word.hasSuffix("shes") { return String(word.dropLast(2)) }
        if word.hasSuffix("s"), !word.hasSuffix("ss"), word.count > 3 { return String(word.dropLast()) }
        return word
    }

    private static func contains(_ text: [String], _ phrase: [String]) -> Bool {
        guard !phrase.isEmpty, phrase.count <= text.count else { return false }
        return (0...(text.count - phrase.count)).contains { Array(text[$0..<($0 + phrase.count)]) == phrase }
    }
}
