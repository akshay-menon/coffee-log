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
    @Attribute(.externalStorage) var photoData: Data?

    /// Claude-written guide (JSON-encoded `CoffeeGuide`), and the bag details it was written from.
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
        (tastings ?? []).sorted { $0.date > $1.date }
    }

    var guide: CoffeeGuide? {
        guard let guideData else { return nil }
        return try? JSONDecoder().decode(CoffeeGuide.self, from: guideData)
    }

    func setGuide(_ guide: CoffeeGuide) {
        guideData = try? JSONEncoder().encode(guide)
        guideGeneratedAt = .now
        guideSource = guideSourceDescription
    }

    /// The saved next-cup plan, if it was made from the current bag details and cups.
    var currentBrewPlan: BrewPlan? {
        guard let brewPlanData, brewPlanBasis == brewPlanSourceDescription else { return nil }
        return try? JSONDecoder().decode(BrewPlan.self, from: brewPlanData)
    }

    func setBrewPlan(_ plan: BrewPlan) {
        brewPlanData = try? JSONEncoder().encode(plan)
        brewPlanBasis = brewPlanSourceDescription
    }

    /// What a next-cup plan depends on: the bag, the grinder and every cup's recipe and verdict.
    var brewPlanSourceDescription: String {
        ([guideSourceDescription, BrewingGear.grinder] + sortedTastings.map(\.recipeDescription))
            .joined(separator: "\n")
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

    /// Days elapsed since `roastDate`, or nil if no roast date is set (or it's in the future).
    var daysSinceRoast: Int? {
        guard let roastDate else { return nil }
        let cal = Calendar.current
        let days = cal.dateComponents([.day], from: cal.startOfDay(for: roastDate), to: cal.startOfDay(for: .now)).day
        guard let days, days >= 0 else { return nil }
        return days
    }

    var freshnessLabel: String? {
        guard let days = daysSinceRoast else { return nil }
        switch days {
        case 0: return "Roasted today"
        case 1: return "1 day off roast"
        default: return "\(days) days off roast"
        }
    }
}
