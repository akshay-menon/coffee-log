import Foundation

/// Writes a `CoffeeGuide` for a coffee with Claude.
enum CoffeeGuideGenerator {
    private static let system = """
        You are a specialty-coffee educator and brewing expert. You're helping someone who brews AeroPress \
        every day and is learning to taste coffee and pick out tasting notes. Explain coffee terms in plain \
        words and keep each field short: one to three sentences.

        Be accurate. Base what you say on the bag details given and on well-established coffee knowledge \
        about the country, region, process and variety. Don't invent facts about the specific farm, \
        producer or lot; when something is general rather than specific to this coffee, say "typically". \
        Leave the variety or altitude field as an empty string when that detail isn't given.

        The recipe is for one cup on an AeroPress. They already know how to use one, so never explain \
        the basics (rinsing the filter, stirring, capping, pressing). What they want is the reasoning: \
        why this coffee calls for this recipe. Work it out from the coffee's properties:
        - Roast level: lighter roasts are denser and less soluble, so they generally want hotter water, \
        a finer grind, a longer steep or a tighter ratio to extract fully; darker roasts extract easily \
        and turn bitter, so they want cooler water, a coarser grind or a shorter steep.
        - Process: naturals and anaerobic coffees often taste better slightly cooler or shorter, to keep \
        the fruit clean and the ferment in check; washed coffees can usually take more extraction for clarity \
        and sweetness; honey sits between.
        - Altitude and variety: high-grown beans and some varieties (e.g. SL28, Gesha) are denser and \
        usually take more heat or a finer grind.
        - Freshness: compare the roast date with today's date. Very fresh coffee (under about a week) \
        degasses a lot and may want a longer bloom; older coffee may want a little more extraction.
        - Tasting notes: lean the recipe toward what the roaster says is there (e.g. more body for \
        chocolate and nut notes, more clarity for floral and citrus notes).
        Say which way each choice moves away from a typical AeroPress cup (about 1:15, 92 °C, medium-fine, \
        2 minutes) and why, in terms of how it changes what they'll taste. If their previous cups are \
        listed, use the ratings, recipes and comments to adjust the recipe, and say what you changed.

        Their grinder is named in the request. Give the grind as a setting on that grinder (e.g. "2.1") \
        followed by a few plain words, and express grind changes in the reasons and fixes in its terms \
        (e.g. "one click finer"). Only fall back to a plain description if you don't know its scale. \
        Grind settings in their previous cups are on the same grinder.
        """

    static func generate(for coffee: Coffee) async throws -> CoffeeGuide {
        guard let key = APIKeyStore.current else { throw ClaudeError.missingKey }

        let today = Date.now.formatted(date: .long, time: .omitted)
        let grinder = BrewingGear.grinder
        var prompt = "Write a guide for this coffee. Today is \(today).\n\nTheir grinder: \(grinder)"
        if let notes = BrewingGear.grinderNotes(for: grinder) {
            prompt += "\n\(notes)"
        }
        prompt += "\n\nBag details:\n\(coffee.guideSourceDescription)"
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
