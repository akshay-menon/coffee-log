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

    static func grindSchema(for grinder: String, description: String) -> [String: Any] {
        guard OdeDial.matches(grinder) else { return ["type": "string", "description": description] }
        return ["type": "string", "enum": OdeDial.settings,
                "description": "One exact Ode dial position. No units or commentary."]
    }

    static func grinderNotes(for grinder: String) -> String? {
        guard OdeDial.matches(grinder) else { return nil }
        // Fellow's 20 g recipe, https://fellowproducts.com/pages/how-to-aeropress
        let name = grinder.lowercased().filter { $0.isLetter || $0.isNumber }
        let reference: String
        if name.contains("ssp") {
            reference = "Fellow starts its 20 g AeroPress recipe at 5 with SSP burrs."
        } else if name.contains("gen2") || name.contains("generation2") || name.contains("ode2") {
            reference = "Fellow starts its 20 g AeroPress recipe at 4 with Gen 2 burrs."
        } else if name.contains("gen1") || name.contains("generation1") || name.contains("ode1") {
            reference = "Fellow starts its 20 g AeroPress recipe at 3 with stock Gen 1 burrs."
        } else {
            reference = "The burr version is unspecified. Do not assume a specific burr set."
        }
        return """
            Fellow Ode, finest to coarsest: \(OdeDial.settings.joined(separator: ", ")).
            Adjacent entries are one click apart. The suffix counts clicks, not decimal fractions.
            From 2, one click finer is 1.2, one coarser is 2.1. Never go past either end.
            \(reference) This is a reference for that recipe. Prioritize the drinker's successful cups \
            with this coffee. If already at a limit, change time or temperature instead.
            Give the exact dial position only in the recipe grind field. The app supplies the click label. \
            Explain grind in words elsewhere, without repeating dial numbers or giving new numeric settings.
            """
    }
}
