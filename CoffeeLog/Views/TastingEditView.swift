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
    /// Optional so previews of screens that open this form don't need it.
    @Environment(AppNavigation.self) private var navigation: AppNavigation?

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
    /// Grams of water per gram of coffee. Kept apart from the weights so rounding them doesn't make it drift.
    @State private var ratio: Double
    /// While on, changing the coffee or the water changes the other to match.
    @State private var isRatioFixed: Bool
    @State private var waterTempC: Double
    @State private var grindSetting: String
    @State private var brewSeconds: Int
    @State private var inverted: Bool
    @State private var revealRoasterNotes = false
    @State private var coachTranscript: Data?
    @State private var plan: BrewPlan?
    @State private var isPlanning = false
    @State private var planError: String?
    @State private var showingKeyAlert = false
    @State private var showingSettings = false
    /// The recipe the form was filled with, so a plan that arrives later only replaces it if untouched.
    @State private var filledRecipe: RecipeValues

    private static let fixesRatioKey = "fixesBrewRatio"
    private static let adjustPanelHeight: CGFloat = 470
    private static let doseRange = 5.0...40.0
    private static let waterRange = 50.0...500.0
    private static let ratioRange = 4.0...25.0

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
        _ratio = State(initialValue: values.ratio)
        // Editing a logged cup corrects what was actually used, so there each weight starts independent.
        let prefersFixedRatio = UserDefaults.standard.object(forKey: Self.fixesRatioKey) as? Bool ?? true
        _isRatioFixed = State(initialValue: tasting == nil && prefersFixedRatio)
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
            wheel: CoffeeTastersWheel.categories,
            vocabulary: FlavorWheel.categories.map { ($0.name, $0.notes) }
        )
    }

    private var ratioLabel: String {
        guard ratio > 0 else { return "–" }
        return "1:" + ratio.formatted(.number.precision(.fractionLength(0...1)))
    }

    private var brewTimeLabel: String {
        String(format: "%d:%02d", brewSeconds / 60, brewSeconds % 60)
    }

    private var currentRecipe: RecipeValues {
        RecipeValues(doseGrams: doseGrams, waterGrams: waterGrams, waterTempC: waterTempC,
                     grindSetting: grindSetting, brewSeconds: brewSeconds, inverted: inverted)
    }

    /// The recipe that `reasoningContent` describes.
    private var suggestedRecipe: RecipeValues? {
        if let plan { return RecipeValues(plan) }
        if coffee.sortedTastings.isEmpty, let guide = coffee.guide { return RecipeValues(guide.recipe) }
        return nil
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
            // The recipe stays undimmed behind the adjust panel, so a tap on it closes the panel
            // instead of reaching the form.
            .overlay {
                if isAdjustingRecipe {
                    Color.clear
                        .contentShape(Rectangle())
                        .onTapGesture { isAdjustingRecipe = false }
                        .accessibilityHidden(true)
                }
            }
            .animation(.snappy, value: isAdjustingRecipe)
            .navigationTitle(tasting == nil ? coffee.displayName : "Edit cup")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .disabled(isAdjustingRecipe)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save)
                        .disabled(isAdjustingRecipe)
                }
            }
            .sheet(isPresented: $isAdjustingRecipe) { adjustPanel }
            .sheet(isPresented: $showingReasoning) {
                if let reasoning = reasoningContent {
                    RecipeReasoningSheet(reasoning: reasoning)
                }
            }
            .sheet(isPresented: $showingSettings) { SettingsView() }
            .alert("Add your API key", isPresented: $showingKeyAlert) {
                Button("Open Settings") { showingSettings = true }
                Button("Not now", role: .cancel) {}
            } message: {
                Text("Claude needs your Anthropic API key to work out a recipe from your past cups.")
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
                    .opacity(behindPanelOpacity)
            }

            recipeActions
                .opacity(behindPanelOpacity)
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
                .opacity(behindPanelOpacity)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            }
        }
    }

    /// What the adjust panel covers fades out while it's up, so it doesn't show through.
    private var behindPanelOpacity: Double { isAdjustingRecipe ? 0 : 1 }

    /// The recipe controls, in a panel short enough to leave the recipe tiles in view above it.
    private var adjustPanel: some View {
        NavigationStack {
            Form {
                ratioRow
                weightStepper("Dose", value: "\(doseGrams.formatted()) g") { amounts(steppingDoseUp: $0) }
                weightStepper("Water", value: "\(waterGrams.formatted()) g") { amounts(steppingWaterUp: $0) }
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
            .contentMargins(.top, 8, for: .scrollContent)
            .navigationTitle("Adjust recipe")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { isAdjustingRecipe = false }
                }
            }
        }
        .presentationDetents([.height(Self.adjustPanelHeight), .large])
        .presentationBackgroundInteraction(.enabled(upThrough: .height(Self.adjustPanelHeight)))
        .presentationDragIndicator(.visible)
    }

    // MARK: Coffee, water and ratio

    private struct Amounts {
        var dose: Double
        var water: Double
        var ratio: Double
    }

    /// The ratio, with a lock that ties the coffee and water together at that ratio.
    private var ratioRow: some View {
        amountStepper { amounts(steppingRatioUp: $0) } label: {
            LabeledContent("Ratio") {
                HStack(spacing: 8) {
                    Text(ratioLabel)
                    ratioLock
                }
            }
        }
        // The stepper reads as one element, which hides the lock from VoiceOver, so offer it as an action.
        .accessibilityAction(named: isRatioFixed ? "Unlock ratio" : "Lock ratio") { isRatioFixed.toggle() }
        .accessibilityHint(isRatioFixed ? "Locked: coffee and water change together" : "Unlocked")
        .sensoryFeedback(.impact(weight: .light), trigger: isRatioFixed)
        .onChange(of: isRatioFixed) { _, isFixed in
            if tasting == nil { UserDefaults.standard.set(isFixed, forKey: Self.fixesRatioKey) }
        }
    }

    private var ratioLock: some View {
        Button {
            withAnimation(.snappy) { isRatioFixed.toggle() }
        } label: {
            Image(systemName: isRatioFixed ? "lock.fill" : "lock.open")
                .font(.footnote.weight(.semibold))
                .contentTransition(.symbolEffect(.replace))
                .foregroundStyle(isRatioFixed ? Color.accentColor : Color.secondary)
                .frame(width: 28, height: 28)
                .background(isRatioFixed ? Color.accentColor.opacity(0.18) : .clear, in: Circle())
                .contentShape(Rectangle().inset(by: -8))
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(isRatioFixed ? "Unlock ratio" : "Lock ratio")
    }

    private func weightStepper(_ label: String, value: String, change: (_ up: Bool) -> Amounts?) -> some View {
        amountStepper(change: change) { LabeledContent(label, value: value) }
    }

    /// A stepper whose buttons turn off when the change would take the coffee or water out of range.
    private func amountStepper(
        change: (_ up: Bool) -> Amounts?, @ViewBuilder label: () -> some View
    ) -> some View {
        let up = change(true)
        let down = change(false)
        return Stepper(
            label: label,
            onIncrement: up.map { amounts in { set(amounts) } },
            onDecrement: down.map { amounts in { set(amounts) } }
        )
    }

    private func set(_ amounts: Amounts) {
        doseGrams = amounts.dose
        waterGrams = amounts.water
        ratio = amounts.ratio
    }

    private func amounts(steppingDoseUp up: Bool) -> Amounts? {
        let dose = Self.nextMultiple(of: 0.5, from: doseGrams, up: up)
        guard Self.doseRange.contains(dose) else { return nil }
        guard isRatioFixed else { return Amounts(dose: dose, water: waterGrams, ratio: waterGrams / dose) }
        let water = (dose * ratio).rounded()
        return Self.waterRange.contains(water) ? Amounts(dose: dose, water: water, ratio: ratio) : nil
    }

    private func amounts(steppingWaterUp up: Bool) -> Amounts? {
        let water = Self.nextMultiple(of: 5, from: waterGrams, up: up)
        guard Self.waterRange.contains(water) else { return nil }
        guard isRatioFixed, ratio > 0 else {
            return Amounts(dose: doseGrams, water: water, ratio: doseGrams > 0 ? water / doseGrams : 0)
        }
        // Scales read to 0.1 g.
        let dose = (water / ratio * 10).rounded() / 10
        return Self.doseRange.contains(dose) ? Amounts(dose: dose, water: water, ratio: ratio) : nil
    }

    /// A new ratio keeps the coffee and changes the water.
    private func amounts(steppingRatioUp up: Bool) -> Amounts? {
        let newRatio = Self.nextMultiple(of: 0.5, from: ratio, up: up)
        let water = (doseGrams * newRatio).rounded()
        guard Self.ratioRange.contains(newRatio), Self.waterRange.contains(water) else { return nil }
        return Amounts(dose: doseGrams, water: water, ratio: newRatio)
    }

    /// The next multiple of `step` above or below `value`, so 13.3 g steps to 13.5 g rather than 13.8 g.
    private static func nextMultiple(of step: Double, from value: Double, up: Bool) -> Double {
        let steps = value / step
        return (up ? (steps + 0.001).rounded(.down) + 1 : (steps - 0.001).rounded(.up) - 1) * step
    }

    private var recipeSummaryGrid: some View {
        let columns = [
            GridItem(.flexible(), spacing: 8),
            GridItem(.flexible(), spacing: 8),
            GridItem(.flexible(), spacing: 8),
        ]
        return LazyVGrid(columns: columns, spacing: 8) {
            recipeTile("Dose", "\(doseGrams.formatted()) g")
            recipeTile("Water", "\(waterGrams.formatted()) g", detail: ratioLabel)
            recipeTile("Temp", "\(waterTempC.formatted()) °C")
            recipeTile("Time", brewTimeLabel)
            recipeTile("Grind", grindSetting.isEmpty ? "–" : grindSetting)
            recipeTile("Method", inverted ? "Inverted" : "Standard")
        }
    }

    /// Tapping any tile opens the adjust panel.
    private func recipeTile(_ label: String, _ value: String, detail: String? = nil) -> some View {
        Button {
            isAdjustingRecipe = true
        } label: {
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
            .contentShape(RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens Adjust recipe")
    }

    @ViewBuilder
    private var recommendationRow: some View {
        if let reasoning = reasoningContent {
            let adjustedFrom = suggestedRecipe.flatMap { $0 == currentRecipe ? nil : $0 }
            VStack(alignment: .leading, spacing: 8) {
                // The text below keeps describing the original suggestion, so say when the recipe has moved on.
                if adjustedFrom != nil {
                    Text("Adjusted from the suggestion")
                        .font(.subheadline.weight(.semibold))
                }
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
                    if let adjustedFrom {
                        Button("Reset to suggested") {
                            withAnimation { apply(adjustedFrom) }
                        }
                        .font(.subheadline)
                        .buttonStyle(.borderless)
                    }
                }
            }
            .padding(.vertical, 2)
        }
    }

    /// The two ways to change the recipe: have Claude work out a new one from earlier cups, or do it by hand.
    private var recipeActions: some View {
        VStack(alignment: .leading, spacing: 10) {
            if tasting == nil, !coffee.sortedTastings.isEmpty {
                if let planError {
                    Text(planError)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Button(action: regenerate) {
                    HStack(spacing: 8) {
                        if isPlanning {
                            ProgressView().controlSize(.small)
                            Text("Working it out from your past cups…")
                        } else {
                            Image(systemName: "arrow.clockwise")
                            Text("Regenerate from past cups")
                        }
                    }
                    .font(.subheadline.weight(.medium))
                    .frame(maxWidth: .infinity, minHeight: 32)
                }
                .buttonStyle(.bordered)
                .disabled(isPlanning)
            }
            Button {
                isAdjustingRecipe = true
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "slider.horizontal.3")
                    Text("Adjust recipe")
                }
                .font(.subheadline.weight(.medium))
                .frame(maxWidth: .infinity, minHeight: 32)
            }
            .buttonStyle(.bordered)
        }
        .padding(.vertical, 2)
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

    /// Plans the recipe when the form opens, unless there's already a plan made from the current cups.
    private func planIfNeeded() async {
        guard tasting == nil, plan == nil, !coffee.sortedTastings.isEmpty, APIKeyStore.current != nil else { return }
        await makePlan(ifUnchangedFrom: filledRecipe)
    }

    private func regenerate() {
        guard APIKeyStore.current != nil else {
            showingKeyAlert = true
            return
        }
        // They asked for a new recipe, so it replaces whatever is filled in now.
        let recipe = currentRecipe
        Task { await makePlan(ifUnchangedFrom: recipe) }
    }

    /// Gets a new plan from Claude and fills it in, unless the recipe was changed by hand while waiting.
    private func makePlan(ifUnchangedFrom recipe: RecipeValues) async {
        guard !isPlanning else { return }
        isPlanning = true
        planError = nil
        defer { isPlanning = false }
        do {
            let newPlan = try await BrewPlanGenerator.generate(for: coffee, replacing: plan)
            coffee.setBrewPlan(newPlan)
            withAnimation {
                plan = newPlan
                if currentRecipe == recipe { apply(RecipeValues(newPlan)) }
            }
        } catch {
            planError = error.localizedDescription
        }
    }

    private func apply(_ values: RecipeValues) {
        doseGrams = values.doseGrams
        waterGrams = values.waterGrams
        ratio = values.ratio
        waterTempC = values.waterTempC
        grindSetting = values.grindSetting
        brewSeconds = values.brewSeconds
        inverted = values.inverted
        filledRecipe = values
    }

    private func save() {
        let cupNumber = (coffee.tastings?.count ?? 0) + 1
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
        // Autosave can lag by several seconds, and a cup we confirm as logged mustn't be lost if the app is killed.
        try? context.save()
        dismiss()
        if tasting == nil {
            navigation?.cupLogged(LoggedCup(
                itemName: coffee.displayName, cupNumber: cupNumber,
                rating: target.rating, notes: target.flavorNotes
            ))
        }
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

    var ratio: Double { doseGrams > 0 ? waterGrams / doseGrams : 0 }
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
