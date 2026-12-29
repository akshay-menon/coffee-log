import Foundation

/// The Ode dial has two stops between numbered marks. Never do decimal arithmetic on its labels.
nonisolated enum OdeDial {
    static let settings = (1...10).flatMap { ["\($0)", "\($0).1", "\($0).2"] } + ["11"]

    static func matches(_ grinder: String) -> Bool {
        let words = grinder.lowercased().split { !$0.isLetter && !$0.isNumber }
        return words.contains("ode") || words.contains("ode1") || words.contains("ode2")
    }

    static func label(_ value: String) -> String {
        guard let index = settings.firstIndex(of: value) else { return value }
        let mark = index / 3 + 1
        switch index % 3 {
        case 1: return "\(value) — one click past \(mark)"
        case 2: return "\(value) — two clicks past \(mark)"
        default: return value
        }
    }

    /// Older guides stored a number followed by prose. Never truncate an invalid number to a valid one.
    static func position(_ text: String, allowDescription: Bool = false) -> String? {
        let raw = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if settings.contains(raw) { return raw }
        guard allowDescription, let match = raw.firstMatch(
            of: #/^([0-9]+(?:[.,][0-9]+)?)(?:\s*\([^)]*\)(?:, .*)?|[,\s]+[a-zA-Z].*|\s+—\s+.*)?$/#
        ) else { return nil }
        let value = match.1.replacingOccurrences(of: ",", with: ".")
        return settings.contains(value) ? value : nil
    }

    /// Also check explicit dial instructions in older free-form reasoning and troubleshooting.
    /// Units and ratios in the same sentence are not grinder positions.
    static func hasInvalidAdvice(_ text: String) -> Bool {
        let line = text.lowercased()
        guard ["grind", "ode ", "click", "notch", "finer", "coarser", "dial"].contains(where: line.contains) else {
            return false
        }
        let positions = #/\b(?:grind(?:er)?|ode|dial|setting|clicks? (?:finer|coarser))\s*(?:setting\s*)?(?:(?:at|to|on|of|from)\s+|[:(]\s*)?(\d+(?:[.,]\d+)?)\b/#
        let decimals = #/\b(\d+[.,]\d+)\b/#
        for match in line.matches(of: positions) + line.matches(of: decimals) {
            let rest = line[match.1.endIndex...]
            let prefix = line[..<match.1.startIndex]
            if prefix.last == ":", prefix.dropLast().last?.isNumber == true { continue }
            if rest.starts(with: ":") || rest.prefixMatch(of: #/^\s*(?:°|g\b|ml\b|s\b|seconds?\b|minutes?\b|clicks?\b|notches?\b)/#) != nil {
                continue
            }
            if !settings.contains(match.1.replacingOccurrences(of: ",", with: ".")) { return true }
        }
        return false
    }
}

extension CoffeeGuide.Reason {
    nonisolated func withOdeLabel(_ position: String) -> Self {
        guard setting.lowercased().contains("grind") else { return self }
        return Self(setting: setting, choice: OdeDial.label(position), why: why)
    }

    nonisolated var invalidOdeAdvice: Bool {
        OdeDial.hasInvalidAdvice("\(setting): \(choice)") || OdeDial.hasInvalidAdvice(why)
    }
}

extension CoffeeGuide {
    /// Use the same check at both trust boundaries, before saving a new guide and on cache reads.
    nonisolated func validated(for grinder: String, cached: Bool = false) -> CoffeeGuide? {
        guard OdeDial.matches(grinder) else { return self }
        guard let position = OdeDial.position(recipe.grind, allowDescription: cached),
              !OdeDial.hasInvalidAdvice("Grind \(recipe.grind)"),
              !reasons.contains(where: \.invalidOdeAdvice),
              !adjustments.contains(where: { OdeDial.hasInvalidAdvice($0.fix) }),
              ![recipe.technique, approach, brewAim ?? ""].contains(where: OdeDial.hasInvalidAdvice) else { return nil }
        var result = self
        result.recipe.grind = position
        result.reasons = reasons.map { $0.withOdeLabel(position) }
        return result
    }
}

extension BrewPlan {
    nonisolated func validated(for grinder: String) -> BrewPlan? {
        guard OdeDial.matches(grinder) else { return self }
        guard OdeDial.settings.contains(grindSetting),
              !reasons.contains(where: \.invalidOdeAdvice),
              ![summary, technique, brief?.nextBrew ?? ""].contains(where: OdeDial.hasInvalidAdvice) else { return nil }
        var result = self
        result.reasons = reasons.map { $0.withOdeLabel(grindSetting) }
        return result
    }
}
