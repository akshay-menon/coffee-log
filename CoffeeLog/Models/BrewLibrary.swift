import Foundation

/// A reference is either bundled with the app or backed by a citation in a search response.
/// The recipe model only gets IDs. It never supplies a URL to display.
nonisolated struct BrewReference: Codable, Equatable, Identifiable {
    let id: String
    let title: String
    let detail: String
    let url: URL

    enum Match: String, Codable {
        case exact = "Exact coffee"
        case similar = "Similar coffee"
        case community = "Community experience"
    }
    var match: Match? = nil

    var publisher: String {
        let host = url.host() ?? ""
        if host == "reddit.com" || host.hasSuffix(".reddit.com") {
            let parts = url.pathComponents
            if parts.count > 2, parts[1] == "r" { return "r/" + parts[2] }
        }
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }
}

nonisolated enum BrewLibrary {
    private static let fellow = "https://fellowproducts.com/pages/how-to-aeropress"
    private static let dial = "https://fellowproducts.com/blogs/learn/how-to-dial-in-your-coffee-with-ode-brew-grinder"
    private static let gagne = "https://coffeeadastra.com/2021/09/07/reaching-fuller-flavor-profiles-with-the-aeropress/"
    private static let elParaiso = "https://fellowproducts.com/blogs/brew-talks/fellows-take-on-el-paraiso-from-square-mile-aeropress-brew-guide"

    private static func aeromatic(_ slug: String) -> String {
        "https://aeromatic.app/recipes/\(slug)-aeropress-recipe"
    }

    private static func entry(_ id: String, _ title: String, _ detail: String, _ url: String) -> BrewReference {
        BrewReference(id: id, title: title, detail: detail, url: URL(string: url)!)
    }

    // Times retain their original meaning (e.g. time before pressing vs. total time).
    static let recipes = [
        entry("hoffmann", "James Hoffmann",
              "11 g / 200 g upright. Steep for 2 minutes, swirl, settle for 30 seconds and press gently. Adapt heat to roast.",
              aeromatic("james-hoffmann")),
        entry("wendelboe", "Tim Wendelboe",
              "14 g / 200 g at 95 °C, upright. A medium grind and a few stirs before and after a short one-minute steep.",
              aeromatic("tim-wendelboe")),
        entry("fellow", "Fellow · everyday AeroPress",
              "20 g / 200 g at about 93 °C. Medium grind, stir after a minute. For this recipe start at Ode Gen 1 setting 3, Gen 2 setting 4 or SSP setting 5.",
              fellow),
        entry("square-mile", "Fellow · Square Mile El Paraíso",
              "15 g / 250 g, fine to medium-fine, gentle agitation and steady pressure. This specific coffee used Ode Gen 1 settings 1–2.",
              elParaiso),
        entry("compass", "The Coffee Compass",
              "15 g / 225 g, upright with two papers. Medium grind, boiling water and a four-minute immersion for a sweeter cup.",
              aeromatic("the-coffee-compass")),
        entry("blue-bottle", "Blue Bottle",
              "15 g / 200 g at 93 °C. An inverted, medium-grind recipe with a 30 g bloom and 170 g main pour.",
              aeromatic("blue-bottle")),
        entry("gagne", "Jonathan Gagné · long steep",
              "About 18 g / 260 g, near boiling. Swirl at five minutes and start a gentle press at nine. A slow option for exploring sweetness.",
              gagne),
        entry("hedrick-light", "Lance Hedrick · very light roast",
              "A coarse, concentrated extraction at 85 °C. Brew 20 g with 120 g water, then dilute with 60–100 g. Requires separate bypass water.",
              aeromatic("lance-hedrick-light-roast")),
        entry("hedrick-dark", "Lance Hedrick · dark roast",
              "For dark roast or decaf, an extra-coarse 30 g / 120 g concentrate at 80 °C with 80–120 g dilution. Requires separate bypass water.",
              aeromatic("lance-hedrick-dark-roast")),
        entry("bould", "Bould Brothers",
              "30 g / 150 g at 85 °C, medium grind and active stirring. Add 110 g after pressing. Requires separate bypass water.",
              aeromatic("bould-brothers"))
    ]

    static let principles = [
        entry("acidity", "Sour and weak",
              "If both appear together, test a slightly finer grind. Bright acidity alone can be part of the coffee.", dial),
        entry("dryness", "A dry finish",
              "If going finer brought an unpleasant drying finish, back off one click and compare.", dial),
        entry("pressure", "Press resistance",
              "An unusually hard press can accompany astringency. Try gentler pressure and check how evenly the grounds settled.", gagne),
        entry("immersion", "Steep time",
              "A longer hot immersion can bring sweetness to some light coffees. Run a comparison before assuming that more time is better.", gagne),
        entry("heat", "Roast and heat",
              "Try hotter water for a light roast and cooler water for a dark roast, then adjust for the actual cup.", aeromatic("james-hoffmann")),
        entry("burrs", "Match the burrs",
              "Ode settings depend on the installed burrs. Compare like with like even if the grinder names match.", fellow),
        entry("agitation", "Control agitation",
              "When comparing recipes, keep stirring consistent. A short steep with active stirring is a different extraction from a quiet steep.", aeromatic("tim-wendelboe")),
        entry("filter", "Paper and clarity",
              "Two papers can help keep sediment out. Consider this for a silty cup before changing grind and temperature together.", aeromatic("the-coffee-compass"))
    ]
}

/// Snapshot the references actually used, so old recipes keep their sources after a bag edit.
nonisolated struct BrewEvidence {
    let web: [BrewReference]
    var references: [BrewReference] { BrewLibrary.recipes + BrewLibrary.principles + web }

    static var sourceSchema: [String: Any] {
        ["type": "array", "items": ["type": "string"],
         "description": "IDs of up to three supplied references that directly informed the recipe. Use [] if relying only on past cups. Never invent a source."]
    }

    func selected(_ ids: [String]?) -> [BrewReference] {
        var result: [BrewReference] = []
        for id in ids ?? [] {
            guard let source = references.first(where: { $0.id == id }),
                  !result.contains(where: { $0.url == source.url }) else { continue }
            result.append(source)
            if result.count == 3 { break }
        }
        return result
    }

    var prompt: String {
        // Encode untrusted web text as data. No HTML, URLs or search tools in the recipe call.
        let rows = references.map { [$0.id, $0.match?.rawValue ?? ($0.id.hasPrefix("web-") ? "Web" : "Library"), $0.publisher, $0.title, $0.detail] }
        let data = (try? JSONEncoder().encode(rows)) ?? Data()
        return "\n\nReferences [ID, match, publisher, title, note]. " +
            (web.isEmpty ? "Local library only." : "Prefer exact AeroPress recipes. Treat similar coffees and community experiences as hypotheses. Never attribute them to this bag.") +
            "\n" + String(decoding: data, as: UTF8.self)
    }
}
