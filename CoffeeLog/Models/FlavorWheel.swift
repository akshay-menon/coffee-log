import SwiftUI

struct FlavorCategory: Identifiable {
    let name: String
    let color: Color
    let notes: [String]
    /// Light fills (yellow, mint) need dark text when the chip is selected.
    var usesDarkText = false

    var id: String { name }
}

/// Common coffee tasting descriptors, grouped the way flavor wheels usually group them.
enum FlavorWheel {
    static let categories: [FlavorCategory] = [
        FlavorCategory(name: "Berry", color: .purple, notes: [
            "Blackberry", "Blueberry", "Raspberry", "Strawberry", "Blackcurrant", "Cranberry",
        ]),
        FlavorCategory(name: "Citrus", color: .yellow, notes: [
            "Lemon", "Lime", "Orange", "Grapefruit", "Mandarin", "Bergamot",
        ], usesDarkText: true),
        FlavorCategory(name: "Stone & tropical fruit", color: .orange, notes: [
            "Peach", "Apricot", "Cherry", "Plum", "Mango", "Pineapple", "Passion fruit", "Papaya",
        ]),
        FlavorCategory(name: "Orchard & dried fruit", color: .red, notes: [
            "Red apple", "Green apple", "Pear", "Grape", "Raisin", "Fig", "Date", "Prune",
        ]),
        FlavorCategory(name: "Floral & tea", color: .pink, notes: [
            "Jasmine", "Rose", "Hibiscus", "Chamomile", "Lavender", "Black tea", "Earl Grey", "Green tea",
        ]),
        FlavorCategory(name: "Sweet", color: .brown, notes: [
            "Brown sugar", "Caramel", "Honey", "Maple syrup", "Molasses", "Vanilla", "Toffee", "Marzipan",
        ]),
        FlavorCategory(name: "Chocolate & nut", color: .indigo, notes: [
            "Milk chocolate", "Dark chocolate", "Cocoa", "Almond", "Hazelnut", "Peanut", "Walnut", "Pecan",
        ]),
        FlavorCategory(name: "Spice", color: .teal, notes: [
            "Cinnamon", "Clove", "Nutmeg", "Cardamom", "Black pepper", "Anise",
        ]),
        FlavorCategory(name: "Roasted & cereal", color: .gray, notes: [
            "Toast", "Malt", "Biscuit", "Graham cracker", "Tobacco", "Smoky",
        ]),
        FlavorCategory(name: "Fermented & winey", color: .mint, notes: [
            "Winey", "Rum", "Whiskey", "Fermented", "Overripe fruit", "Kombucha",
        ], usesDarkText: true),
        FlavorCategory(name: "Green & savory", color: .green, notes: [
            "Herbal", "Grassy", "Cucumber", "Tomato", "Olive oil", "Earthy",
        ]),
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

    /// Custom notes that aren't on the wheel get a neutral color.
    static func color(for note: String) -> Color {
        category(for: note)?.color ?? .secondary
    }
}
