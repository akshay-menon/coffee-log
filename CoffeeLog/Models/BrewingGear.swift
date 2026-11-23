import Foundation

/// The equipment used for brewing, set in Settings. Kept in UserDefaults; it's a preference, not logged data.
nonisolated enum BrewingGear {
    static let grinderKey = "grinder"
    static let defaultGrinder = "Fellow Ode (Gen 1)"

    static var grinder: String {
        let saved = UserDefaults.standard.string(forKey: grinderKey)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return saved.isEmpty ? defaultGrinder : saved
    }

    /// What Claude should know about the grinder's dial, for grinders we know well.
    static func grinderNotes(for grinder: String) -> String? {
        let lower = grinder.lowercased()
        guard lower.contains("ode"), !lower.contains("gen 2"), !lower.contains("gen2") else { return nil }
        return """
            Fellow Ode Gen 1 (stock burrs): the dial runs from 1 (finest) to 11 (coarsest), with two clicks \
            between each number, written 1, 1.1, 1.2, 2, 2.1 and so on (31 settings). It's built for filter \
            and can't grind espresso-fine, so AeroPress sits at the fine end of the dial, typically around 1 \
            to 4: finer settings for light, dense coffees and longer steeps, coarser for darker roasts or \
            short brews. One click is a small change; a whole number is a noticeable one.
            """
    }
}
