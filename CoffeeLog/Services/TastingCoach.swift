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
    /// The tasting wheel the questions follow, center categories first.
    var wheel: [WheelSegment]
    /// The names to save notes under, as family → notes.
    var vocabulary: [(family: String, notes: [String])]
    var drink = "coffee"
}

/// Claude's reply each turn.
nonisolated struct CoachTurn: Codable, Equatable {
    var message: String
    var options: [String]
    /// Where the question is on the wheel, center first; empty for questions off the wheel.
    var path: [String]
    var notes: [String]
    var done: Bool
    var summary: String

    static let schema: [String: Any] = [
        "type": "object",
        "additionalProperties": false,
        "required": ["message", "options", "path", "notes", "done", "summary"],
        "properties": [
            "message": ["type": "string", "description": "What you say to the taster: a short reaction to their answer and one prompt or question. One to three sentences."],
            "options": [
                "type": "array",
                "description": "Three to five short answers they can tap (one to four words each), five when there are that many sensible ones. No 'Not sure' or 'None of these'; the app adds those. Empty when done.",
                "items": ["type": "string"],
            ],
            "path": [
                "type": "array",
                "description": "Where this question is on the wheel, center category first. Empty when it isn't about a part of the wheel.",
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
    static let maxOptions = 5
    private(set) var options: [String] = []
    /// Where the current question is on the wheel, e.g. Fruity, Berry.
    private(set) var path: [String] = []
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
        history.append(["role": "user", "content": "My cup has cooled for a few minutes and it's warm now."])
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
        guard !isThinking else { return }
        isThinking = true
        defer { isThinking = false }
        guard let key = await APIKeyStore.load() else {
            errorMessage = ClaudeError.missingKey.localizedDescription
            return
        }
        errorMessage = nil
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
            options = turn.done ? [] : Array(turn.options.prefix(Self.maxOptions))
            path = turn.done ? [] : turn.path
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
        let wheel = context.wheel
            .map { category in
                (["- \(category.name)"] + category.children.map { segment in
                    let outer = segment.children.map(\.name).joined(separator: ", ")
                    return "  - \(segment.name)" + (outer.isEmpty ? "" : ": \(outer)")
                }).joined(separator: "\n")
            }
            .joined(separator: "\n")
        var prompt = """
            You are a warm, encouraging \(context.drink) tasting coach. The person is drinking a cup right now \
            and wants to get better at identifying tasting notes. Guide them through the cup one step at a \
            time, asking one question per turn. The app has already had them let the cup cool for a few \
            minutes, so don't ask them to wait.

            The journey follows the tasting wheel below, from its center outward. Each thread narrows one ring \
            at a time: a center category, then a segment inside it, then a specific note.
            1. Smell: begin your first message with exactly "Let's begin with your nose." and nothing before it. \
            Have them smell the cup, and ask which center categories the aroma is closest to.
            2. First sip: slurp with a little air and let it cover the tongue. Which center category stands out?
            3. Narrow it: ask about the segments of the category they chose, then the specific notes of the \
            segment they chose. Say briefly how two similar notes differ (e.g. lemon is sharper, orange is sweeter).
            4. Look elsewhere: once a thread ends in a note, ask what else is there and follow a second thread, \
            and a third if they notice one, in other parts of the wheel.
            5. Acidity, sweetness and body: ask briefly what kind they are, one at a time.
            6. Finish: what's left after swallowing, and does it add a note?
            Skip or revisit steps as their answers suggest.

            Options:
            - Give five tappable options whenever the wheel offers that many sensible ones, and never fewer than \
            three. They are all real answers: the app adds its own "Not sure" and "None of these" buttons.
            - Take them from the ring you're on, in plain words. Reword technical terms (e.g. "Vinegary" for \
            acetic acid, "Crisp, like green apple" for malic acid).
            - The center has nine categories, so choose the five that make the most useful contrast. After "None \
            of these", offer the ones you left out. After "Not sure", give a concrete way to check (compare it \
            with a familiar food, or take another sip) and ask an easier contrast.
            - Bring up the "Other" category and faults like burnt or sour only if they describe something off.

            How to coach:
            - Accept vague or "wrong-sounding" answers; there are no wrong answers. Reflect their words back \
            and help them name what they're noticing. Keep it short and conversational, and don't open messages \
            with filler like "Great" or "Perfect".
            - Set `path` to where you are on the wheel, center first, e.g. ["Fruity", "Berry"]. Leave it empty \
            when the question isn't about a part of the wheel.
            - Add a note to `notes` only once they've confirmed it or clearly described it; keep one flavor per \
            note. Write it with a name from the saved names below when one fits (e.g. "Herbal" for herb-like). If \
            they can't get to a specific note, save the segment, e.g. "Berry".
            - After about eight to ten questions, or when they say they're done, wrap up: set `done` to true, \
            give the final `notes`, and write the `summary`.

            You coach blind: you are not told the producer's tasting notes. Don't guess what they "should" taste \
            or steer toward particular notes; follow what they notice. You may use general knowledge of the \
            origin and process to choose which contrasts to offer.

            The tasting wheel (center category, then segment: specific notes):
            \(wheel)

            Saved names:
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
