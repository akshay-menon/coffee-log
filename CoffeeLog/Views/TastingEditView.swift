import SwiftData
import SwiftUI

/// Log a new cup (tasting == nil) or edit an existing one.
/// Split into two phases matching the real coffee ritual: Brew (recipe) and Taste (notes + rating).
struct TastingEditView: View {
    private enum Phase: String, CaseIterable, Identifiable {
        case brew = "Brew"
        case taste = "Taste"
        var id: String { rawValue }
    }

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    let coffee: Coffee
    let tasting: Tasting?

    @State private var phase: Phase
    @State private var isAdjustingRecipe = false
    @State private var showingReasoning = false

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
        _phase = State(initialValue: tasting == nil ? .brew : .taste)
        _date = State(initialValue: tasting?.date ?? .now)
        _rating = State(initialValue: tasting?.rating ?? 0)
        _wouldBuyAgain = State(initialValue: tasting?.wouldBuyAgain ?? false)
        _flavorNotes = State(initialValue: tasting?.flavorNotes ?? [])
        _tastingDescription = State(initialValue: tasting?.tastingDescription ?? "")
        _comments = State(initialValue: tasting?.comments ?? "")
        _coachTranscript = State(initialValue: tasting?.coachTranscript)
        _acidity = State(initialValue: tasting?.acidity ?? 0)
        _sweetness = State(initialValue: tasting?.sweetness ?? 0)
        _mouthfeel = State(initialValue: tasting?.mouthfeel ?? 0)
        _bitterness = State(initialValue: tasting?.bitterness ?? 0)

        // A new cup starts from the planned recipe if there's a current one, else the last cup,
        // else the coffee guide's suggested recipe.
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

    private var currentRecipe: RecipeValues {
        RecipeValues(doseGrams: doseGrams, waterGrams: waterGrams, waterTempC: waterTempC,
                     grindSetting: grindSetting, brewSeconds: brewSeconds, inverted: inverted)
    }

    private var reasoningContent: RecipeReasoning? {
        if let plan {
            return RecipeReasoning(
                title: "Today's recipe",
                summary: plan.summary,
                technique: plan.technique,
                reasons: plan.reasons
            )
        }
        if coffee.sortedTastings.isEmpty, let guide = coffee.guide {
            return RecipeReasoning(
                title: "Starting recipe",
                summary: guide.approach,
                technique: guide.recipe.technique,
                reasons: guide.reasons
            )
        }
        return nil
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("Step", selection: $phase.animation(.snappy)) {
                    ForEach(Phase.allCases) { step in
                        Text(step.rawValue).tag(step)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)
                .padding(.vertical, 10)
                .background(Color(.systemGroupedBackground))

                Form {
                    switch phase {
                    case .brew:
                        brewSections
                    case .taste:
                        tasteSections
                    }
                }
            }
            .navigationTitle(tasting == nil ? coffee.displayName : "Edit cup")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save)
                }
            }
            .sheet(isPresented: $showingReasoning) {
                if let reasoning = reasoningContent {
                    RecipeReasoningSheet(reasoning: reasoning)
                }
            }
            .task { await planIfNeeded() }
        }
    }

    // MARK: - Brew phase

    @ViewBuilder
    private var brewSections: some View {
        Section {
            recipeSummaryGrid
                .padding(.vertical, 4)

            if tasting == nil {
                recommendationRow
            }

            DisclosureGroup("Adjust recipe", isExpanded: $isAdjustingRecipe) {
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
            }
        } header: {
            Text("AeroPress recipe")
        }

        if tasting == nil {
            Section {
                Button {
                    withAnimation(.snappy) { phase = .taste }
                } label: {
                    HStack {
                        Text("Ready to taste")
                            .font(.headline)
                        Image(systemName: "arrow.right")
                            .font(.subheadline.weight(.semibold))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            }
        }
    }

    private var recipeSummaryGrid: some View {
        let columns = [
            GridItem(.flexible(), spacing: 8),
            GridItem(.flexible(), spacing: 8),
            GridItem(.flexible(), spacing: 8),
        ]
        return LazyVGrid(columns: columns, spacing: 8) {
            recipeTile("Dose", "\(doseGrams.formatted()) g")
            recipeTile("Water", "\(waterGrams.formatted()) g", detail: ratio)
            recipeTile("Temp", "\(waterTempC.formatted()) °C")
            recipeTile("Time", brewTimeLabel)
            recipeTile("Grind", grindSetting.isEmpty ? "–" : grindSetting)
            recipeTile("Method", inverted ? "Inverted" : "Standard")
        }
    }

    private func recipeTile(_ label: String, _ value: String, detail: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(value)
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                if let detail {
                    Text(detail)
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 10))
    }

    @ViewBuilder
    private var recommendationRow: some View {
        if let reasoning = reasoningContent {
            VStack(alignment: .leading, spacing: 8) {
                Text(reasoning.summary)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                HStack(spacing: 14) {
                    if !reasoning.reasons.isEmpty || !reasoning.technique.isEmpty {
                        Button("Why this recipe?") {
                            showingReasoning = true
                        }
                        .font(.subheadline.weight(.medium))
                        .buttonStyle(.borderless)
                    }
                    if let plan, currentRecipe != RecipeValues(plan) {
                        Button("Reset to suggested") {
                            withAnimation { apply(RecipeValues(plan)) }
                        }
                        .font(.subheadline)
                        .buttonStyle(.borderless)
                    }
                }
            }
            .padding(.vertical, 2)
        } else if isPlanning {
            HStack(spacing: 10) {
                ProgressView()
                    .controlSize(.small)
                Text("Adjusting recipe from your last cup…")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        } else if let planError {
            HStack {
                Text(planError)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Retry") { Task { await planIfNeeded() } }
                    .font(.caption.weight(.medium))
                    .buttonStyle(.borderless)
            }
        }
    }

    // MARK: - Taste phase

    @ViewBuilder
    private var tasteSections: some View {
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

        Section {
            SensoryScoreRow(label: "Acidity", value: $acidity)
            SensoryScoreRow(label: "Sweetness", value: $sweetness)
            SensoryScoreRow(label: "Body", value: $mouthfeel)
            SensoryScoreRow(label: "Bitterness", value: $bitterness)
        } header: {
            Text("Profile")
        } footer: {
            Text("Optional — tap any bar to score 1–5, or tap again to clear.")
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

    // MARK: - Planning & Saving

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

// MARK: - Recipe Reasoning Sheet

private struct RecipeReasoning {
    var title: String
    var summary: String
    var technique: String
    var reasons: [CoffeeGuide.Reason]
}

private struct RecipeReasoningSheet: View {
    let reasoning: RecipeReasoning
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                if !reasoning.summary.isEmpty {
                    Section {
                        Text(reasoning.summary)
                            .padding(.vertical, 2)
                        if !reasoning.technique.trimmingCharacters(in: .whitespaces).isEmpty {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Technique")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.secondary)
                                Text(reasoning.technique)
                                    .font(.subheadline)
                            }
                            .padding(.vertical, 2)
                        }
                    }
                }

                if !reasoning.reasons.isEmpty {
                    Section("Why these settings") {
                        ForEach(reasoning.reasons, id: \.self) { reason in
                            VStack(alignment: .leading, spacing: 3) {
                                Text("\(Text(reason.setting).fontWeight(.semibold))  \(reason.choice)")
                                    .font(.subheadline)
                                Text(reason.why)
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.vertical, 2)
                        }
                    }
                }
            }
            .navigationTitle(reasoning.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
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

#Preview {
    TastingEditView(coffee: SampleData.coffee)
        .modelContainer(SampleData.container)
}
