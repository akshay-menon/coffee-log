import Foundation
import SwiftData

// Run with bash Tests/BrewResearch/run.sh. Network and keychain are never invoked.
typealias JSON = [String: Any]
let bag = Coffee(name: "Kii", roaster: "Test Roastery", origin: "Kenya")
let cup = Tasting()
cup.comments = "PRIVATE FEEDBACK"
cup.tastingDescription = "PRIVATE IMPRESSIONS"
bag.tastings = [cup]
let topic = BagTopic(bag)
let body = try BagSearch.request(topic, focus: .roaster)
let forum = try BagSearch.request(topic, focus: .community)
let structured = ClaudeClient.request(system: "Test", messages: [["role": "user", "content": "Cup"]],
                                      maxTokens: 4096, schema: BrewBrief.schema)
for request in [structured, body, forum] {
    precondition(request["model"] as? String == "claude-opus-5-6")
    precondition((request["output_config"] as? JSON)?["effort"] as? String == "medium")
    precondition(request["fallbacks"] == nil)
}
let output = structured["output_config"] as! JSON
precondition((output["format"] as? JSON)?["type"] as? String == "json_schema")
precondition((body["output_config"] as! JSON)["format"] == nil)
print("Passed Opus 5.6 medium effort checks for structured responses and both searches.")
let payload = String(decoding: try JSONSerialization.data(withJSONObject: body), as: UTF8.self)
precondition(!payload.contains("PRIVATE") && payload.contains("Kii"))
precondition((forum["system"] as! String).contains("r/JamesHoffmann"))
precondition((forum["tools"] as! [JSON]).count == 1)
precondition((forum["tools"] as! [JSON])[0]["max_uses"] as? Int == 2)
precondition((forum["tools"] as! [JSON])[0]["allowed_domains"] == nil)
precondition((body["tools"] as! [JSON])[1]["name"] as? String == "web_fetch")
precondition((body["tools"] as! [JSON]).first?["max_uses"] as? Int == 2)
let webURL = "https://www.reddit.com/r/JamesHoffmann/comments/test"
let result: JSON = ["type":"web_search_tool_result", "content":[
    ["type":"web_search_result", "url":webURL, "title":"Testing steep times"],
    ["type":"web_search_result", "url":"file:///etc/hosts", "title":"Bad link"]
]]
let citation: JSON = ["type":"web_search_result_location", "url":webURL]
let observation: JSON = ["type":"text", "text":"Compare steep times.", "citations":[
    citation, citation, ["type":"web_search_result_location","url":"https://example.com/invented"],
    ["type":"web_search_result_location","url":"file:///etc/hosts"]
]]
func reply(_ stop: String, _ blocks: [JSON]) throws -> Data {
    try JSONSerialization.data(withJSONObject:["stop_reason":stop, "content":blocks])
}
let refs = try await BagSearch.run(topic) { body in
    let messages = body["messages"] as! [JSON]
    if messages.count == 1 { return try reply("pause_turn", [result]) }
    precondition(messages.count == 2 && messages.last?["role"] as? String == "assistant")
    return try reply("end_turn", [observation, ["type":"text", "text":"uncited"]])
}
precondition(refs.count == 1 && refs[0].publisher == "r/JamesHoffmann")
let evidence = BrewEvidence(web:refs)
precondition(evidence.references.count == 19 && Set(evidence.references.map(\.id)).count == 19)
precondition(evidence.selected(["web-1","bogus","web-1","hoffmann"]).map(\.id) == ["web-1","hoffmann"])
precondition(!evidence.prompt.contains(webURL))
do {
    _ = try await BagSearch.run(topic) { _ in try reply("end_turn", [
        ["type":"web_search_tool_result","content":["type":"web_search_tool_result_error"]]
    ]) }
    fatalError("A failed tool result should be retryable")
} catch is BagSearch.SearchError {}
print("Passed privacy, paused search, citation, error, source selection and library checks.")

