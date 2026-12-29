import Foundation
import SwiftData

/// In-memory data for SwiftUI previews.
enum SampleData {
    static let container: ModelContainer = {
        let config = ModelConfiguration(isStoredInMemoryOnly: true)
        // swiftlint:disable:next force_try
        let container = try! ModelContainer(for: Coffee.self, Tasting.self, configurations: config)
        insertSamples(into: container.mainContext)
        return container
    }()

    static var coffee: Coffee {
        let descriptor = FetchDescriptor<Coffee>(sortBy: [SortDescriptor(\.addedAt)])
        return (try? container.mainContext.fetch(descriptor).first) ?? Coffee(name: "Sample")
    }

    /// Debug builds only: launch with `-seedSampleData` to add the samples to the real store
    /// (handy for checking screens like Insights in the Simulator).
    static func seedIfRequested(into context: ModelContext) {
        #if DEBUG
        guard ProcessInfo.processInfo.arguments.contains("-seedSampleData") else { return }
        insertSamples(into: context)
        #endif
    }

    private static func insertSamples(into context: ModelContext) {
        // Coffee, cups as (days ago, rating, notes).
        let extras: [(Coffee, [(Int, Int, [String])])] = [
            (makeCoffee("Kiamabara AA", "Northside", "Kenya", .washed, ["Blackcurrant", "Grapefruit", "Brown sugar"]), [
                (3, 5, ["Blackcurrant", "Grapefruit", "Black tea"]),
                (5, 5, ["Blackberry", "Lemon", "Brown sugar"]),
            ]),
            (makeCoffee("Finca El Injerto", "Northside", "Guatemala", .washed, ["Milk chocolate", "Orange", "Toffee"]), [
                (8, 3, ["Milk chocolate", "Toffee"]),
            ]),
            (makeCoffee("Halo Beriti", "Local Roastery", "Ethiopia", .washed, ["Jasmine", "Bergamot", "Peach"]), [
                (12, 5, ["Jasmine", "Peach", "Lemon"]),
                (13, 4, ["Bergamot", "Honey", "Peach"]),
            ]),
        ]
        for (index, (coffee, cups)) in extras.enumerated() {
            coffee.printNumber = index + 3
            if index == 2 { coffee.isFinished = true }
            coffee.roastDate = .now.addingTimeInterval(-86_400 * Double(7 + index * 6))
            context.insert(coffee)
            for (daysAgo, rating, notes) in cups {
                let cup = Tasting(date: .now.addingTimeInterval(-86_400 * Double(daysAgo)))
                context.insert(cup)
                cup.coffee = coffee
                cup.rating = rating
                cup.flavorNotes = notes
            }
        }

        insertBasicSamples(into: context)
    }

    /// A hand-written example guide, so previews and the Simulator can show the layout without calling Claude.
    static let sampleGuide = CoffeeGuide(
        overview: "A classic natural-process Ethiopian from Guji: fruit-forward and floral, with a juicy, jam-like sweetness.",
        origin: "Guji in southern Ethiopia is known for heirloom coffees with vivid berry and floral notes.",
        process: "Natural means the cherries dried whole with the fruit on, which typically adds berry, jammy sweetness and a heavier body.",
        variety: "Ethiopian heirloom is a mix of local wild varieties, often floral and tea-like.",
        altitude: "Very high altitude grows slowly ripening, dense beans with bright acidity and complex sweetness.",
        whatToExpect: "Look for blueberry first as it cools, jasmine in the aroma, and a chocolatey finish.",
        recipe: .init(
            doseGrams: 15, waterGrams: 240, waterTempC: 93, grind: "2 (fine end of the dial)",
            brewTimeSeconds: 150, inverted: false,
            technique: "Press gently: a natural this fruity gets muddy if you force it."
        ),
        approach: "A light roast of dense, high-grown beans needs more extraction than usual to reach its sweetness, but the natural process brings fruit that turns boozy if pushed too hard. So: longer and a bit finer, with the temperature held just under hot.",
        reasons: [
            .init(setting: "Ratio", choice: "1:16, slightly longer than usual",
                  why: "More water dilutes the heavy natural body a little and lets the jasmine and blueberry read more clearly."),
            .init(setting: "Temperature", choice: "93 °C, about typical",
                  why: "Light and dense wants heat, but hotter water exaggerates the ferment; 93 °C gets sweetness without a winey edge."),
            .init(setting: "Grind", choice: "Ode 2, a touch finer",
                  why: "Dense light-roast beans give up flavor slowly, so a finer grind helps extract the sugars behind the fruit."),
            .init(setting: "Brew time", choice: "2:30, a bit longer",
                  why: "The extra steep makes up for the light roast's low solubility and builds the chocolate finish."),
        ],
        adjustments: [
            .init(problem: "Sour or thin", fix: "One click finer (1.2), or 95 °C water."),
            .init(problem: "Bitter or dry", fix: "One click coarser (2.1), or press 15 s earlier."),
        ],
        sources: [BrewLibrary.recipes[0], BrewLibrary.principles[2]]
    )

