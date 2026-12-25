import Foundation

/// One segment of a tasting wheel, with the more specific segments outside it.
nonisolated struct WheelSegment {
    let name: String
    var children: [WheelSegment] = []

    init(_ name: String, _ children: [WheelSegment] = []) {
        self.name = name
        self.children = children
    }

    /// A segment whose outer ring is just names.
    init(_ name: String, notes: [String]) {
        self.init(name, notes.map { WheelSegment($0) })
    }
}

/// The structure of the Coffee Taster's Flavor Wheel (Specialty Coffee Association and World Coffee
/// Research, 2016): nine categories at the center, narrowing outward to specific notes.
/// Guided tasting follows it. `FlavorWheel` stays the app's own list for picking, coloring and matching notes.
nonisolated enum CoffeeTastersWheel {
    static let categories: [WheelSegment] = [
        WheelSegment("Fruity", [
            WheelSegment("Berry", notes: ["Blackberry", "Raspberry", "Blueberry", "Strawberry"]),
            WheelSegment("Dried fruit", notes: ["Raisin", "Prune"]),
            WheelSegment("Other fruit", notes: [
                "Coconut", "Cherry", "Pomegranate", "Pineapple", "Grape", "Apple", "Peach", "Pear",
            ]),
            WheelSegment("Citrus fruit", notes: ["Grapefruit", "Orange", "Lemon", "Lime"]),
        ]),
        WheelSegment("Floral", [
            WheelSegment("Black tea"),
            WheelSegment("Flowers", notes: ["Chamomile", "Rose", "Jasmine"]),
        ]),
        WheelSegment("Sweet", [
            WheelSegment("Brown sugar", notes: ["Molasses", "Maple syrup", "Caramelized", "Honey"]),
            WheelSegment("Vanilla"),
            WheelSegment("Overall sweet"),
            WheelSegment("Sweet aromatics"),
        ]),
        WheelSegment("Nutty/cocoa", [
            WheelSegment("Nutty", notes: ["Peanut", "Hazelnut", "Almond"]),
            WheelSegment("Cocoa", notes: ["Chocolate", "Dark chocolate"]),
        ]),
        WheelSegment("Spices", [
            WheelSegment("Pungent"),
            WheelSegment("Pepper"),
            WheelSegment("Brown spice", notes: ["Anise", "Nutmeg", "Cinnamon", "Clove"]),
        ]),
        WheelSegment("Roasted", [
            WheelSegment("Pipe tobacco"),
            WheelSegment("Tobacco"),
            WheelSegment("Burnt", notes: ["Acrid", "Ashy", "Smoky", "Brown roast"]),
            WheelSegment("Cereal", notes: ["Grain", "Malt"]),
        ]),
        WheelSegment("Sour/fermented", [
            WheelSegment("Sour", notes: [
                "Sour aromatics", "Acetic acid", "Butyric acid", "Isovaleric acid", "Citric acid", "Malic acid",
            ]),
            WheelSegment("Alcohol/fermented", notes: ["Winey", "Whiskey", "Fermented", "Overripe"]),
        ]),
        WheelSegment("Green/vegetative", [
            WheelSegment("Olive oil"),
            WheelSegment("Raw"),
            WheelSegment("Green", notes: [
                "Under-ripe", "Peapod", "Fresh", "Dark green", "Vegetative", "Hay-like", "Herb-like",
            ]),
            WheelSegment("Beany"),
        ]),
        WheelSegment("Other", [
            WheelSegment("Papery/musty", notes: [
                "Stale", "Cardboard", "Papery", "Woody", "Moldy/damp", "Musty/dusty", "Musty/earthy",
                "Animalic", "Meaty/brothy", "Phenolic",
            ]),
            WheelSegment("Chemical", notes: ["Bitter", "Salty", "Medicinal", "Petroleum", "Skunky", "Rubber"]),
        ]),
    ]
}
