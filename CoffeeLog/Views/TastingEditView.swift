import SwiftData
import SwiftUI

/// Log a new cup (tasting == nil) or edit an existing one.
struct TastingEditView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    let coffee: Coffee
    let tasting: Tasting?

    @State private var date: Date
    @State private var rating: Int
    @State private var wouldBuyAgain: Bool
    @State private var flavorNotes: [String]
    @State private var tastingDescription: String
    @State private var comments: String
    @State private var acidity: Int
    @State private var sweetness: Int
    @State private var mouthfeel: Int
    @State private var bitterness: Int
    @State private var doseGrams: Double
    @State private var waterGrams: Double
    @State private var waterTempC: Double
    @State private var grindSetting: String
    @State private var brewSeconds: Int
    @State private var inverted: Bool
    @State private var revealRoasterNotes = false
    @State private var coachTranscript: Data?
    @State private var plan: BrewPlan?
    @State private var isPlanning = false
    @State private var planError: String?
    /// The recipe the form was filled with, so a plan that arrives later only replaces it if untouched.
    @State private var filledRecipe: RecipeValues

    init(coffee: Coffee, tasting: Tasting? = nil) {
        self.coffee = coffee
        self.tasting = tasting
        _date = State(initialValue: tasting?.date ?? .now)
        _rating = State(initialValue: tasting?.rating ?? 0)
        _wouldBuyAgain = State(initialValue: tasting?.wouldBuyAgain ?? false)
        _flavorNotes = State(initialValue: tasting?.flavorNotes ?? [])
        _tastingDescription = State(initialValue: tasting?.tastingDescription ?? "")
        _comments = State(initialValue: tasting?.comments ?? "")
        _coachTranscript = State(initialValue: tasting?.coachTranscript)
        _acidity = State(initialValue: tasting?.acidity ?? 3)
        _sweetness = State(initialValue: tasting?.sweetness ?? 3)
        _mouthfeel = State(initialValue: tasting?.mouthfeel ?? 3)
        _bitterness = State(initialValue: tasting?.bitterness ?? 3)
        // A new cup starts from Claude's plan for it if there's a current one, else the last cup,
        // else the guide's suggested recipe.
        let savedPlan = tasting == nil ? coffee.currentBrewPlan : nil
        let values: RecipeValues
        if let tasting {
            values = RecipeValues(tasting)
        } else if let savedPlan {
            values = RecipeValues(savedPlan)
        } else if let last = coffee.sortedTastings.first {
            values = RecipeValues(last)
        } else if let suggested = coffee.guide?.recipe {
            values = RecipeValues(suggested)
        } else {
            values = RecipeValues()
        }
        _plan = State(initialValue: savedPlan)
        _filledRecipe = State(initialValue: values)
        _doseGrams = State(initialValue: values.doseGrams)
        _waterGrams = State(initialValue: values.waterGrams)
        _waterTempC = State(initialValue: values.waterTempC)
        _grindSetting = State(initialValue: values.grindSetting)
        _brewSeconds = State(initialValue: values.brewSeconds)
        _inverted = State(initialValue: values.inverted)
    }

    /// What the tasting coach is told: the bag without the roaster's notes, and earlier cups' notes.
    private var coachContext: CoachContext {
        CoachContext(
            itemDetails: coffee.detailsDescription(includingRoasterNotes: false),
            earlierNotes: coffee.sortedTastings.filter { $0 !== tasting }.map(\.flavorNotes),
            vocabulary: FlavorWheel.categories.map { ($0.name, $0.notes) }
        )
    }

    private var ratio: String {
        guard doseGrams > 0 else { return "–" }
        return "1:" + (waterGrams / doseGrams).formatted(.number.precision(.fractionLength(1)))
    }

    private var brewTimeLabel: String {
        String(format: "%d:%02d", brewSeconds / 60, brewSeconds % 60)
    }

    var body: some View {
        NavigationStack {
            Form {
                if tasting == nil {
                    planSection
                }

                Section {
                    Stepper(value: $doseGrams, in: 5...40, step: 0.5) {
                        LabeledContent("Dose", value: "\(doseGrams.formatted()) g")
                    }
                    Stepper(value: $waterGrams, in: 50...500, step: 5) {
                        LabeledContent("Water", value: "\(waterGrams.formatted()) g")
                    }
                    Stepper(value: $waterTempC, in: 70...100, step: 1) {
                        LabeledContent("Temperature", value: "\(waterTempC.formatted()) °C")
                    }
                    Stepper(value: $brewSeconds, in: 15...600, step: 15) {
                        LabeledContent("Brew time", value: brewTimeLabel)
                    }
                    LabeledContent("Grind") {
                        TextField("e.g. 2.1", text: $grindSetting)
                            .multilineTextAlignment(.trailing)
                    }
                    Toggle("Inverted", isOn: $inverted)
                } header: {
                    Text("AeroPress recipe")
                } footer: {
                    Text("Ratio \(ratio)")
                }

                Section {
                    VoiceNotesInput(
                        description: $tastingDescription,
                        notes: $flavorNotes,
                        coachContext: coachContext,
                        coachTranscript: $coachTranscript
                    )
                    if !coffee.roasterNotes.isEmpty {
                        if revealRoasterNotes {
                            RoasterComparison(matches: NoteMatcher.match(
                                producerNotes: coffee.roasterNotes,
                                yourNotes: flavorNotes,
                                description: tastingDescription
                            ))
                            .padding(.vertical, 4)
                        } else {
                            Button("Compare with roaster's notes", systemImage: "eye") {
                                withAnimation { revealRoasterNotes = true }
                            }
                        }
                    }
                } header: {
                    Text("What do you taste?")
                } footer: {
                    if !coffee.roasterNotes.isEmpty && !revealRoasterNotes {
                        Text("Find your own notes first, then compare.")
                    }
                }

                Section("Profile") {
                    ScoreRow(label: "Acidity", value: $acidity)
                    ScoreRow(label: "Sweetness", value: $sweetness)
                    ScoreRow(label: "Body", value: $mouthfeel)
                    ScoreRow(label: "Bitterness", value: $bitterness)
                }

                Section {
                    LabeledContent("Rating") {
                        RatingView(rating: $rating)
                    }
                    Toggle("Would buy again", isOn: $wouldBuyAgain)
                    DatePicker("Date", selection: $date, in: ...Date.now)
                }

                Section("Comments") {
                    TextField("How was it? What would you change?", text: $comments, axis: .vertical)
                        .lineLimit(3...8)
                }
            }
            .navigationTitle(tasting == nil ? "Log a cup" : "Edit cup")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save)
                }
            }
            .task { await planIfNeeded() }
        }
    }

    // MARK: - Today's recipe

    private var currentRecipe: RecipeValues {
        RecipeValues(doseGrams: doseGrams, waterGrams: waterGrams, waterTempC: waterTempC,
                     grindSetting: grindSetting, brewSeconds: brewSeconds, inverted: inverted)
    }

    @ViewBuilder
    private var planSection: some View {
        let cups = coffee.sortedTastings.count
        if let plan {
            Section {
                Text(plan.summary)
                if !plan.technique.isEmpty {
                    Text(plan.technique).foregroundStyle(Color(.secondaryLabel))
                }
                ForEach(plan.reasons, id: \.self, content: reasonRow)
                if currentRecipe != RecipeValues(plan) {
                    Button("Use this recipe", systemImage: "arrow.down") { apply(RecipeValues(plan)) }
                }
            } header: {
                planHeader
            } footer: {
                Text("Planned by Claude from the bag and your \(cups == 1 ? "last cup" : "last \(cups) cups").")
            }
        } else if isPlanning {
            Section {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Planning from your \(cups == 1 ? "last cup" : "\(cups) cups")…")
                        .foregroundStyle(Color(.secondaryLabel))
                }
            } header: {
                planHeader
            } footer: {
                Text("Your last cup's recipe is filled in below until the plan is ready.")
            }
        } else if let planError {
            Section {
                Text(planError).foregroundStyle(Color(.secondaryLabel))
                Button("Try again", systemImage: "arrow.clockwise") { Task { await planIfNeeded() } }
            } header: {
                planHeader
            } footer: {
                Text("Your last cup's recipe is filled in below.")
            }
        } else if cups == 0, let guide = coffee.guide {
            Section {
                Text(guide.approach)
                if !guide.recipe.technique.isEmpty {
                    Text(guide.recipe.technique).foregroundStyle(Color(.secondaryLabel))
                }
                ForEach(guide.reasons, id: \.self, content: reasonRow)
            } header: {
                planHeader
            } footer: {
                Text("From the coffee guide. After this cup, Claude will adjust the recipe from how it went.")
            }
        } else if cups > 0 {
            Section {
                Text("Starting from your last cup's recipe.")
            } header: {
                planHeader
            } footer: {
                Text("Add your Anthropic API key in Settings and Claude will plan each cup from the last ones.")
            }
        }
    }

    private var planHeader: some View {
        Label("Today's recipe", systemImage: "sparkles")
    }

    private func reasonRow(_ reason: CoffeeGuide.Reason) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            (Text(reason.setting).bold() + Text("  " + reason.choice))
            Text(reason.why)
                .font(.subheadline)
                .foregroundStyle(Color(.secondaryLabel))
        }
        .padding(.vertical, 2)
    }

    private func planIfNeeded() async {
        guard tasting == nil, plan == nil, !isPlanning, !coffee.sortedTastings.isEmpty,
              APIKeyStore.current != nil else { return }
        isPlanning = true
        planError = nil
        defer { isPlanning = false }
        do {
            let newPlan = try await BrewPlanGenerator.generate(for: coffee)
            coffee.setBrewPlan(newPlan)
            withAnimation {
                plan = newPlan
                // Only replace the filled-in recipe if it hasn't been changed by hand.
                if currentRecipe == filledRecipe { apply(RecipeValues(newPlan)) }
            }
        } catch {
            planError = error.localizedDescription
        }
    }

    private func apply(_ values: RecipeValues) {
        doseGrams = values.doseGrams
        waterGrams = values.waterGrams
        waterTempC = values.waterTempC
        grindSetting = values.grindSetting
        brewSeconds = values.brewSeconds
        inverted = values.inverted
        filledRecipe = values
    }

    private func save() {
        let target: Tasting
        if let tasting {
            target = tasting
        } else {
            target = Tasting()
            context.insert(target)
            target.coffee = coffee
        }
        target.date = date
        target.rating = rating
        target.wouldBuyAgain = wouldBuyAgain
        target.flavorNotes = NoteText.normalize(flavorNotes)
        target.tastingDescription = tastingDescription.trimmingCharacters(in: .whitespacesAndNewlines)
        target.comments = comments.trimmingCharacters(in: .whitespacesAndNewlines)
        if coachTranscript != nil { target.coachTranscript = coachTranscript }
        target.acidity = acidity
        target.sweetness = sweetness
        target.mouthfeel = mouthfeel
        target.bitterness = bitterness
        target.doseGrams = doseGrams
        target.waterGrams = waterGrams
        target.waterTempC = waterTempC
        target.grindSetting = grindSetting.trimmingCharacters(in: .whitespaces)
        target.brewSeconds = brewSeconds
        target.inverted = inverted
        dismiss()
    }
}