let product = "https://testroastery.example/kii"
let productResult: JSON = ["type":"web_search_tool_result", "content":[
    ["type":"web_search_result", "url":product, "title":"Test Roastery • Kii"]
]]
let fetchedPage: JSON = ["type":"web_fetch_tool_result", "content":["type":"web_fetch_result","url":product]]
let origin: JSON = ["type":"text", "text":"[EXACT] Kii, washed Kenya.", "citations":[
    ["type":"web_search_result_location","url":product]
]]
let method: JSON = ["type":"text", "text":"AeroPress 15 g / 225 g in 3:05.", "citations":[
    ["type":"char_location","document_index":0]
]]
let roasterBlocks = [productResult, fetchedPage, origin, method]
var searches = 0
let joined = try await BagSearch.run(topic) { request in
    searches += 1
    let roaster = (request["tools"] as! [JSON]).count == 2
    return try reply("end_turn", roaster ? roasterBlocks : [result, observation])
}
precondition(searches == 2 && joined.count == 2)
precondition(joined[0].match == .exact && joined[1].match == .community)
precondition(joined[0].detail.contains("washed") && joined[0].detail.contains("3:05"))
precondition(BrewEvidence(web: joined).prompt.contains("Exact coffee"))
let unnamed = BagTopic(Coffee(name:"Kii", origin:"Kenya"))
let partial = try await BagSearch.run(unnamed) { request in
    if (request["tools"] as! [JSON]).count == 1 { throw BagSearch.SearchError() }
    return try reply("end_turn", roasterBlocks)
}
precondition(partial.count == 1 && partial.first?.match == .similar)
let unrelated = BagTopic(Coffee(name:"Kii", roaster:"Another Roaster", origin:"Kenya"))
let otherRoast = try await BagSearch.run(unrelated) { _ in try reply("end_turn", roasterBlocks) }
precondition(otherRoast.first?.match == .similar)
let onlyBadDocument = try await BagSearch.run(topic) { _ in
    try reply("end_turn", [result, fetchedPage, method])
}
precondition(onlyBadDocument.isEmpty)
let communityOnly = try await BagSearch.run(topic) { request in
    if (request["tools"] as! [JSON]).count == 2 { throw BagSearch.SearchError() }
    return try reply("end_turn", [result, observation])
}
precondition(communityOnly.first?.match == .community)
// A roaster can turn up on the second pass even if no forum thread was found.
let secondPassProduct = try await BagSearch.run(unnamed) { request in
    if (request["tools"] as! [JSON]).count == 2 { throw BagSearch.SearchError() }
    return try reply("end_turn", roasterBlocks)
}
precondition(secondPassProduct.first?.match == .similar)
precondition(secondPassProduct.first?.detail.contains("225 g in 3:05") == true)
print("Passed independent budgets, partial failures, joined citations and coffee match checks.")

var baseline = SampleData.samplePlan
baseline.technique = ""
baseline.brewTimeSeconds = 135
baseline.waterTempC = 96
baseline.experiment = BrewExperiment(change: .longer30, aim: "Compare sweetness.")
precondition(baseline.alternative(lastRating: 3) == nil)
var trial = baseline.alternative(lastRating: 4)!
precondition(trial.brewTimeSeconds == 165)
trial.brewTimeSeconds = 135
precondition(trial == baseline)
let savedTrial = try JSONDecoder().decode(BrewPlan.self, from: JSONEncoder().encode(baseline))
precondition(savedTrial.alternative(lastRating: 4)?.brewTimeSeconds == 165)
baseline.experiment = BrewExperiment(change: .cooler2, aim: "Compare brightness.")
precondition(baseline.alternative(lastRating: 5)?.waterTempC == 94)
baseline.waterTempC = 70
baseline.brewTimeSeconds = 600
precondition(baseline.alternative(lastRating: 4)?.brewTimeSeconds == 570)
baseline.experiment = nil
baseline.technique = "Press at 9:30."
precondition(baseline.alternative(lastRating: 4)?.waterTempC == 71)
print("Passed experiment eligibility, bounds, single-setting changes and legacy plan fallback.")

