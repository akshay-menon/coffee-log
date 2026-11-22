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

    // Sensory scores, 1–5.
    var acidity: Int = 3
    var sweetness: Int = 3
    var mouthfeel: Int = 3
    var bitterness: Int = 3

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

    /// True when the note also appears in the roaster's notes for this coffee.
    func matchesRoaster(_ note: String) -> Bool {
        guard let roasterNotes = coffee?.roasterNotes else { return false }
        return roasterNotes.contains { $0.caseInsensitiveCompare(note) == .orderedSame }
    }

    var matchedNotes: [String] { flavorNotes.filter(matchesRoaster) }
}
