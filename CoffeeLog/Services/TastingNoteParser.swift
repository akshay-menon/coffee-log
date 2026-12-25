import Foundation
import FoundationModels

@Generable
struct ExtractedTastingNotes {
    @Guide(description: "Flavor and aroma notes the taster says they detect, each a short name like Blueberry, Black tea or Brown sugar.")
    var notes: [String]
}

/// Turns a free-form spoken or typed tasting description into flavor notes.
enum TastingNoteParser {
    /// Words the speech recognizer should expect when describing a coffee: every note on the
    /// flavor wheel plus common tasting vocabulary that general dictation tends to mishear.
    static let speechVocabulary: [String] = {
        let tasting = [
            "berry", "berries", "berry-like", "red berries", "dark berries", "citrus", "citrusy",
            "stone fruits", "dried fruit", "cocoa", "toffee", "molasses", "spice", "spicy",
            "acidity", "acidic", "bright", "juicy", "mouthfeel", "body", "finish", "aftertaste",
            "sweetness", "bitterness", "astringent", "silky", "syrupy", "tea-like", "clean", "lingering",
            "floral", "florals", "fruity", "stone fruit", "red fruit", "tropical", "citric", "malic",
            "jammy", "winey", "fermented", "funky", "boozy", "nutty", "chocolatey", "caramelly",
            "bergamot", "blackcurrant", "panela", "demerara", "nougat", "praline", "lychee",
            "tamarind", "rooibos", "oolong", "nectarine", "cacao nib", "AeroPress",
        ]
        return FlavorWheel.categories.flatMap(\.notes) + tasting
    }()

    struct Result {
        var notes: [String]
        var usedAppleIntelligence: Bool
    }

    static func notes(from description: String) async -> Result {
        let text = description.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return Result(notes: [], usedAppleIntelligence: false) }
        if let notes = try? await extractWithModel(text) {
            return Result(notes: notes, usedAppleIntelligence: true)
        }
        return Result(notes: keywordNotes(in: text), usedAppleIntelligence: false)
    }

    // MARK: - Apple Intelligence

    private static func extractWithModel(_ text: String) async throws -> [String] {
        guard case .available = SystemLanguageModel.default.availability else {
            throw CancellationError()
        }
        let vocabulary = FlavorWheel.categories.flatMap(\.notes).joined(separator: ", ")
        let session = LanguageModelSession(instructions: """
            You turn a coffee taster's spoken description into a list of flavor notes.
            The text comes from speech recognition, so some words may be misheard sound-alikes.
            When a word is clearly a misheard flavor, use the flavor it sounds like
            (for example "parry" means berry, "jazz mean" means jasmine, "burger mot" means bergamot).
            When the taster means one of these known notes, use its exact name: \(vocabulary).
            Use a short custom note (one to three words) only if nothing in the list fits.
            Leave out flavors the taster says are absent (for example "not bitter").
            Leave out structure words that aren't flavors, like acidity, body, sweetness, finish or mouthfeel.
            """)
        let response = try await session.respond(
            to: "Taster's description: \(text)",
            generating: ExtractedTastingNotes.self
        )
        return clean(response.content.notes)
    }

    // MARK: - Keyword fallback

    /// Everyday words that point at a note on the wheel.
    private static let synonyms: [String: String] = [
        "chocolate": "Milk chocolate", "chocolatey": "Milk chocolate", "chocolaty": "Milk chocolate",
        "cacao": "Cocoa", "caramelly": "Caramel", "caramelised": "Caramel", "caramelized": "Caramel",
        "berries": "Raspberry", "blueberries": "Blueberry", "raspberries": "Raspberry",
        "strawberries": "Strawberry", "blackberries": "Blackberry", "cherries": "Cherry",
        "lemony": "Lemon", "orangey": "Orange", "apple": "Red apple", "apples": "Red apple",
        "peaches": "Peach", "plums": "Plum", "grapes": "Grape", "raisins": "Raisin",
        "tea": "Black tea", "floral": "Jasmine", "flowery": "Jasmine", "nutty": "Hazelnut",
        "nuts": "Hazelnut", "almonds": "Almond", "toasty": "Toast", "smoke": "Smoky",
        "spicy": "Cinnamon", "boozy": "Rum", "wine": "Winey", "grassy": "Grassy", "earth": "Earthy",
        "syrup": "Maple syrup", "sugar": "Brown sugar",
    ]

    private static let negations: Set<String> = ["no", "not", "without", "never", "zero", "lacks", "lacking", "isn't", "wasn't"]

    private static let phrases: [(words: [String], note: String)] = {
        // Candidate phrases: every known note plus synonyms, longest first so
        // "dark chocolate" wins over "chocolate".
        var phrases: [(words: [String], note: String)] = FlavorWheel.categories
            .flatMap(\.notes)
            .map { ($0.lowercased().split(separator: " ").map(String.init), $0) }
        phrases += synonyms.map { ([$0.key], $0.value) }
        return phrases.sorted { $0.words.count > $1.words.count }
    }()

    static func keywordNotes(in text: String) -> [String] {
        let words = text.lowercased()
            .components(separatedBy: CharacterSet.letters.union(CharacterSet(charactersIn: "'")).inverted)
            .filter { !$0.isEmpty }

        var found: [(position: Int, note: String)] = []
        var consumed = Set<Int>()
        for phrase in phrases {
            let length = phrase.words.count
            guard length <= words.count else { continue }
            for start in 0...(words.count - length) {
                let range = start..<(start + length)
                guard words[range].elementsEqual(phrase.words), consumed.isDisjoint(with: range) else { continue }
                consumed.formUnion(range)
                let preceding = words[max(0, start - 2)..<start]
                if preceding.contains(where: negations.contains) { continue }
                if !found.contains(where: { $0.note == phrase.note }) { found.append((start, phrase.note)) }
            }
        }
        // Keep the order they were mentioned in.
        return found.sorted { $0.position < $1.position }.map(\.note)
    }

    private static func clean(_ notes: [String]) -> [String] {
        var result: [String] = []
        for note in notes.flatMap({ NoteText.split($0) }) {
            let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
            guard !trimmed.isEmpty, trimmed.count <= 30 else { continue }
            let canonical = FlavorWheel.canonical(trimmed)
            if !result.contains(where: { $0.caseInsensitiveCompare(canonical) == .orderedSame }) {
                result.append(canonical)
            }
        }
        return Array(result.prefix(10))
    }
}
