import Foundation

/// Writes a `CoffeeGuide` for a coffee with Claude.
enum CoffeeGuideGenerator {
    private static let system = """
        You are a friendly specialty-coffee educator and AeroPress expert. You're helping someone who is \
        learning to taste coffee and pick out tasting notes. Explain terms in plain words and keep each \
        field short: one to three sentences.

        Be accurate. Base what you say on the bag details given and on well-established coffee knowledge \
        about the country, region, process and variety. Don't invent facts about the specific farm, \
        producer or lot; when something is general rather than specific to this coffee, say "typically". \
        Leave the variety or altitude field as an empty string when that detail isn't given.

        The recipe is for one cup on an AeroPress. Choose dose, ratio, temperature, grind and time for \
        this coffee's roast level, process and likely density. If the person's previous cups are listed, \
        use their ratings and comments to adjust the recipe.
        """

    static func generate(for coffee: Coffee) async throws -> CoffeeGuide {
        guard let key = APIKeyStore.current else { throw ClaudeError.missingKey }

        var prompt = "Write a guide for this coffee.\n\nBag details:\n\(coffee.guideSourceDescription)"
        let cups = coffee.sortedTastings.prefix(5)
        if !cups.isEmpty {
            prompt += "\n\nTheir cups of this coffee so far (newest first):\n"
            prompt += cups.map(describe).joined(separator: "\n")
        }

        let json = try await ClaudeClient(apiKey: key).structuredResponse(
            system: system,
            prompt: prompt,
            schema: CoffeeGuide.schema
        )
        return try JSONDecoder().decode(CoffeeGuide.self, from: json)
    }

    private static func describe(_ cup: Tasting) -> String {
        var parts: [String] = []
        parts.append(cup.rating > 0 ? "rated \(cup.rating)/5" : "not rated")
        parts.append("\(cup.doseGrams.formatted())g coffee, \(cup.waterGrams.formatted())g water, \(cup.waterTempC.formatted())°C")
        parts.append("\(cup.brewSeconds)s\(cup.inverted ? ", inverted" : "")")
        if !cup.grindSetting.isEmpty { parts.append("grind \(cup.grindSetting)") }
        if !cup.flavorNotes.isEmpty { parts.append("tasted: \(cup.flavorNotes.joined(separator: ", "))") }
        if !cup.comments.isEmpty { parts.append("comments: \(cup.comments)") }
        return "- " + parts.joined(separator: "; ")
    }
}
