import Foundation
import SwiftData

/// One bag of coffee.
@Model
final class Coffee {
    var name: String = ""
    var roaster: String = ""
    var origin: String = ""
    var region: String = ""
    var producer: String = ""
    var variety: String = ""
    var altitude: String = ""
    var processRaw: String = ProcessMethod.washed.rawValue
    var roastLevelRaw: String = RoastLevel.light.rawValue
    var roasterNotes: [String] = []
    var roastDate: Date?
    var addedAt: Date = Date.now
    var isFinished: Bool = false
    /// One-based index into the bundled prints. Optional for existing stores.
    var printNumber: Int?
    @Attribute(.externalStorage) var photoData: Data?

    /// Cited observations from the bag-only search, independent of recipe and tasting changes.
    var researchData: Data?
    var guideData: Data?
    var guideGeneratedAt: Date?
    var guideSource: String = ""

    /// Claude's recipe for the next cup (JSON-encoded `BrewPlan`), and the cup history it was planned from.
    var brewPlanData: Data?
    var brewPlanBasis: String = ""

    @Relationship(deleteRule: .cascade, inverse: \Tasting.coffee)
    var tastings: [Tasting]? = []

    init(name: String = "", roaster: String = "", origin: String = "") {
        self.name = name
        self.roaster = roaster
        self.origin = origin
    }

    /// Assign legacy bags once. Keep existing assignments independent of sort order.
    static func assignMissingPrints(in context: ModelContext) {
        let unassigned = FetchDescriptor<Coffee>(predicate: #Predicate { $0.printNumber == nil })
        guard let count = try? context.fetchCount(unassigned), count > 0,
              let bags = try? context.fetch(FetchDescriptor<Coffee>()) else { return }
        var number = bags.compactMap(\.printNumber).max() ?? 0
        let current = bags.filter { !$0.isFinished && $0.lastCupDate != nil }
            .max { ($0.lastCupDate ?? .distantPast) < ($1.lastCupDate ?? .distantPast) }
        let ordered = bags.filter { $0.printNumber == nil }.sorted {
            if $0 === current || $1 === current { return $0 === current && $1 !== current }
            return ($0.lastCupDate ?? $0.addedAt) > ($1.lastCupDate ?? $1.addedAt)
        }
        for bag in ordered {
            number += 1
            bag.printNumber = number
        }
        try? context.save()
    }

    var process: ProcessMethod {
        get { ProcessMethod(rawValue: processRaw) ?? .other }
        set { processRaw = newValue.rawValue }
    }

    var roastLevel: RoastLevel {
        get { RoastLevel(rawValue: roastLevelRaw) ?? .medium }
        set { roastLevelRaw = newValue.rawValue }
    }

    var displayName: String { name.isEmpty ? "Untitled coffee" : name }

    var sortedTastings: [Tasting] {
        // SwiftData relationship and attribute reads are much costlier than Date comparisons.
        (tastings ?? []).map { ($0.date, $0) }.sorted { $0.0 > $1.0 }.map(\.1)
    }

    var latestTasting: Tasting? {
        (tastings ?? []).lazy.map { ($0.date, $0) }.max { $0.0 < $1.0 }?.1
    }

    var guide: CoffeeGuide? {
        guard let guideData else { return nil }
        return try? JSONDecoder().decode(CoffeeGuide.self, from: guideData)
            .validated(for: BrewingGear.grinder, cached: true)
    }

    func setGuide(_ guide: CoffeeGuide) {
        guideData = try? JSONEncoder().encode(guide)
        guideGeneratedAt = .now
        guideSource = guideSourceDescription
    }

    /// Cache validity depends on the raw inputs, not on formatting all prior cups for Claude.
    private static let basisVersion = "brew-v2\n"

    var currentBrewPlan: BrewPlan? {
        guard let brewPlanData else { return nil }
        if brewPlanBasis.hasPrefix(Self.basisVersion) {
            guard brewPlanBasis == brewPlanSourceDescription else { return nil }
        } else {
            // Verify older plans exactly as before. Upgrade after presentation, outside view updates.
            let legacy = ([guideSourceDescription, BrewingGear.grinder] + sortedTastings.map(\.recipeDescription))
                .joined(separator: "\n")
            guard brewPlanBasis == legacy else { return nil }
        }
        return try? JSONDecoder().decode(BrewPlan.self, from: brewPlanData)
            .validated(for: BrewingGear.grinder)
    }

    func upgradeVerifiedPlanBasis() {
        if !brewPlanBasis.hasPrefix(Self.basisVersion) {
            brewPlanBasis = brewPlanSourceDescription
        }
    }

    func setBrewPlan(_ plan: BrewPlan, verifiedBasis: String? = nil) {
        brewPlanData = try? JSONEncoder().encode(plan)
        brewPlanBasis = verifiedBasis ?? brewPlanSourceDescription
    }

    var brewPlanSourceDescription: String {
        // Use ordered arrays for stable encoding, including arbitrary punctuation in user notes.
        let rows = sortedTastings.map { $0.planInputs }
        let encoded = try? JSONEncoder().encode([[guideSourceDescription, BrewingGear.grinder]] + rows)
        return Self.basisVersion + String(decoding: encoded ?? Data(), as: UTF8.self)
    }

    /// The bag's details as text: what the guide is written from.
    var guideSourceDescription: String { detailsDescription(includingRoasterNotes: true) }

    /// The bag's details as "Label: value" lines. The tasting coach leaves the roaster's notes out,
    /// so it coaches blind.
    func detailsDescription(includingRoasterNotes: Bool) -> String {
        var lines: [String] = []
        func add(_ label: String, _ value: String) {
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { lines.append("\(label): \(trimmed)") }
        }
        add("Name", name)
        add("Roaster", roaster)
        add("Country", origin)
        add("Region", region)
        add("Producer", producer)
        add("Variety", variety)
        add("Altitude", altitude)
        add("Process", process.label)
        add("Roast level", roastLevel.label)
        if let roastDate { add("Roasted on", roastDate.formatted(date: .long, time: .omitted)) }
        if includingRoasterNotes {
            add("Roaster's tasting notes", roasterNotes.joined(separator: ", "))
        }
        return lines.joined(separator: "\n")
    }

    /// True when the bag's details changed after the guide was written.
    var guideIsOutdated: Bool {
        guideData != nil && guideSource != guideSourceDescription
    }

    var averageRating: Double? {
        let ratings = (tastings ?? []).map(\.rating).filter { $0 > 0 }
        guard !ratings.isEmpty else { return nil }
        return Double(ratings.reduce(0, +)) / Double(ratings.count)
    }

    /// When the latest cup of this coffee was, or nil before the first one.
    var lastCupDate: Date? { (tastings ?? []).map(\.date).max() }

    var roasterAndOrigin: String {
        [roaster, origin].filter { !$0.isEmpty }.joined(separator: " · ")
    }
}
