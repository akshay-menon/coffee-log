import Foundation

extension TasteInsights.Cup {
    nonisolated var isFavorite: Bool { rating >= 4 || wouldBuyAgain }
}

/// Only counts go into the profile. A recipe, a bag label or a tasting alone says nothing about enjoyment.
nonisolated struct CoffeeProfileInput: Codable, Equatable {
    struct Group: Codable, Equatable {
        var cups = 0
        var coffees = 0
        var origins: [String: Int] = [:]
        var roasts: [String: Int] = [:]
        var processes: [String: Int] = [:]
        var notes: [String: Int] = [:]

        mutating func add(_ tastings: [TasteInsights.Cup], from bag: TasteInsights.Bag) {
            guard !tastings.isEmpty else { return }
            coffees += 1
            cups += tastings.count
            if !bag.origin.isEmpty { origins[bag.origin, default: 0] += tastings.count }
            if !bag.process.isEmpty { processes[bag.process, default: 0] += tastings.count }
            roasts[bag.roast, default: 0] += tastings.count
            for cup in tastings {
                for note in Set(cup.flavorNotes) { notes[note, default: 0] += 1 }
            }
        }
    }

    private(set) var favorites = Group()
    private(set) var otherRated = Group()

    init(bags: [TasteInsights.Bag]) {
        for bag in bags {
            favorites.add(bag.cups.filter(\.isFavorite), from: bag)
            otherRated.add(bag.cups.filter { (1...3).contains($0.rating) && !$0.wouldBuyAgain }, from: bag)
        }
    }

    private func ranked(_ counts: [String: Int]) -> [(key: String, value: Int)] {
        counts.sorted { $0.value == $1.value ? $0.key < $1.key : $0.value > $1.value }
    }

    /// Immediate feedback while generating, offline, or with too little evidence for a trend.
    var localProfile: CoffeeProfile {
        guard favorites.cups > 0 else {
            return CoffeeProfile(summary: "Rate a cup 4★ or higher or mark it “Would buy again” to start your profile.")
        }
        var lines: [String] = []
        if let origin = ranked(favorites.origins).first {
            if origin.value == favorites.cups {
                lines.append(favorites.coffees == 1 ? "You enjoyed a coffee from \(origin.key)." :
                    "Your favorite coffees all came from \(origin.key).")
            } else {
                lines.append("\(origin.value) of your \(favorites.cups) favorite cups came from \(origin.key).")
            }
        }
        if favorites.coffees > 1, let roast = ranked(favorites.roasts).first, roast.value > favorites.cups / 2 {
            let share = roast.value == favorites.cups ? "All" : "Most of"
            lines.append("\(share) your favorites were \(roast.key.lowercased()) roasts.")
        }
        let notes = ranked(favorites.notes)
        if notes.isEmpty {
            lines.append("Add tasting notes to your favorite cups to see which flavors you enjoy.")
        } else {
            let repeated = notes.filter { $0.value > 1 }
            let flavors = (repeated.isEmpty ? notes : repeated).prefix(3).map { $0.key.lowercased() }
                .formatted(.list(type: .and))
            lines.append(repeated.isEmpty ? "You picked out \(flavors)." : "You picked out \(flavors) more than once.")
        }
        return CoffeeProfile(summary: lines.joined(separator: " "))
    }
}

nonisolated struct CoffeeProfile: Codable, Equatable {
    let summary: String
}
