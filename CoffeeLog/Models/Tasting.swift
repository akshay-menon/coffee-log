import Foundation
import SwiftData

/// One cup of a coffee: what I tasted and how I brewed it.
@Model
final class Tasting {
    var date: Date = Date.now
    /// 0 = not rated, otherwise 1–5.
    var rating: Int = 0
    var wouldBuyAgain: Bool = false
    var flavorNotes: [String] = []
    /// What I said (or typed) when describing the cup, before it was turned into notes.
    var tastingDescription: String = ""
    var comments: String = ""
    /// The tasting-coach conversation for this cup, if one was used (JSON-encoded `[CoachLine]`).
    var coachTranscript: Data?

    // Sensory scores: 0 = not scored, otherwise 1–5.
    var acidity: Int = 0
    var sweetness: Int = 0
    var mouthfeel: Int = 0
    var bitterness: Int = 0

    // AeroPress recipe.
    var doseGrams: Double = 15
    var waterGrams: Double = 230
    var waterTempC: Double = 93
    var grindSetting: String = ""
    var brewSeconds: Int = 120
    var inverted: Bool = false

    var coffee: Coffee?

    init(date: Date = .now) {
        self.date = date
    }

    /// Inputs used by recipeDescription, without repeating note matching and localized formatting.
    var planInputs: [String] {
        let measurements = [String(date.timeIntervalSinceReferenceDate), String(rating), String(wouldBuyAgain),
                            String(doseGrams), String(waterGrams), String(waterTempC), grindSetting,
                            String(brewSeconds), String(inverted)]
        let feedback = [String(acidity), String(sweetness), String(mouthfeel), String(bitterness),
                        tastingDescription, comments]
        return measurements + feedback + flavorNotes
    }

    /// The cup's recipe and everything said about it on one line, as Claude is told it.
    var recipeDescription: String { recipeDescription(for: BrewingGear.grinder) }

    func recipeDescription(for grinder: String) -> String {
        var parts: [String] = [date.formatted(date: .abbreviated, time: .omitted)]
        parts.append(rating > 0 ? "rated \(rating)/5" : "not rated")
        parts.append("\(doseGrams.formatted())g coffee, \(waterGrams.formatted())g water, \(waterTempC.formatted())°C")
        parts.append("\(brewSeconds)s\(inverted ? ", inverted" : "")")
        if !grindSetting.isEmpty, !OdeDial.matches(grinder) || OdeDial.settings.contains(grindSetting) {
            parts.append("grind \(grindSetting)")
        }
        if !flavorNotes.isEmpty { parts.append("tasted: \(flavorNotes.joined(separator: ", "))") }
        if !tastingDescription.isEmpty { parts.append("described as: \(tastingDescription)") }
        let scores = [("acidity", acidity), ("sweetness", sweetness), ("body", mouthfeel), ("bitterness", bitterness)]
            .filter { $0.1 > 0 }
            .map { "\($0.0) \($0.1)/5" }
        if let comparison = roasterComparisonDescription { parts.append(comparison) }
        if !scores.isEmpty { parts.append("scores: \(scores.joined(separator: ", "))") }
        if wouldBuyAgain { parts.append("would buy again") }
        if !comments.isEmpty { parts.append("comments: \(comments)") }
        return "- " + parts.joined(separator: "; ")
    }

    var hasTastingNotes: Bool {
        !flavorNotes.isEmpty || !tastingDescription.isEmpty
    }

    /// How near the cup came to the roaster's notes, as Claude is told it, or nil if there's nothing to compare.
    private var roasterComparisonDescription: String? {
        guard hasTastingNotes else { return nil }
        let matches = roasterMatches
        guard !matches.isEmpty else { return nil }
        let details = matches.map { match in
            switch match.level {
            case .exact: "\(match.producerNote) found"
            case .close: "\(match.producerNote) nearly (tasted \(match.because ?? ""))"
            case .approximate: "\(match.producerNote) only the same family (tasted \(match.because ?? ""))"
            case .none: "\(match.producerNote) not found"
            }
        }
        let score = NoteMatcher.score(matches).formatted(.percent.precision(.fractionLength(0)))
        return "match with the roaster's notes \(score): \(details.joined(separator: ", "))"
    }

    /// How each of the roaster's notes lines up with this cup's notes and description.
    var roasterMatches: [NoteMatch] {
        NoteMatcher.match(
            producerNotes: coffee?.roasterNotes ?? [],
            yourNotes: flavorNotes,
            description: tastingDescription
        )
    }

    var hasSensoryScores: Bool {
        acidity > 0 || sweetness > 0 || mouthfeel > 0 || bitterness > 0
    }
}
