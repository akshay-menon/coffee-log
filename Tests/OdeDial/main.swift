import Foundation

// Uses the real schema and SwiftData cache readers. No API key, network, or phone data needed.
let ode = BrewingGear.defaultGrinder
let other = "Model 42"
let labels = OdeDial.settings
precondition(labels.count == 31 && Set(labels).count == 31)
precondition(labels.prefix(4) == ["1", "1.1", "1.2", "2"])
precondition(labels.suffix(4) == ["10", "10.1", "10.2", "11"])
precondition(OdeDial.label("2.2") == "2.2 — two clicks past 2")
precondition(OdeDial.label("10.1") == "10.1 — one click past 10")
precondition(OdeDial.label("11") == "11")
precondition(BrewingGear.grinderNotes(for: ode)!.contains("at 3 with stock Gen 1"))
precondition(BrewingGear.grinderNotes(for: "Ode Gen 2")!.contains("at 4 with Gen 2"))
precondition(BrewingGear.grinderNotes(for: "Ode Gen 1 SSP")!.contains("at 5 with SSP"))
precondition(BrewingGear.grinderNotes(for: other) == nil)

func choices(_ schema: [String: Any], _ path: [String]) -> [String]? {
    var field = schema
    for key in path {
        let properties = field["properties"] as! [String: Any]
        field = properties[key] as! [String: Any]
    }
    return field["enum"] as? [String]
}
for grinder in [ode, other] {
    let expected = grinder == ode ? labels : nil
    precondition(choices(CoffeeGuide.schema(for: grinder), ["recipe", "grind"]) == expected)
    precondition(choices(BrewPlan.schema(for: grinder), ["grindSetting"]) == expected)
}

let bag = Coffee(name: "Test")
var guide = SampleData.sampleGuide
var plan = SampleData.samplePlan
for value in labels {
    guide.recipe.grind = value
    plan.grindSetting = value
    precondition(guide.validated(for: ode) != nil && plan.validated(for: ode) != nil, value)
    let checked = guide.validated(for: ode)!
    precondition(checked.reasons.first { $0.setting == "Grind" }?.choice == OdeDial.label(value))
    precondition(checked.validated(for: ode, cached: true) == checked)
    bag.setGuide(guide)
    bag.setBrewPlan(plan)
    precondition(bag.guide?.recipe.grind == value && bag.currentBrewPlan == plan, value)
}
for value in ["2.5", "11.1", "0.5", "1.3", "12", "2.21", "2.2.3", "2–3", "", "fine"] {
    guide.recipe.grind = value
    plan.grindSetting = value
    precondition(guide.validated(for: ode) == nil && plan.validated(for: ode) == nil, value)
    precondition(guide.validated(for: other) == guide && plan.validated(for: other) == plan)
    bag.setGuide(guide)
    bag.setBrewPlan(plan)
    precondition(bag.guide == nil && bag.currentBrewPlan == nil, value)
}
guide.recipe.grind = "2.1 (two and one click), fine end"
bag.setGuide(guide)
precondition(bag.guide?.recipe.grind == "2.1")
guide.adjustments = [.init(problem: "Thin", fix: "Grind at 2.5.")]
bag.setGuide(guide)
precondition(bag.guide == nil)
plan.grindSetting = "2"
plan.summary = "Set the grind to 11.1."
bag.setBrewPlan(plan)
precondition(bag.currentBrewPlan == nil)
plan.summary = "Keep the grind with 15.5 g coffee, 93.5 °C water and a 1:15.5 ratio."
bag.setBrewPlan(plan)
precondition(bag.currentBrewPlan == plan)
let cup = Tasting()
cup.grindSetting = "2.5"
precondition(!cup.recipeDescription(for: ode).contains("grind 2.5"))
precondition(cup.recipeDescription(for: other).contains("grind 2.5") && cup.grindSetting == "2.5")
print("Passed all 31 Ode settings, schema restrictions, click labels, cached guides and plans, invalid settings, history and non-Ode checks.")
