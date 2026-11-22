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

    private static func insertSamples(into context: ModelContext) {
        let ethiopia = Coffee(name: "Guji Hambela", roaster: "Local Roastery", origin: "Ethiopia")
        ethiopia.region = "Guji"
        ethiopia.variety = "Heirloom"
        ethiopia.process = .natural
        ethiopia.roastLevel = .light
        ethiopia.roasterNotes = ["Blueberry", "Jasmine", "Milk chocolate"]
        context.insert(ethiopia)

        let colombia = Coffee(name: "La Esperanza", roaster: "Local Roastery", origin: "Colombia")
        colombia.region = "Huila"
        colombia.variety = "Caturra"
        colombia.process = .washed
        colombia.roastLevel = .mediumLight
        colombia.roasterNotes = ["Red apple", "Caramel", "Orange"]
        colombia.addedAt = .now.addingTimeInterval(-86_400 * 14)
        context.insert(colombia)

        let cup1 = Tasting(date: .now.addingTimeInterval(-86_400))
        context.insert(cup1)
        cup1.coffee = ethiopia
        cup1.rating = 4
        cup1.flavorNotes = ["Blueberry", "Black tea", "Honey"]
        cup1.comments = "Really jammy once it cooled down."
        cup1.wouldBuyAgain = true

        let cup2 = Tasting(date: .now.addingTimeInterval(-86_400 * 10))
        context.insert(cup2)
        cup2.coffee = colombia
        cup2.rating = 3
        cup2.flavorNotes = ["Caramel", "Almond"]
        cup2.comments = "Solid, a bit flat. Try finer grind."
    }
}
