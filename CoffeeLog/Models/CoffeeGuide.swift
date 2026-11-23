import Foundation

/// A Claude-written explainer and AeroPress brewing guide for one bag. Stored as JSON on the coffee.
nonisolated struct CoffeeGuide: Codable, Equatable {
    struct Recipe: Codable, Equatable {
        var doseGrams: Double
        var waterGrams: Double
        var waterTempC: Double
        var grind: String
        var brewTimeSeconds: Int
        var inverted: Bool
        var steps: [String]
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
    var whyThisRecipe: String
    var adjustments: [Adjustment]

    /// JSON schema for structured output. Every object needs `additionalProperties: false`.
    static let schema: [String: Any] = {
        func string(_ description: String) -> [String: Any] { ["type": "string", "description": description] }
        return [
            "type": "object",
            "additionalProperties": false,
            "required": ["overview", "origin", "process", "variety", "altitude", "whatToExpect", "recipe", "whyThisRecipe", "adjustments"],
            "properties": [
                "overview": string("Two or three sentences on what kind of coffee this is."),
                "origin": string("What this country and region are known for in coffee and how that shows in the cup."),
                "process": string("What this processing method means, in plain words, and how it affects flavor."),
                "variety": string("What the variety is known for. Empty string if the variety isn't given."),
                "altitude": string("What the growing altitude means for the bean and cup. Empty string if not given."),
                "whatToExpect": string("What the tasting notes and details suggest the cup will taste and feel like, and what to look for."),
                "recipe": [
                    "type": "object",
                    "additionalProperties": false,
                    "required": ["doseGrams", "waterGrams", "waterTempC", "grind", "brewTimeSeconds", "inverted", "steps"],
                    "properties": [
                        "doseGrams": ["type": "number", "description": "Coffee dose in grams."],
                        "waterGrams": ["type": "number", "description": "Total water in grams."],
                        "waterTempC": ["type": "number", "description": "Water temperature in °C."],
                        "grind": string("Grind size in plain words, e.g. 'medium-fine, like table salt'."),
                        "brewTimeSeconds": ["type": "integer", "description": "Total brew time in seconds, including the press."],
                        "inverted": ["type": "boolean", "description": "Whether to brew with the AeroPress inverted."],
                        "steps": [
                            "type": "array",
                            "description": "Three to six short steps.",
                            "items": ["type": "string"],
                        ],
                    ],
                ],
                "whyThisRecipe": string("One or two sentences on why this recipe suits this coffee."),
                "adjustments": [
                    "type": "array",
                    "description": "Two to four common problems and how to fix them for this coffee.",
                    "items": [
                        "type": "object",
                        "additionalProperties": false,
                        "required": ["problem", "fix"],
                        "properties": [
                            "problem": string("What the cup tastes like, e.g. 'Sour or thin'."),
                            "fix": string("What to change, e.g. 'Grind a little finer or use water 2°C hotter'."),
                        ],
                    ],
                ],
            ],
        ]
    }()
}
