import Foundation

/// A Claude-written explainer and AeroPress recipe for one bag, with the reasoning behind each setting.
/// Stored as JSON on the coffee. Guides saved in an older shape fail to decode and are simply rewritten.
nonisolated struct CoffeeGuide: Codable, Equatable {
    struct Recipe: Codable, Equatable {
        var doseGrams: Double
        var waterGrams: Double
        var waterTempC: Double
        var grind: String
        var brewTimeSeconds: Int
        var inverted: Bool
        /// One line on anything unusual about the technique for this coffee; empty when nothing is.
        var technique: String
    }

    /// Why one setting (ratio, temperature, grind, time…) was chosen for this coffee.
    struct Reason: Codable, Equatable, Hashable {
        var setting: String
        var choice: String
        var why: String
    }

    struct Adjustment: Codable, Equatable, Hashable {
        var problem: String
        var fix: String
    }

    /// What kind of coffee this is, in a couple of sentences.
    var overview: String
    var origin: String
    var process: String
    /// Empty when the variety isn't known.
    var variety: String
    /// Empty when the altitude isn't known.
    var altitude: String
    /// What the roaster's notes and the details suggest the cup will be like.
    var whatToExpect: String
    var recipe: Recipe
    /// The overall logic: what about this coffee drives the recipe, and which way it pushes.
    var approach: String
    var reasons: [Reason]
    var adjustments: [Adjustment]
    /// Compact rationale for the first brew. Older guides only have the full approach.
    var brewAim: String? = nil

    /// Optional so recipes saved before the library was added still decode.
    var sourceIDs: [String]? = nil
    var sources: [BrewReference]? = nil

    static func schema(for grinder: String) -> [String: Any] {
        func string(_ description: String) -> [String: Any] { ["type": "string", "description": description] }
        return [
            "type": "object",
            "additionalProperties": false,
            "required": ["overview", "origin", "process", "variety", "altitude", "whatToExpect",
                         "recipe", "approach", "reasons", "adjustments", "brewAim", "sourceIDs"],
            "properties": [
                "sourceIDs": BrewEvidence.sourceSchema,
                "overview": string("Two or three sentences on what kind of coffee this is."),
                "origin": string("What this country and region are known for in coffee and how that shows in the cup."),
                "process": string("What this processing method means, in plain words, and how it affects flavor."),
                "variety": string("What the variety is known for. Empty string if the variety isn't given."),
                "altitude": string("What the growing altitude means for the bean and cup. Empty string if not given."),
                "whatToExpect": string("What the tasting notes and details suggest the cup will taste and feel like, and what to look for."),
                "recipe": [
                    "type": "object",
                    "additionalProperties": false,
                    "required": ["doseGrams", "waterGrams", "waterTempC", "grind", "brewTimeSeconds", "inverted", "technique"],
                    "properties": [
                        "doseGrams": ["type": "number", "description": "Coffee dose in grams."],
                        "waterGrams": ["type": "number", "description": "Total water in grams."],
                        "waterTempC": ["type": "number", "description": "Water temperature in °C."],
                        "grind": BrewingGear.grindSchema(for: grinder, description: "The setting on their grinder followed by a few words, e.g. '2.1 (two and one click), fine end'. A plain description only if the grinder's scale is unknown."),
                        "brewTimeSeconds": ["type": "integer", "description": "Total brew time in seconds, including the press."],
                        "inverted": ["type": "boolean", "description": "Whether to brew with the AeroPress inverted."],
                        "technique": string("One short sentence on any technique choice specific to this coffee (e.g. a longer bloom for a very fresh roast, a gentle press). Empty string if nothing is out of the ordinary. Never basic AeroPress instructions."),
                    ],
                ],
                "approach": string("Two or three sentences on the overall logic: which properties of this coffee (roast level, process, density/altitude, variety, freshness) drive the recipe and whether they call for more or less extraction."),
                "brewAim": string(BrewBrief.aimDescription),
                "reasons": [
                    "type": "array",
                    "description": "One entry each for ratio, water temperature, grind and brew time (plus dose or inversion only if they're a deliberate choice).",
                    "items": [
                        "type": "object",
                        "additionalProperties": false,
                        "required": ["setting", "choice", "why"],
                        "properties": [
                            "setting": string("The setting, e.g. 'Temperature'."),
                            "choice": string("The choice relative to a typical AeroPress cup, e.g. '94 °C, on the hot side'."),
                            "why": string("One or two sentences tying the choice to this coffee's properties and to how it changes the taste."),
                        ],
                    ],
                ],
                "adjustments": [
                    "type": "array",
                    "description": "Two to four common problems and how to fix them for this coffee.",
                    "items": [
                        "type": "object",
                        "additionalProperties": false,
                        "required": ["problem", "fix"],
                        "properties": [
                            "problem": string("What the cup tastes like, e.g. 'Sour or thin'."),
                            "fix": string("What to change, e.g. 'One click finer on the grinder, or water 2°C hotter'."),
                        ],
                    ],
                ],
            ],
        ]
    }
}
