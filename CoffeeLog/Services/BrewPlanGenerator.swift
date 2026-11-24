import Foundation

/// Plans the next cup of a coffee with Claude, from the bag and the cups logged so far.
enum BrewPlanGenerator {
    static func generate(for coffee: Coffee) async throws -> BrewPlan {
        guard let key = APIKeyStore.current else { throw ClaudeError.missingKey }

        var prompt = """
            They're about to brew another cup of this coffee. Plan it: start from their most recent cup and \
            use the ratings, notes and comments across their cups to decide what to change. Change one or \
            two settings at a time, in small steps (a click or two on the grinder, 1–2 °C, 15–30 s), so \
            they can tell what made the difference. If the last cup was rated 5 or they were happy with \
            it, keep it and say so. If a comment asks for a change, follow it unless the cups argue against it.

            """
        prompt += CoffeeGuideGenerator.context(for: coffee, cups: 8)
        if let recipe = coffee.guide?.recipe {
            prompt += "\n\nThe recipe suggested when they got this coffee: \(recipe.doseGrams.formatted())g coffee, "
            prompt += "\(recipe.waterGrams.formatted())g water, \(recipe.waterTempC.formatted())°C, "
            prompt += "grind \(recipe.grind), \(recipe.brewTimeSeconds)s\(recipe.inverted ? ", inverted" : "")"
        }

        let json = try await ClaudeClient(apiKey: key).structuredResponse(
            system: CoffeeGuideGenerator.system,
            messages: [["role": "user", "content": prompt]],
            schema: BrewPlan.schema,
            effort: "low",
            maxTokens: 6000
        )
        return try JSONDecoder().decode(BrewPlan.self, from: json)
    }
}