    /// A hand-written example of a next-cup plan, for the same reason.
    static let samplePlan = BrewPlan(
        doseGrams: 15, waterGrams: 225, waterTempC: 93, grindSetting: "2.2", brewTimeSeconds: 135, inverted: false,
        summary: "Same coffee and temperature as last time, with a slightly tighter 1:15 ratio and 15 seconds more to bring out the jammy sweetness you liked.",
        technique: "",
        reasons: [
            .init(setting: "Ratio", choice: "1:15, a little stronger",
                  why: "Less water concentrates the blueberry and honey you noticed."),
            .init(setting: "Brew time", choice: "2:15, 15 s longer",
                  why: "A bit more steeping draws out sweetness from a dense light roast."),
        ],
        sources: [BrewLibrary.recipes[4], BrewLibrary.principles[3]]
    )

    private static func makeCoffee(_ name: String, _ roaster: String, _ origin: String, _ process: ProcessMethod, _ notes: [String]) -> Coffee {
        let coffee = Coffee(name: name, roaster: roaster, origin: origin)
        coffee.process = process
        coffee.roasterNotes = notes
        return coffee
    }

    private static func insertBasicSamples(into context: ModelContext) {
        let ethiopia = Coffee(name: "Guji Hambela", roaster: "Local Roastery", origin: "Ethiopia")
        ethiopia.printNumber = 1
        ethiopia.region = "Guji"
        ethiopia.variety = "Heirloom"
        ethiopia.process = .natural
        ethiopia.roastLevel = .light
        ethiopia.roasterNotes = ["Blueberry", "Jasmine", "Milk chocolate"]
        ethiopia.altitude = "1,950–2,200 masl"
        ethiopia.roastDate = .now.addingTimeInterval(-86_400 * 11)
        ethiopia.setGuide(sampleGuide)
        context.insert(ethiopia)

        let colombia = Coffee(name: "La Esperanza", roaster: "Local Roastery", origin: "Colombia")
        colombia.printNumber = 6
        colombia.region = "Huila"
        colombia.variety = "Caturra"
        colombia.process = .washed
        colombia.roastLevel = .mediumLight
        colombia.roasterNotes = ["Red apple", "Caramel", "Orange"]
        colombia.roastDate = .now.addingTimeInterval(-86_400 * 18)
        colombia.addedAt = .now.addingTimeInterval(-86_400 * 14)
        colombia.isFinished = true
        context.insert(colombia)

        let freshBag = Coffee(name: "Finca El Paraíso", roaster: "Northside", origin: "Colombia")
        freshBag.printNumber = 2
        freshBag.region = "Cauca"
        freshBag.variety = "Pink Bourbon"
        freshBag.process = .honey
        freshBag.roastLevel = .light
        freshBag.roasterNotes = ["Peach", "Jasmine", "Honey"]
        freshBag.roastDate = .now.addingTimeInterval(-86_400 * 6)
        context.insert(freshBag)

        let cup1 = Tasting(date: .now.addingTimeInterval(-86_400))
        context.insert(cup1)
        cup1.coffee = ethiopia
        cup1.rating = 4
        cup1.flavorNotes = ["Blueberry", "Black tea", "Honey"]
        cup1.acidity = 4
        cup1.sweetness = 4
        cup1.mouthfeel = 3
        cup1.bitterness = 2
        cup1.comments = "Really jammy once it cooled down."
        cup1.wouldBuyAgain = true
        ethiopia.setBrewPlan(samplePlan)

        let cup2 = Tasting(date: .now.addingTimeInterval(-86_400 * 10))
        context.insert(cup2)
        cup2.coffee = colombia
        cup2.rating = 3
        cup2.flavorNotes = ["Caramel", "Almond"]
        cup2.comments = "Solid, a bit flat. Try finer grind."
    }
}
