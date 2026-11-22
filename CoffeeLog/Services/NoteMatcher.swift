import Foundation

nonisolated enum NoteMatchLevel {
    case none, close, exact
}

/// How one of the producer's (roaster's) notes lines up with what the taster found.
nonisolated struct NoteMatch: Identifiable {
    let producerNote: String
    let level: NoteMatchLevel
    /// For close matches: the note or word of yours that it lines up with ("berry", "Raspberry").
    let because: String?
    /// The taster's note that matched, when the match came from a note rather than the description.
    let yourNote: String?

    var id: String { producerNote }
}

/// Compares a producer's notes with the taster's notes and description.
///
/// - Exact: the same note (ignoring case and plurals).
/// - Close: the same flavor family. Either the taster named another note in that family
///   (Raspberry vs Strawberry) or described the family loosely anywhere ("berry-like acidity").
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
        producerNotes.map { note in
            match(note, yourNotes: yourNotes, description: description, families: families)
        }
    }

    private static func match(
        _ producerNote: String,
        yourNotes: [String],
        description: String,
        families: [FlavorCategory]
    ) -> NoteMatch {
        // Exact.
        if let same = yourNotes.first(where: { key($0) == key(producerNote) }) {
            return NoteMatch(producerNote: producerNote, level: .exact, because: nil, yourNote: same)
        }

        guard let family = family(of: producerNote, in: families) else {
            return NoteMatch(producerNote: producerNote, level: .none, because: nil, yourNote: nil)
        }

        // Close: another of your notes in the same family.
        if let sibling = yourNotes.first(where: { self.family(of: $0, in: families)?.id == family.id }) {
            return NoteMatch(producerNote: producerNote, level: .close, because: sibling, yourNote: sibling)
        }

        // Close: the family described in words, in your description or a custom note.
        let text = ([description] + yourNotes).joined(separator: " ")
        let phrases = (family.keywords + family.notes).sorted { $0.count > $1.count }
        if let phrase = phrases.first(where: { containsPhrase(text, $0) }) {
            return NoteMatch(producerNote: producerNote, level: .close, because: phrase.lowercased(), yourNote: nil)
        }

        return NoteMatch(producerNote: producerNote, level: .none, because: nil, yourNote: nil)
    }

    /// The family a note belongs to: by name on the wheel, or by family words inside a custom note
    /// ("Red berries" → Berry).
    static func family(of note: String, in families: [FlavorCategory] = FlavorWheel.categories) -> FlavorCategory? {
        if let named = families.first(where: { $0.notes.contains { key($0) == key(note) } }) {
            return named
        }
        return families.first { family in
            (family.keywords + family.notes).contains { containsPhrase(note, $0) }
        }
    }

    /// Lowercased and roughly singular, so "Blueberries" equals "Blueberry".
    private static func key(_ note: String) -> String {
        var value = note.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        if value.hasSuffix("ies") {
            value = String(value.dropLast(3)) + "y"
        } else if value.hasSuffix("s"), !value.hasSuffix("ss") {
            value = String(value.dropLast())
        }
        return value
    }

    private static func containsPhrase(_ text: String, _ phrase: String) -> Bool {
        let pattern = "\\b" + NSRegularExpression.escapedPattern(for: phrase.lowercased()) + "\\b"
        return text.lowercased().range(of: pattern, options: .regularExpression) != nil
    }
}
