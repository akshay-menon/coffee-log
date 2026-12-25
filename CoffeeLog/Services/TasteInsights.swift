import Foundation
import SwiftUI
import SwiftData

/// Only immutable inputs cross the actor boundary. Never read SwiftData objects on a worker.
nonisolated struct TasteInsights: Sendable {
    struct Bag: Equatable, Sendable {
        let id: PersistentIdentifier
        let origin: String
        let roasterNotes: [String]
        let cups: [Cup]

        @MainActor init(_ coffee: Coffee) {
            id = coffee.persistentModelID
            origin = coffee.origin.trimmingCharacters(in: .whitespaces)
            roasterNotes = coffee.roasterNotes
            cups = (coffee.tastings ?? []).map {
                Cup(date: $0.date, rating: $0.rating, flavorNotes: $0.flavorNotes,
                    tastingDescription: $0.tastingDescription)
            }
        }
    }

    struct Cup: Equatable, Sendable {
        let date: Date
        let rating: Int
        let flavorNotes: [String]
        let tastingDescription: String
    }

    let bags: [Bag]

    @concurrent static func calculate(_ bags: [Bag]) async -> TasteInsights {
        TasteInsights(bags: bags)
    }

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

    /// One day's cups with notes to compare.
    struct PalateDay: Identifiable {
        let date: Date
        /// Producer notes spotted that day, exactly or in the same family.
        let hits: Int
        let total: Int
        /// The rate over the last `trendWindow` cups as of the end of that day; nil until there are enough cups.
        let recentRate: Double?
        var id: Date { date }
        var rate: Double { total > 0 ? Double(hits) / Double(total) : 0 }
    }

    /// How many cups the trend line pools.
    static let trendWindow = 5

    struct PalateProgress {
        let evaluatedCups: Int
        let totalProducerNotes: Int
        let exactHits: Int
        let closeHits: Int
        let approximateHits: Int
        let strongFamilies: [FamilyAccuracy]
        let missedNotes: [NoteCount]
        /// Oldest day first.
        let trend: [PalateDay]

        var hitCount: Int { exactHits + closeHits + approximateHits }
        var matchRate: Double {
            totalProducerNotes > 0 ? Double(hitCount) / Double(totalProducerNotes) : 0
        }
    }

    let coffeeCount: Int
    let cupCount: Int
    let averageRating: Double?
    /// Highest-rated coffees first.
    let topCoffees: [PersistentIdentifier]
    /// Origins with at least one rated cup, best-rated first.
    let origins: [RatedGroup]
    /// Flavor families found in your cups, most frequent first.
    let families: [FamilyStat]
    /// Notes that show up in cups you rated 4★ or more, most frequent first.
    let favoriteNotes: [NoteCount]
    /// How accurately you're spotting producer notes across cups.
    let palateProgress: PalateProgress?

    init(bags: [Bag], families: [FlavorCategory]? = nil) {
        self.bags = bags
        let vocabulary = families ?? FlavorWheel.categories
        let tastings = bags.flatMap(\.cups)
        coffeeCount = bags.count
        cupCount = tastings.count
        averageRating = Self.average(tastings.map(\.rating))

        topCoffees = bags
            .compactMap { bag in Self.average(bag.cups.map(\.rating)).map { (bag.id, $0) } }
            .sorted { $0.1 > $1.1 }
            .prefix(5)
            .map { $0.0 }

        // Origins: average rating of every rated cup from that country.
        var byOrigin: [String: [Cup]] = [:]
        for bag in bags {
            byOrigin[bag.origin, default: []].append(contentsOf: bag.cups)
        }
        origins = byOrigin
            .compactMap { origin, cups -> RatedGroup? in
                guard !origin.isEmpty, let rating = Self.average(cups.map(\.rating)) else { return nil }
                return RatedGroup(name: origin, cups: cups.count, averageRating: rating)
            }
            .sorted { ($0.averageRating, $0.cups) > ($1.averageRating, $1.cups) }

        // Flavor families: in how many cups each family appears, and how you rated those cups.
        var familyCups: [String: [Cup]] = [:]
        for tasting in tastings {
            let found = Set(tasting.flavorNotes.compactMap { NoteMatcher.family(of: $0, in: families)?.name })
            for name in found { familyCups[name, default: []].append(tasting) }
        }
        self.families = vocabulary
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
        var approximateHits = 0
        var familyStats: [String: (hits: Int, total: Int)] = [:]
        var missedCounts: [String: Int] = [:]
        var cupScores: [CupScore] = []

        for bag in bags where !bag.roasterNotes.isEmpty {
            for tasting in bag.cups {
                guard !tasting.flavorNotes.isEmpty || !tasting.tastingDescription.isEmpty else { continue }
                evaluatedCups += 1
                let matches = NoteMatcher.match(
                    producerNotes: bag.roasterNotes,
                    yourNotes: tasting.flavorNotes,
                    description: tasting.tastingDescription,
                    families: families
                )
                cupScores.append(CupScore(
                    date: tasting.date, hits: matches.filter { $0.level != .none }.count, total: matches.count
                ))
                for match in matches {
                    totalProducerNotes += 1
                    let isHit = match.level != .none
                    if match.level == .exact { exactHits += 1 }
                    if match.level == .close { closeHits += 1 }
                    if match.level == .approximate { approximateHits += 1 }
                    if let family = NoteMatcher.family(of: match.producerNote, in: families) {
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
                approximateHits: approximateHits,
                strongFamilies: strong,
                missedNotes: missed,
                trend: Self.trend(of: cupScores)
            )
        } else {
            palateProgress = nil
        }
    }

    private struct CupScore {
        let date: Date
        let hits: Int
        let total: Int
    }

    private static func trend(of scores: [CupScore]) -> [PalateDay] {
        let sorted = scores.filter { $0.total > 0 }.sorted { $0.date < $1.date }
        let calendar = Calendar.current
        let byDay = Dictionary(grouping: sorted.indices) { calendar.startOfDay(for: sorted[$0].date) }
        return byDay.sorted { $0.key < $1.key }.map { day, indices in
            let cupsSoFar = (indices.max() ?? 0) + 1
            var recentRate: Double?
            if cupsSoFar >= trendWindow {
                let recent = sorted[(cupsSoFar - trendWindow)..<cupsSoFar]
                recentRate = Double(recent.map(\.hits).reduce(0, +)) / Double(recent.map(\.total).reduce(0, +))
            }
            return PalateDay(
                date: day,
                hits: indices.map { sorted[$0].hits }.reduce(0, +),
                total: indices.map { sorted[$0].total }.reduce(0, +),
                recentRate: recentRate
            )
        }
    }

    /// Average of the ratings that were actually given (0 means unrated).
    private static func average(_ ratings: [Int]) -> Double? {
        let rated = ratings.filter { $0 > 0 }
        guard !rated.isEmpty else { return nil }
        return Double(rated.reduce(0, +)) / Double(rated.count)
    }
}
