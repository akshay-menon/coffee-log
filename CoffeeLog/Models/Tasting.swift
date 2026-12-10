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

    /// The cup's recipe and verdict on one line, as Claude is told it.
    var recipeDescription: String {
        var parts: [String] = [date.formatted(date: .abbreviated, time: .omitted)]
        parts.append(rating > 0 ? "rated \(rating)/5" : "not rated")
        parts.append("\(doseGrams.formatted())g coffee, \(waterGrams.formatted())g water, \(waterTempC.formatted())°C")
        parts.append("\(brewSeconds)s\(inverted ? ", inverted" : "")")
        if !grindSetting.isEmpty { parts.append("grind \(grindSetting)") }
        if !flavorNotes.isEmpty { parts.append("tasted: \(flavorNotes.joined(separator: ", "))") }
        if !comments.isEmpty { parts.append("comments: \(comments)") }
        return "- " + parts.joined(separator: "; ")
    }

    /// How each of the roaster's notes lines up with this cup's notes and description.
    var roasterMatches: [NoteMatch] {
        NoteMatcher.match(
            producerNotes: coffee?.roasterNotes ?? [],
            yourNotes: flavorNotes,
            description: tastingDescription
        )
    }

    /// Whether one of your notes matched a roaster's note exactly, closely, or not at all.
    func matchLevel(forYourNote note: String) -> NoteMatchLevel {
        let matches = roasterMatches.filter { $0.yourNote == note }
        if matches.contains(where: { $0.level == .exact }) { return .exact }
        if matches.contains(where: { $0.level == .close }) { return .close }
        return .none
    }

    var hasRoasterMatches: Bool { roasterMatches.contains { $0.level != .none } }

    var hasSensoryScores: Bool {
        acidity > 0 || sweetness > 0 || mouthfeel > 0 || bitterness > 0
    }
}
