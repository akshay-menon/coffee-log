import Foundation
import Observation

/// One line of a tasting-coach conversation, as saved on the cup.
nonisolated struct CoachLine: Codable, Equatable, Identifiable {
    enum Role: String, Codable { case coach, taster }
    var id = UUID()
    var role: Role
    var text: String
}

/// What the coach knows going in. Deliberately excludes the producer's notes: it coaches blind,
/// so comparing afterwards stays an honest test. Kept drink-neutral so it could coach wine later.
nonisolated struct CoachContext {
    /// "Label: value" lines describing the item (no producer's notes).
    var itemDetails: String
    /// Notes the taster found in earlier tastings of the same item, newest first.
    var earlierNotes: [[String]] = []
    /// The vocabulary to use for note names, as family → notes.
    var vocabulary: [(family: String, notes: [String])]
    var drink = "coffee"
}

/// Claude's reply each turn.
nonisolated struct CoachTurn: Codable, Equatable {
    var message: String
    var options: [String]
    var notes: [String]
    var done: Bool
    var summary: String

    static let schema: [String: Any] = [
        "type": "object",
        "additionalProperties": false,
        "required": ["message", "options", "notes", "done", "summary"],
        "properties": [
            "message": ["type": "string", "description": "What you say to the taster: a short reaction to their answer and one prompt or question. One to three sentences."],
            "options": [
                "type": "array",
                "description": "Two to four short answers they can tap (one to four words each). Empty when done.",
                "items": ["type": "string"],
            ],
            "notes": [
                "type": "array",
                "description": "Every flavor note they've identified so far, one flavor each, using vocabulary names where they fit.",
                "items": ["type": "string"],
            ],
            "done": ["type": "boolean", "description": "True when the tasting is wrapped up."],
            "summary": ["type": "string", "description": "When done: two or three sentences describing the cup in the taster's own voice (first person), using what they said. Otherwise an empty string."],
        ],
    ]
}

/// Runs a guided tasting with Claude: it asks one question at a time and narrows in on notes.
@Observable
final class TastingCoachSession {
    private(set) var lines: [CoachLine] = []
    private(set) var options: [String] = []
    private(set) var notes: [String] = []
    private(set) var summary = ""
    private(set) var isDone = false
    private(set) var isThinking = false
    private(set) var errorMessage: String?

    private let context: CoachContext
    /// The API conversation. Assistant turns are kept as the raw JSON Claude returned.
    private var history: [[String: String]] = []

    init(context: CoachContext) {
        self.context = context
    }

    var hasStarted: Bool { !history.isEmpty }

    func start() async {
        guard history.isEmpty else { return }
        history.append(["role": "user", "content": "I'm ready. My cup has cooled a little. Let's start."])
        await requestTurn()
    }

    func answer(_ text: String) async {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !isThinking else { return }
        lines.append(CoachLine(role: .taster, text: trimmed))
        options = []
        history.append(["role": "user", "content": trimmed])
        await requestTurn()
    }

    /// Asks Claude to wrap up now with what's been found.
    func finish() async {
        guard !isDone, !isThinking else { return }
        history.append(["role": "user", "content": "That's all for now. Please wrap up with my notes and a summary."])
        await requestTurn()
    }

    /// Tries the last request again after an error.
    func retry() async {
        errorMessage = nil
        await requestTurn()
    }

    var transcriptData: Data? {
        lines.isEmpty ? nil : try? JSONEncoder().encode(lines)
    }

    private func requestTurn() async {
        guard let key = APIKeyStore.current else {
            errorMessage = ClaudeError.missingKey.localizedDescription
            return
        }
        isThinking = true
        errorMessage = nil
        defer { isThinking = false }
        do {
            let json = try await ClaudeClient(apiKey: key).structuredResponse(
                system: Self.systemPrompt(for: context),
                messages: history,
                schema: CoachTurn.schema,
                effort: "low",
                maxTokens: 4000
            )
            let turn = try JSONDecoder().decode(CoachTurn.self, from: json)
            history.append(["role": "assistant", "content": String(decoding: json, as: UTF8.self)])
            lines.append(CoachLine(role: .coach, text: turn.message))
            options = turn.done ? [] : turn.options
            notes = NoteText.normalize(turn.notes)
            if turn.done {
                summary = turn.summary
                isDone = true
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private static func systemPrompt(for context: CoachContext) -> String {
        let vocabulary = context.vocabulary
            .map { "- \($0.family): \($0.notes.joined(separator: ", "))" }
            .joined(separator: "\n")
        var prompt = """
            You are a warm, encouraging \(context.drink) tasting coach. The person is drinking a cup right now \
            and wants to get better at identifying tasting notes. Guide them through the cup one step at a \
            time, asking one question per turn.

            How to coach:
            - Move through the cup in order: aroma, first impression, acidity (what kind of brightness), \
            sweetness (what kind), flavors, body/mouthfeel, finish. Skip or revisit steps as their answers suggest.
            - Give practical prompts: smell before sipping, slurp with a little air, hold it on the tongue, \
            notice the aftertaste after swallowing.
            - Prefer contrast questions that narrow things down, from a family to a specific note: \
            "Is the brightness more citrus-like or more like berries?", then "fresh blueberry or blueberry jam?". \
            Offer two to four tappable options, and always include a way out like "Not sure" or "Neither".
            - Accept vague or "wrong-sounding" answers; there are no wrong answers. Reflect their words back \
            and help them name what they're noticing. Keep it short and conversational.
            - Add a note to `notes` only once they've confirmed it or clearly described it. Use names from the \
            vocabulary below when they fit; keep one flavor per note.
            - After about six to ten questions, or when they say they're done, wrap up: set `done` to true, \
            give the final `notes`, and write the `summary`.

            You coach blind: you are not told the producer's tasting notes. Don't guess what they "should" taste \
            or steer toward particular notes; follow what they notice. You may use general knowledge of the \
            origin and process to choose which contrasts to offer.

            Vocabulary:
            \(vocabulary)

            The \(context.drink):
            \(context.itemDetails)
            """
        let earlier = context.earlierNotes.filter { !$0.isEmpty }.prefix(3)
        if !earlier.isEmpty {
            prompt += "\n\nWhat they noticed in earlier cups of it (newest first; you can invite them to check these again):\n"
            prompt += earlier.map { "- " + $0.joined(separator: ", ") }.joined(separator: "\n")
        }
        return prompt
    }
}
