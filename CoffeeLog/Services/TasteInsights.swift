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

    struct FamilyAccuracy: Identifiable {
        let name: String
        let color: Color
        let hits: Int
        let total: Int
        var id: String { name }
        var rate: Double { total > 0 ? Double(hits) / Double(total) : 0 }
    }

    struct PalateProgress {
        let evaluatedCups: Int
        let totalProducerNotes: Int
        let exactHits: Int
        let closeHits: Int
        let strongFamilies: [FamilyAccuracy]
        let missedNotes: [NoteCount]

        var hitCount: Int { exactHits + closeHits }
        var matchRate: Double {
            totalProducerNotes > 0 ? Double(hitCount) / Double(totalProducerNotes) : 0
        }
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
    /// How accurately you're spotting producer notes across cups.
    let palateProgress: PalateProgress?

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

        // Palate progress: how often you spot producer notes (exact or same family).
        var evaluatedCups = 0
        var totalProducerNotes = 0
        var exactHits = 0
        var closeHits = 0
        var familyStats: [String: (hits: Int, total: Int)] = [:]
        var missedCounts: [String: Int] = [:]

        for tasting in tastings {
            guard let producerNotes = tasting.coffee?.roasterNotes, !producerNotes.isEmpty else { continue }
            guard !tasting.flavorNotes.isEmpty || !tasting.tastingDescription.isEmpty else { continue }
            evaluatedCups += 1
            let matches = NoteMatcher.match(
                producerNotes: producerNotes,
                yourNotes: tasting.flavorNotes,
                description: tasting.tastingDescription,
                families: vocabulary
            )
            for match in matches {
                totalProducerNotes += 1
                let isHit = match.level != .none
                if match.level == .exact { exactHits += 1 }
                if match.level == .close { closeHits += 1 }
                if let family = NoteMatcher.family(of: match.producerNote, in: vocabulary) {
                    var current = familyStats[family.name] ?? (0, 0)
                    current.total += 1
                    if isHit { current.hits += 1 }
                    familyStats[family.name] = current
                }
                if !isHit {
                    missedCounts[match.producerNote, default: 0] += 1
                }
            }
        }

        if evaluatedCups > 0, totalProducerNotes > 0 {
            let strong = vocabulary.compactMap { family -> FamilyAccuracy? in
                guard let stat = familyStats[family.name], stat.hits > 0 else { return nil }
                return FamilyAccuracy(name: family.name, color: family.color, hits: stat.hits, total: stat.total)
            }
            .sorted { ($0.rate, $0.hits) > ($1.rate, $1.hits) }
            .prefix(4)
            .map { $0 }

            let missed = missedCounts
                .map { NoteCount(note: $0.key, count: $0.value) }
                .sorted { ($0.count, $1.note) > ($1.count, $0.note) }
                .prefix(6)
                .map { $0 }

            palateProgress = PalateProgress(
                evaluatedCups: evaluatedCups,
                totalProducerNotes: totalProducerNotes,
                exactHits: exactHits,
                closeHits: closeHits,
                strongFamilies: strong,
                missedNotes: missed
            )
        } else {
            palateProgress = nil
        }
    }

    /// Average of the ratings that were actually given (0 means unrated).
    private static func average(_ ratings: [Int]) -> Double? {
        let rated = ratings.filter { $0 > 0 }
        guard !rated.isEmpty else { return nil }
        return Double(rated.reduce(0, +)) / Double(rated.count)
    }
}