/// The brew settings on the form.
private struct RecipeValues: Equatable {
    var doseGrams: Double = 15
    var waterGrams: Double = 230
    var waterTempC: Double = 93
    var grindSetting = ""
    var brewSeconds = 120
    var inverted = false
}

extension RecipeValues {
    init(_ cup: Tasting) {
        self.init(doseGrams: cup.doseGrams, waterGrams: cup.waterGrams, waterTempC: cup.waterTempC,
                  grindSetting: cup.grindSetting, brewSeconds: cup.brewSeconds, inverted: cup.inverted)
    }

    init(_ plan: BrewPlan) {
        self.init(doseGrams: plan.doseGrams, waterGrams: plan.waterGrams, waterTempC: plan.waterTempC,
                  grindSetting: plan.grindSetting, brewSeconds: plan.brewTimeSeconds, inverted: plan.inverted)
    }

    init(_ recipe: CoffeeGuide.Recipe) {
        self.init(doseGrams: recipe.doseGrams, waterGrams: recipe.waterGrams, waterTempC: recipe.waterTempC,
                  grindSetting: recipe.grindSetting, brewSeconds: recipe.brewTimeSeconds, inverted: recipe.inverted)
    }
}

/// A 1–5 segmented score.
private struct ScoreRow: View {
    let label: String
    @Binding var value: Int

    var body: some View {
        LabeledContent(label) {
            Picker(label, selection: $value) {
                ForEach(1...5, id: \.self) { Text("\($0)").tag($0) }
            }
            .pickerStyle(.segmented)
            .frame(width: 190)
        }
    }
}

#Preview {
    TastingEditView(coffee: SampleData.coffee)
        .modelContainer(SampleData.container)
}
