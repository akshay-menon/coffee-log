import Foundation
import SwiftUI

/// Patterns across everything logged: what you rate highly, where it's from, and which flavors
/// show up in your cups. Built from the coffees (and their cups) on each render; it's cheap at
/// personal-log scale.
struct TasteInsights {
    struct RatedGroup: Identifiable {
        let name: String
        let cups: Int
        let averageRating: Double
        var id: String { name }
    }

    struct FamilyStat: Identifiable {
        let name: String
        let color: Color
        let cups: Int
        let averageRating: Double?
        var id: String { name }
    }

    struct NoteCount: Identifiable {
        let note: String
        let count: Int
        var id: String { note }
    }

    let coffeeCount: Int
    let cupCount: Int
    let averageRating: Double?
    /// Highest-rated coffees first.
    let topCoffees: [Coffee]
    /// Origins with at least one rated cup, best-rated first.
    let origins: [RatedGroup]
    /// Flavor families found in your cups, most frequent first.
    let families: [FamilyStat]
    /// Notes that show up in cups you rated 4★ or more, most frequent first.
    let favoriteNotes: [NoteCount]

    init(coffees: [Coffee], families vocabulary: [FlavorCategory] = FlavorWheel.categories) {
        let tastings = coffees.flatMap { $0.tastings ?? [] }
        coffeeCount = coffees.count
        cupCount = tastings.count
        averageRating = Self.average(tastings.map(\.rating))

        topCoffees = coffees
            .filter { $0.averageRating != nil }
            .sorted { ($0.averageRating ?? 0) > ($1.averageRating ?? 0) }
            .prefix(5)
            .map { $0 }

        // Origins: average rating of every rated cup from that country.
        let byOrigin = Dictionary(grouping: tastings) { tasting in
            tasting.coffee?.origin.trimmingCharacters(in: .whitespaces) ?? ""
        }
        origins = byOrigin
            .compactMap { origin, cups -> RatedGroup? in
                guard !origin.isEmpty, let rating = Self.average(cups.map(\.rating)) else { return nil }
                return RatedGroup(name: origin, cups: cups.count, averageRating: rating)
            }
            .sorted { ($0.averageRating, $0.cups) > ($1.averageRating, $1.cups) }

        // Flavor families: in how many cups each family appears, and how you rated those cups.
        var familyCups: [String: [Tasting]] = [:]
        for tasting in tastings {
            let found = Set(tasting.flavorNotes.compactMap { NoteMatcher.family(of: $0, in: vocabulary)?.name })
            for name in found { familyCups[name, default: []].append(tasting) }
        }
        families = vocabulary
            .compactMap { family -> FamilyStat? in
                guard let cups = familyCups[family.name], !cups.isEmpty else { return nil }
                return FamilyStat(
                    name: family.name,
                    color: family.color,
                    cups: cups.count,
                    averageRating: Self.average(cups.map(\.rating))
                )
            }
            .sorted { $0.cups > $1.cups }

        // Notes in your favorite cups.
        var counts: [String: Int] = [:]
        for tasting in tastings where tasting.rating >= 4 {
            for note in Set(tasting.flavorNotes) { counts[note, default: 0] += 1 }
        }
        favoriteNotes = counts
            .map { NoteCount(note: $0.key, count: $0.value) }
            .sorted { ($0.count, $1.note) > ($1.count, $0.note) }
            .prefix(10)
            .map { $0 }
    }

    /// Average of the ratings that were actually given (0 means unrated).
    private static func average(_ ratings: [Int]) -> Double? {
        let rated = ratings.filter { $0 > 0 }
        guard !rated.isEmpty else { return nil }
        return Double(rated.reduce(0, +)) / Double(rated.count)
    }
}