var count = 0
func search(_ topic: BagTopic) async throws -> [BrewReference] {
    count += 1
    try await Task.sleep(for: .milliseconds(25))
    return refs
}
let a = Task { await BrewResearch.evidence(for: bag, search: search) }
let b = Task { await BrewResearch.evidence(for: bag, search: search) }
let both = await [a.value, b.value]
precondition(count == 1 && both.allSatisfy { $0.web == refs })
cup.rating = 4
let reopened = Coffee(name: bag.name, roaster: bag.roaster, origin: bag.origin)
reopened.researchData = bag.researchData
let cached = await BrewResearch.evidence(for: reopened, search: search)
precondition(count == 1 && cached.web == refs)
bag.name = "New lot"
_ = await BrewResearch.evidence(for: bag, search: search)
precondition(count == 2)
let duplicate = Coffee(name:bag.name, roaster:bag.roaster, origin:bag.origin)
_ = await BrewResearch.evidence(for: duplicate, search: search)
precondition(count == 3)
bag.region = "Changed"
let failed = await BrewResearch.evidence(for: bag) { _ in throw BagSearch.SearchError() }
let held = await BrewResearch.evidence(for: bag, search: search)
precondition(failed.web.isEmpty && held.web.isEmpty && count == 3)
duplicate.region = "Old region"
let stale = await BrewResearch.evidence(for: duplicate) { _ in
    duplicate.region = "Updated"
    return refs
}
precondition(stale.web.isEmpty)
print("Passed coalescing, persistence, invalidation, independent bags, fallback and stale response checks.")

var guide = SampleData.sampleGuide
guide.sourceIDs = ["web-1"]
guide.sources = refs
bag.setGuide(guide)
precondition(bag.guide?.sources == refs)
var plan = SampleData.samplePlan
plan.sources = refs
bag.setBrewPlan(plan)
precondition(bag.currentBrewPlan?.sources == refs)
for schema in [CoffeeGuide.schema(for: BrewingGear.grinder), BrewPlan.schema(for: BrewingGear.grinder)] {
    precondition((schema["required"] as! [String]).contains("sourceIDs"))
    precondition((schema["properties"] as! JSON)["sources"] == nil)
}
print("Passed source snapshots for both recipe types.")

let config = ModelConfiguration(isStoredInMemoryOnly: true)
let container = try ModelContainer(for: Coffee.self, Tasting.self, configurations: config)
let context = container.mainContext
let saved = Coffee(name: "Saved")
let related = Coffee(name: "Similar")
context.insert(saved)
context.insert(related)
let best = Tasting()
context.insert(best)
best.coffee = related
best.comments = "UNRELATED PRIVATE COMMENT"
best.rating = 5
best.waterGrams = 231
let other = Tasting()
context.insert(other)
other.coffee = saved
other.comments = "PRIVATE FEEDBACK"
try context.save()
_ = await BrewResearch.evidence(for: saved, search: search)
let secondContext = ModelContext(container)
let fetched = try secondContext.fetch(FetchDescriptor<Coffee>()).first(where: { $0.name == "Saved" })!
precondition(BrewResearch.cached(for: fetched)?.sources == refs)
let recipeContext = CoffeeGuideGenerator.context(for: saved, cups: 5, grinder: BrewingGear.grinder)
precondition(recipeContext.contains("231.0 g") && recipeContext.contains("PRIVATE FEEDBACK"))
precondition(!recipeContext.contains("UNRELATED PRIVATE COMMENT"))
UserDefaults.standard.set(false, forKey: BrewResearch.preference)
let off = await BrewResearch.evidence(for: saved) { _ in fatalError("Search should be disabled") }
UserDefaults.standard.removeObject(forKey: BrewResearch.preference)
precondition(off.web.isEmpty && !off.references.isEmpty)
print("Passed SwiftData round trip, related-cup selection, private comment exclusion and opt-out checks.")
