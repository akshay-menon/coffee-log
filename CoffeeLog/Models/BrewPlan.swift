import Foundation

/// Claude's recipe for the next cup of a coffee, worked out from the bag and the cups logged so far.
/// Stored as JSON on the coffee with the cup history it was planned from, so it's only redone
/// after another cup is logged (or a cup is edited).
nonisolated struct BrewPlan: Codable, Equatable {
    var doseGrams: Double
    var waterGrams: Double
    var waterTempC: Double
    /// Just the grinder setting, e.g. "2.1", so it can go straight into the cup's grind field.
    var grindSetting: String
    var brewTimeSeconds: Int
    var inverted: Bool
    /// One or two sentences: what changed from the last cup and why (or why to keep it).
    var summary: String
    /// One line on any technique choice for this cup; empty when nothing is out of the ordinary.
    var technique: String
    var reasons: [CoffeeGuide.Reason]
    // Optional so saved plans from before the compact card still decode.
    var brief: BrewBrief? = nil

    static let schema: [String: Any] = {
        func string(_ description: String) -> [String: Any] { ["type": "string", "description": description] }
        return [
            "type": "object",
            "additionalProperties": false,
            "required": ["doseGrams", "waterGrams", "waterTempC", "grindSetting", "brewTimeSeconds",
                         "inverted", "summary", "technique", "reasons", "brief"],
            "properties": [
                "doseGrams": ["type": "number", "description": "Coffee dose in grams."],
                "waterGrams": ["type": "number", "description": "Total water in grams."],
                "waterTempC": ["type": "number", "description": "Water temperature in °C."],
                "grindSetting": string("Only the setting on their grinder, e.g. '2.1'. No other words. A short plain description only if the grinder's scale is unknown."),
                "brewTimeSeconds": ["type": "integer", "description": "Total brew time in seconds, including the press."],
                "inverted": ["type": "boolean", "description": "Whether to brew with the AeroPress inverted."],
                "summary": string("One or two sentences: what you changed from their most recent cup and why, based on its rating and comments, or why to keep the recipe as it is."),
                "brief": BrewBrief.schema,
                "technique": string("One short sentence on any technique choice for this cup (e.g. a gentler press). Empty string if nothing is out of the ordinary. Never basic AeroPress instructions."),
                "reasons": [
                    "type": "array",
                    "description": "Two to four entries for the settings that matter most for this cup, especially the ones you changed.",
                    "items": [
                        "type": "object",
                        "additionalProperties": false,
                        "required": ["setting", "choice", "why"],
                        "properties": [
                            "setting": string("The setting, e.g. 'Grind'."),
                            "choice": string("The choice and how it moved, e.g. '1.2, one click finer than last time'."),
                            "why": string("One sentence tying it to this coffee and to their earlier cups."),
                        ],
                    ],
                ],
            ],
        ]
    }()
}

/// Display copy only. The original tasting and full recommendation stay intact.
nonisolated struct BrewBrief: Codable, Equatable {
    let lastCup: String
    let nextBrew: String

    static let aimDescription = "One sentence under 70 characters, at most 12 words. Explain the intended taste benefit of the recipe in plain language. The settings are already visible. Omit numbers, ratings, headings, and background."
    static let schema: [String: Any] = [
        "type": "object",
        "additionalProperties": false,
        "required": ["lastCup", "nextBrew"],
        "properties": [
            "lastCup": [
                "type": "string",
                "description": "Only the latest cup's sensory verdict. Up to 8 words and 46 characters. Preserve negations. No quotes, scores or advice. Empty if no tasting evidence."
            ],
            "nextBrew": ["type": "string", "description": aimDescription]
        ]
    ]

    /// Use a complete sentence when offline or when a response runs long.
    static func concise(_ text: String?, limit: Int) -> String? {
        guard let text else { return nil }
        let line = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        guard !line.isEmpty else { return nil }
        if line.count <= limit { return line }
        var sentence: String?
        line.enumerateSubstrings(in: line.startIndex..., options: .bySentences) { part, _, _, stop in
            if let part, part.count <= limit {
                sentence = part
                stop = true
            }
        }
        return sentence
    }
}

extension CoffeeGuide.Recipe {
    /// The leading grinder setting from the guide's grind text ("2.1 (two and one click), fine end" → "2.1").
    nonisolated var grindSetting: String {
        let text = grind.trimmingCharacters(in: .whitespaces)
        guard let first = text.first, first.isNumber else { return text }
        return String(text.prefix { $0.isNumber || $0 == "." || $0 == "," })
    }
}
