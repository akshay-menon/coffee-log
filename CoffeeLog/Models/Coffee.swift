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
    var processRaw: String = ProcessMethod.washed.rawValue
    var roastLevelRaw: String = RoastLevel.light.rawValue
    var roasterNotes: [String] = []
    var roastDate: Date?
    var addedAt: Date = Date.now
    @Attribute(.externalStorage) var photoData: Data?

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

    var averageRating: Double? {
        let ratings = (tastings ?? []).map(\.rating).filter { $0 > 0 }
        guard !ratings.isEmpty else { return nil }
        return Double(ratings.reduce(0, +)) / Double(ratings.count)
    }
}
