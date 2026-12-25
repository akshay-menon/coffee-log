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
        families: [FlavorCategory]? = nil
    ) -> [NoteMatch] {
        guard !producerNotes.isEmpty else { return [] }
        let wheel = families.map(Vocabulary.init) ?? coffeeWheel
        let candidates = yourNotes.map { Candidate(text: $0, isNote: true) }
            + mentions(in: description, besides: yourNotes, producerNotes: producerNotes, wheel: wheel)
                .map { Candidate(text: $0, isNote: false) }

        let inputs = candidates.map { Flavor($0.text, in: wheel) }
        var pairs: [(producer: Int, candidate: Int, level: NoteMatchLevel)] = []
        for (p, note) in producerNotes.enumerated() {
            let producer = Flavor(note, in: wheel)
            for (c, candidate) in inputs.enumerated() {
                let level = nearness(producer, candidate)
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
        _ a: String, _ b: String, in families: [FlavorCategory]? = nil
    ) -> NoteMatchLevel {
        let wheel = families.map(Vocabulary.init) ?? coffeeWheel
        return nearness(Flavor(a, in: wheel), Flavor(b, in: wheel))
    }

    private static func nearness(_ a: Flavor, _ b: Flavor) -> NoteMatchLevel {
        let first = a.tokens, second = b.tokens
        guard !first.isEmpty, !second.isEmpty else { return .none }
        if first == second { return .exact }

        let placeA = a.place, placeB = b.place
        // Two different names from the wheel are never a misspelling of each other.
        if !(placeA?.isNamed == true && placeB?.isNamed == true), isMisspelling(first, second) { return .exact }
        if isVariety(first, second) { return .close }

        guard let placeA, let placeB, placeA.family == placeB.family else { return .none }
        if let group = placeA.group, group == placeB.group { return .close }
        return .approximate
    }

    /// The family a note belongs to: by name on the wheel, or by family words inside a custom note
    /// ("Red berries" → Berry).
    static func family(of note: String, in families: [FlavorCategory]? = nil) -> FlavorCategory? {
        let wheel = families.map(Vocabulary.init) ?? coffeeWheel
        return wheel.place(words(note)).map { wheel.families[$0.family] }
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

    private struct Flavor {
        let tokens: [String]
        let place: Place?

        init(_ note: String, in wheel: Vocabulary) {
            tokens = words(note)
            place = wheel.place(tokens)
        }
    }

    // Tokenize the static wheel once, rather than for every pair of notes in every cup.
    private static let coffeeWheel = Vocabulary(FlavorWheel.categories)

    private struct Vocabulary {
        let families: [FlavorCategory]
        let names: Set<[String]>
        private let locations: [[String]: Place]
        private let ordered: [[String]]

        init(_ families: [FlavorCategory]) {
            self.families = families
            var index: [[String]: Place] = [:]
            var phrases: [[String]] = []
            func add(_ text: String, family: Int, group: Int?) {
                let phrase = words(text)
                guard !phrase.isEmpty, index[phrase] == nil else { return }
                phrases.append(phrase)
                index[phrase] = Place(family: family, group: group, isNamed: group != nil)
            }
            for (f, family) in families.enumerated() {
                for (g, group) in family.groups.enumerated() {
                    for name in group { add(name, family: f, group: g) }
                }
            }
            names = Set(phrases)
            for (f, family) in families.enumerated() {
                for keyword in family.keywords { add(keyword, family: f, group: nil) }
            }
            locations = index
            // Stable sort retains the wheel's tie break for equally long phrases.
            ordered = phrases.sorted { $0.count > $1.count }
        }

        func place(_ note: [String]) -> Place? {
            if let exact = locations[note] { return exact }
            guard note.count > 1,
                  let phrase = ordered.first(where: { contains(note, $0) }),
                  let match = locations[phrase] else { return nil }
            return Place(family: match.family, group: match.group, isNamed: false)
        }

        func phrases(in text: Set<String>, extra: Set<[String]>) -> [[String]] {
            // Only scan phrases whose first word actually occurs in the description.
            let relevant = ordered.filter { text.contains($0[0]) }
            let custom = extra.filter { !$0.isEmpty && locations[$0] == nil && text.contains($0[0]) }
            if custom.isEmpty { return relevant }
            return (relevant + custom).sorted { $0.count > $1.count }
        }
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
        in description: String, besides notes: [String], producerNotes: [String], wheel: Vocabulary
    ) -> [String] {
        guard !description.isEmpty else { return [] }
        let extra = Set(producerNotes.map(words))
        let names = wheel.names.union(extra)
        // Clause by clause, so in "not smoky, lots of blueberry" the "not" only covers smoky.
        let clauses = description.lowercased()
            .replacingOccurrences(of: "\\b(but|and|though)\\b", with: ",", options: .regularExpression)
            .components(separatedBy: CharacterSet(charactersIn: ".,;:!?\n()"))
        let tokens = clauses.map(words)
        let phrases = wheel.phrases(in: Set(tokens.joined()), extra: extra)
        var found: [[String]] = []
        for clause in tokens {
            var taken = Set<Int>()
            for phrase in phrases where !phrase.isEmpty && phrase.count <= clause.count {
                for start in 0...(clause.count - phrase.count) {
                    let range = start..<(start + phrase.count)
                    guard clause[range].elementsEqual(phrase), taken.isDisjoint(with: range) else { continue }
                    taken.formUnion(range)
                    let isAbsent = clause[max(0, start - 4)..<start].contains(where: negations.contains)
                    if !isAbsent, !found.contains(phrase) { found.append(phrase) }
                }
            }
        }

        let known = notes.map { words($0) }
        let specific = found.filter { names.contains($0) && !known.contains($0) }
        let covered = Set((known + specific).compactMap { wheel.place($0)?.family })
        let loose = found.filter { !names.contains($0) && !covered.contains(wheel.place($0)?.family ?? -1) }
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
        return (0...(text.count - phrase.count)).contains { text[$0..<($0 + phrase.count)].elementsEqual(phrase) }
    }
}
