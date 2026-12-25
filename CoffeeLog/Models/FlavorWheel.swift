import SwiftUI

nonisolated struct FlavorCategory: Identifiable {
    let name: String
    let color: Color
    /// The family's notes, with near neighbors grouped together (Lemon and Lime). Notes in the same group
    /// count as a close match, and the rest of the family as an approximate one.
    let groups: [[String]]
    /// Everyday words for the whole family ("berry", "citrusy"). Used to recognize close matches
    /// when someone describes a flavor loosely instead of naming a specific note.
    var keywords: [String] = []
    /// Light fills (yellow, mint) need dark text when the chip is selected.
    var usesDarkText = false

    var id: String { name }
    var notes: [String] { groups.flatMap { $0 } }
}

/// Common coffee tasting descriptors, grouped the way flavor wheels usually group them.
nonisolated enum FlavorWheel {
    static let categories: [FlavorCategory] = [
        FlavorCategory(name: "Berry", color: .purple, groups: [
            ["Blackberry", "Blueberry", "Blackcurrant"],
            ["Raspberry", "Strawberry", "Cranberry"],
        ], keywords: ["berry", "berries", "berry-like", "berryish", "red fruit", "dark fruit", "red berries", "dark berries", "jammy"]),
        FlavorCategory(name: "Citrus", color: .yellow, groups: [
            ["Lemon", "Lime"],
            ["Orange", "Mandarin"],
            ["Grapefruit"],
            ["Bergamot"],
        ], keywords: ["citrus", "citrusy", "citric", "zesty", "zest", "lemony", "orangey"], usesDarkText: true),
        FlavorCategory(name: "Stone & tropical fruit", color: .orange, groups: [
            ["Peach", "Apricot"],
            ["Cherry", "Plum"],
            ["Mango", "Papaya"],
            ["Pineapple", "Passion fruit"],
            ["Coconut"],
            ["Pomegranate"],
        ], keywords: ["stone fruit", "stone fruits", "tropical", "tropical fruit"]),
        FlavorCategory(name: "Orchard & dried fruit", color: .red, groups: [
            ["Red apple", "Green apple", "Pear"],
            ["Grape"],
            ["Raisin", "Fig", "Date", "Prune"],
        ], keywords: ["dried fruit", "orchard fruit", "apple", "apples", "malic"]),
        FlavorCategory(name: "Floral & tea", color: .pink, groups: [
            ["Jasmine", "Rose", "Lavender"],
            ["Hibiscus", "Chamomile"],
            ["Black tea", "Earl Grey", "Green tea"],
        ], keywords: ["floral", "florals", "flowery", "flower", "flowers", "tea", "tea-like", "tealike", "perfumed",
                       "blossom", "orange blossom", "honeysuckle", "elderflower"]),
        FlavorCategory(name: "Sweet", color: .brown, groups: [
            ["Brown sugar", "Molasses"],
            ["Caramel", "Toffee"],
            ["Honey", "Maple syrup"],
            ["Vanilla"],
            ["Marzipan"],
        ], keywords: ["sugary", "caramelly", "caramelized", "caramelised", "syrupy", "candied", "candy", "sugar"]),
        FlavorCategory(name: "Chocolate & nut", color: .indigo, groups: [
            ["Milk chocolate", "Dark chocolate", "Cocoa"],
            ["Almond", "Hazelnut", "Peanut", "Walnut", "Pecan"],
        ], keywords: ["chocolate", "chocolatey", "chocolaty", "cacao", "nutty", "nut", "nuts"]),
        FlavorCategory(name: "Spice", color: .teal, groups: [
            ["Cinnamon", "Clove", "Nutmeg"],
            ["Cardamom", "Anise"],
            ["Black pepper"],
        ], keywords: ["spice", "spicy", "spiced", "warm spice", "baking spice"]),
        FlavorCategory(name: "Roasted & cereal", color: .gray, groups: [
            ["Toast", "Malt", "Biscuit", "Graham cracker"],
            ["Tobacco", "Smoky"],
        ], keywords: ["roasty", "toasty", "cereal", "grain", "grainy", "bready", "smoke"]),
        FlavorCategory(name: "Fermented & winey", color: .mint, groups: [
            ["Winey"],
            ["Rum", "Whiskey"],
            ["Fermented", "Overripe fruit", "Kombucha"],
        ], keywords: ["boozy", "funky", "wine", "wine-like", "ferment", "alcoholic", "liqueur"], usesDarkText: true),
        FlavorCategory(name: "Green & savory", color: .green, groups: [
            ["Herbal", "Grassy"],
            ["Cucumber", "Tomato"],
            ["Olive oil"],
            ["Earthy"],
        ], keywords: ["herby", "herbs", "vegetal", "green", "savory", "savoury", "earth"]),
    ]

    static func category(for note: String) -> FlavorCategory? {
        categories.first { category in
            category.notes.contains { $0.caseInsensitiveCompare(note) == .orderedSame }
        }
    }

    /// The wheel's spelling of a note if it's on the wheel ("BROWN SUGAR" → "Brown sugar"),
    /// otherwise the note with its first letter capitalized.
    static func canonical(_ note: String) -> String {
        let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
        for category in categories {
            if let match = category.notes.first(where: { $0.caseInsensitiveCompare(trimmed) == .orderedSame }) {
                return match
            }
        }
        return trimmed.prefix(1).uppercased() + trimmed.dropFirst()
    }

    /// Broader or custom notes ("Berry", "Red berries") take their family's color; anything else is neutral.
    static func color(for note: String) -> Color {
        (category(for: note) ?? NoteMatcher.family(of: note))?.color ?? .secondary
    }
}
