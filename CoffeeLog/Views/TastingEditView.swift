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
    private let lastCup: Tasting?
    private let recipeDate: Date?

    @State private var phase: Phase
    @FocusState private var editingGrind: Bool
    @State private var showingReasoning = false
    @State private var lastCupExpanded = false
    @State private var stepsExpanded = true
    @Environment(\.dynamicTypeSize) private var type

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
    @State private var guideLoader: CoffeeGuideLoader
    @State private var plan: BrewPlan?
    @State private var isPlanning = false
    @State private var planError: String?
    @State private var showingKeyAlert = false
    @State private var showingSettings = false
    /// The recipe the form was filled with, so a plan that arrives later only replaces it if untouched.
    @State private var filledRecipe: RecipeValues

    private static let fixesRatioKey = "fixesBrewRatio"
    private static let doseRange = 5.0...40.0
    private static let waterRange = 50.0...500.0
    private static let ratioRange = 4.0...25.0

    init(coffee: Coffee, tasting: Tasting? = nil, repeating source: Tasting? = nil,
         guideLoader: CoffeeGuideLoader? = nil) {
        _guideLoader = State(initialValue: guideLoader ?? CoffeeGuideLoader())
        self.coffee = coffee
        self.tasting = tasting
        // A repeat is a fresh log. Only its recipe comes from the original cup.
        recipeDate = source?.date
        let shouldPlan = tasting == nil && source == nil
        lastCup = shouldPlan ? coffee.latestTasting : nil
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
        let savedPlan = shouldPlan ? coffee.currentBrewPlan : nil
        var values: RecipeValues
        if let original = tasting ?? source {
            values = RecipeValues(original)
        } else if let savedPlan {
            values = RecipeValues(savedPlan)
        } else if let last = lastCup {
            values = RecipeValues(last)
        } else if let suggested = coffee.guide?.recipe {
            values = RecipeValues(suggested)
        } else {
            values = RecipeValues()
        }
        // Keep old logs intact, but don't prefill an impossible setting on a new cup.
        if tasting == nil, OdeDial.matches(BrewingGear.grinder), !OdeDial.settings.contains(values.grindSetting) {
            values.grindSetting = ""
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
        if lastCup == nil && tasting == nil && recipeDate == nil, let guide = coffee.guide { return RecipeValues(guide.recipe) }
        return nil
    }

    private var experiment: BrewPlan? {
        guard let lastCup else { return nil }
        return plan?.alternative(lastRating: lastCup.rating)
    }

    private var reasoningContent: RecipeReasoning? {
        if let plan {
            return RecipeReasoning(
                title: "Today's recipe",
                aim: plan.brief?.nextBrew,
                summary: plan.summary,
                technique: plan.technique,
                reasons: plan.reasons, sources: plan.sources ?? []
            )
        }
        if lastCup == nil && tasting == nil && recipeDate == nil, let guide = coffee.guide {
            return RecipeReasoning(
                title: "Starting recipe",
                aim: guide.brewAim,
                summary: guide.approach,
                technique: guide.recipe.technique,
                reasons: guide.reasons, sources: guide.sources ?? []
            )
        }
        return nil
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    Text(tasting == nil ? coffee.displayName : "Edit cup")
                        .font(.title.bold())
                        .tracking(-0.9)
                        .accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 0)
                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                            .font(.title3.weight(.medium))
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Close without saving")
                }
                .padding(.leading, 16)
                .padding(.trailing, 6)
                .padding(.vertical, 8)

                HStack(spacing: 0) {
                    ForEach(Phase.allCases) { step in
                        let selected = phase == step
                        Button { phase = step } label: {
                            Text(step.rawValue)
                                .font(.headline)
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .foregroundStyle(selected ? Color.black : Color.primary)
                                .background(selected ? coffee.printStyle.color : Color.paper, ignoresSafeAreaEdges: [])
                                .overlay(alignment: .bottom) {
                                    if selected { Rectangle().fill(.black).frame(height: 3) }
                                }
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }
                Divider()
                if phase == .brew {
                    ScrollView {
                        brewSections
                    }
                    .scrollDismissesKeyboard(.interactively)
                } else {
                    PrintList {
                        tasteSections
                    }
                }
                footer
            }
            .background(Color.paper.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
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
            .onChange(of: coffee.guideData) {
                guard tasting == nil, recipeDate == nil, lastCup == nil, currentRecipe == filledRecipe,
                      let recipe = coffee.guide?.recipe else { return }
                apply(RecipeValues(recipe))
            }
        }
        .printTheme(coffee.printStyle)
    }

    // MARK: - Brew phase

    private var brewSections: some View {
        VStack(alignment: .leading, spacing: 0) {
            let last = lastCup
            let showGuidance = tasting == nil && (last != nil || reasoningContent != nil)
            if let recipeDate {
                HStack {
                    Text("Recipe from").printCaption()
                    Spacer()
                    Text(recipeDate, format: .dateTime.day().month().year().hour().minute())
                        .font(.subheadline.weight(.semibold))
                }
                .padding(14)
                .foregroundStyle(.black)
                .background(coffee.printStyle.color)
                .padding([.horizontal, .top], 16)
            } else if showGuidance {
                recipeGuidance(last: last)
                    .padding(.horizontal, 16)
                    .padding(.top, 14)
            } else {
                brewBagDetails
                if tasting == nil, guideLoader.isGenerating {
                    ProgressView("Updating your starting recipe…")
                        .padding(.horizontal, 16)
                } else if tasting == nil, let message = guideLoader.errorMessage {
                    Text(message).font(.footnote).padding(.horizontal, 16)
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("AeroPress").font(.headline)
                    Spacer()
                    Picker("Orientation", selection: $inverted) {
                        Text("Upright").tag(false)
                        Text("Inverted").tag(true)
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .frame(minHeight: 44)
                }
                recipeSummaryGrid
                grindControl
                Divider()

                if tasting == nil {
                    brewSteps
                    if showGuidance || recipeDate != nil { brewBagDetails.padding(.top, 10) }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
    }

    @ViewBuilder
    private var grindControl: some View {
        let original = tasting?.grindSetting ?? ""
        if OdeDial.matches(BrewingGear.grinder), original.isEmpty || OdeDial.settings.contains(original) {
            HStack {
                Text("Grind").font(.body.weight(.medium))
                Picker("Grind setting", selection: $grindSetting) {
                    Text("Set grind").tag("")
                    ForEach(OdeDial.settings, id: \.self) { position in
                        Text(OdeDial.label(position)).tag(position)
                    }
                }
                .pickerStyle(.menu)
                .labelsHidden()
                .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .frame(minHeight: 44)
        } else {
            HStack {
                Text("Grind").font(.body.weight(.medium))
                TextField("Set grind", text: $grindSetting)
                    .accessibilityLabel("Grind setting")
                    .multilineTextAlignment(.trailing)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .focused($editingGrind)
                    .submitLabel(.done)
                    .onSubmit { editingGrind = false }
                Image(systemName: "pencil")
                    .foregroundStyle(.tint)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
            .onTapGesture { editingGrind = true }
        }
    }

    private var brewBagDetails: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(coffee.printStyle.serial)
                Spacer()
                Text(coffee.roaster).multilineTextAlignment(.trailing)
            }
            .printCaption()
            if tasting != nil {
                Text(coffee.displayName)
                    .font(.largeTitle.bold()).tracking(-1.3)
            }
            Text([coffee.origin, coffee.process.label].filter { !$0.isEmpty }.joined(separator: " · "))
                .font(.subheadline)
        }
        .foregroundStyle(.black)
        .padding(16)
        .background(coffee.printStyle.color)
    }

    private var footer: some View {
        HStack(spacing: 10) {
            if phase == .brew {
                Button(action: save) {
                    Text("Save")
                        .font(.headline)
                        .padding(.horizontal, 22)
                        .frame(minHeight: 52)
                        .overlay {
                            RoundedRectangle(cornerRadius: 13, style: .continuous)
                                .strokeBorder(Color.primary, lineWidth: 1.25)
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint("Saves the cup with its current recipe and tasting notes")
                Button { phase = .taste } label: {
                    footerLabel("Taste", icon: "arrow.right")
                }
                .buttonStyle(.plain)
            } else {
                Button(action: save) {
                    footerLabel(tasting == nil ? "Save cup" : "Save changes", icon: "checkmark")
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(Color.paper)
    }

    private func footerLabel(_ title: String, icon: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Image(systemName: icon).accessibilityHidden(true)
        }
        .font(.headline)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, minHeight: 52)
        .foregroundStyle(Color.paper)
        .background(Color.primary, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
        .contentShape(Rectangle())
    }

    private var brewSteps: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                stepsExpanded.toggle()
            } label: {
                HStack {
                    Image(systemName: stepsExpanded ? "chevron.down" : "chevron.right")
                    Text("Brew steps").printCaption()
                    Spacer()
                    Text(brewTimeLabel).monospacedDigit()
                }
                .font(.subheadline.bold())
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(stepsExpanded ? "Expanded" : "Collapsed")
            if stepsExpanded {
                brewStep("01", "Add \(doseGrams.formatted()) g of coffee")
                brewStep("02", "Pour \(waterGrams.formatted()) g of water at \(waterTempC.formatted()) °C")
                if let technique = reasoningContent?.technique, !technique.isEmpty,
                   suggestedRecipe == currentRecipe || experiment.map({ RecipeValues($0) }) == currentRecipe {
                    brewStep("03", technique)
                    brewStep("04", "Finish pressing by \(brewTimeLabel)")
                } else {
                    brewStep("03", "Finish pressing by \(brewTimeLabel)")
                }
            }
        }
    }

    private func brewStep(_ number: String, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(number).printCaption()
            Spacer()
            Text(text).multilineTextAlignment(.trailing)
        }
        .font(.subheadline)
        .accessibilityElement(children: .combine)
    }

    // MARK: Coffee, water and ratio

    private struct Amounts {
        var dose: Double
        var water: Double
        var ratio: Double
    }

    /// The ratio, with a lock that ties the coffee and water together at that ratio.
    private var ratioRow: some View {
        let layout = type >= .xxLarge ? AnyLayout(VStackLayout(spacing: 0))
                                      : AnyLayout(HStackLayout(spacing: 1))
        return layout {
            HStack(spacing: 4) {
                Text("Ratio").printCaption()
                ratioLock
            }
            .padding(.leading, 10)
            .frame(maxWidth: .infinity, alignment: .leading)

            recipeControls("Ratio", ratioLabel,
                           down: amounts(steppingRatioUp: false).map { a in { set(a) } },
                           up: amounts(steppingRatioUp: true).map { a in { set(a) } })
        }
        .padding(.vertical, 3)
        .background(Color.paper)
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
                .foregroundStyle(isRatioFixed ? Color.black : Color.secondary)
                .frame(width: 32, height: 32)
                .background(isRatioFixed ? coffee.printStyle.color : Color.primary.opacity(0.08),
                            in: RoundedRectangle(cornerRadius: 9))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(isRatioFixed ? "Unlock ratio" : "Lock ratio")
        .accessibilityHint(isRatioFixed ? "Coffee and water change together" : "Coffee and water change independently")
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
        let columns = Array(repeating: GridItem(.flexible(), spacing: 1),
                            count: type >= .xxLarge ? 1 : 2)
        return VStack(spacing: 1) {
            ratioRow
            LazyVGrid(columns: columns, spacing: 1) {
                amountTile("Coffee", "\(doseGrams.formatted()) g") { amounts(steppingDoseUp: $0) }
                amountTile("Water", "\(waterGrams.formatted()) g") { amounts(steppingWaterUp: $0) }
                recipeTile("Temp", "\(waterTempC.formatted()) °C",
                           down: waterTempC > 70 ? { waterTempC -= 1 } : nil,
                           up: waterTempC < 100 ? { waterTempC += 1 } : nil)
                recipeTile("Time", brewTimeLabel,
                           down: brewSeconds > 15 ? { brewSeconds = max(15, brewSeconds - 15) } : nil,
                           up: brewSeconds < 600 ? { brewSeconds = min(600, brewSeconds + 15) } : nil)
            }
        }
        .padding(1)
        .background(Color.primary)
    }

    private func amountTile(_ title: String, _ value: String, change: (Bool) -> Amounts?) -> some View {
        recipeTile(title, value, down: change(false).map { a in { set(a) } },
                   up: change(true).map { a in { set(a) } })
    }

    private func recipeTile(_ title: String, _ value: String, down: (() -> Void)?, up: (() -> Void)?) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).printCaption().padding(.horizontal, 10).padding(.top, 8)
            recipeControls(title, value, down: down, up: up)
        }
        .background(Color.paper)
    }

    private func recipeControls(_ title: String, _ value: String, down: (() -> Void)?, up: (() -> Void)?) -> some View {
        HStack(spacing: 0) {
            changeButton("minus", label: "Decrease \(title)", action: down)
            Text(value)
                .font(.body.bold().monospacedDigit())
                .frame(maxWidth: .infinity, minHeight: 44)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityLabel("\(title), \(value)")
            changeButton("plus", label: "Increase \(title)", action: up)
        }
        .buttonStyle(.plain)
    }

    private func changeButton(_ icon: String, label: String, action: (() -> Void)?) -> some View {
        Button {
            action?()
        } label: {
            Image(systemName: icon)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(label)
        .disabled(action == nil)
    }

    private func recipeGuidance(last: Tasting?) -> some View {
        let suggestion = suggestedRecipe
        let alternative = experiment
        let tryingExperiment = alternative.map { RecipeValues($0) == currentRecipe } ?? false
        let adjusted = suggestion.map { $0 != currentRecipe } ?? false
        return VStack(alignment: .leading, spacing: 8) {
            if let last {
                lastCupNotes(last)
                Rectangle().frame(height: 1)
            }

            if let reasoning = reasoningContent {
                HStack {
                    Text(last == nil ? "Starting recipe" : (tryingExperiment ? "Recommended" : "Next brew"))
                        .printCaption()
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                    if !reasoning.summary.isEmpty || !reasoning.reasons.isEmpty || !reasoning.technique.isEmpty {
                        Button { showingReasoning = true } label: {
                            HStack(spacing: 4) {
                                Text("Why this recipe?")
                                Image(systemName: "chevron.right").font(.caption.bold())
                            }
                            .font(.subheadline.weight(.semibold))
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                        }
                    }
                }
                .padding(.vertical, -4)
                if let last, let suggestion {
                    let changes = suggestion.changes(from: last)
                    if changes.isEmpty {
                        Text("Keep the same recipe").font(.title3.bold())
                    } else {
                        RecipeComparison(changes: changes)
                    }
                }
                if let aim = reasoning.compactAim {
                    Text(aim).font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let alternative, let suggestion, let test = alternative.experiment,
                   !adjusted || tryingExperiment {
                    experimentButton(alternative, test: test, suggestion: suggestion, selected: tryingExperiment)
                } else if adjusted, let suggestion {
                    Button {
                        withAnimation { apply(suggestion) }
                    } label: {
                        HStack {
                            Text("Recipe edited")
                            Spacer()
                            Text("Reset to suggested").underline()
                        }
                        .frame(minHeight: 44)
                        .font(.subheadline.weight(.semibold))
                        .contentShape(Rectangle())
                    }
                    .accessibilityLabel("Reset to suggested")
                }
            } else if let last, !isPlanning {
                Text("Next brew").printCaption()
                Text(currentRecipe == RecipeValues(last) ? "Using your last recipe" : "Using your edits")
                    .font(.title3.bold())
            }

            if last != nil {
                if let planError {
                    Text(planError).font(.footnote)
                }
                Button(action: regenerate) {
                    HStack(spacing: 8) {
                        if isPlanning {
                            ProgressView().tint(coffee.printStyle.color)
                            Text("Planning your brew…")
                        } else {
                            Image(systemName: "arrow.clockwise")
                                .foregroundStyle(coffee.printStyle.color)
                            Text("Regenerate recipe")
                        }
                    }
                    .font(.headline)
                    .foregroundStyle(.white)
                    .padding(8)
                    .frame(maxWidth: .infinity, minHeight: 46)
                    .background(.black, in: RoundedRectangle(cornerRadius: 12))
                }
                .disabled(isPlanning)
            }
        }
        .buttonStyle(.plain)
        .foregroundStyle(.black)
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(coffee.printStyle.color)
    }

    private func experimentButton(_ alternative: BrewPlan, test: BrewExperiment,
                                  suggestion: RecipeValues, selected: Bool) -> some View {
        let variant = RecipeValues(alternative)
        let change = test.change.seconds == 0
            ? "\(suggestion.waterTempC.formatted()) → \(variant.waterTempC.formatted()) °C"
            : "\(suggestion.time) → \(variant.time)"
        return Button {
            withAnimation(.snappy) { apply(selected ? suggestion : variant) }
        } label: {
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text(selected ? "Trying this change" : "Experiment").printCaption()
                    Spacer()
                    Text(change).monospacedDigit().bold().layoutPriority(1)
                }
                Text(test.aim).fixedSize(horizontal: false, vertical: true)
                Label(selected ? "Use recommended recipe" : "Try this change",
                      systemImage: selected ? "arrow.uturn.backward" : "arrow.right")
                    .fontWeight(.semibold)
                    .padding(.top, 3)
            }
            .font(.subheadline)
            .multilineTextAlignment(.leading)
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.white.opacity(selected ? 0.65 : 0.35))
            .contentShape(Rectangle())
        }
        .disabled(isPlanning)
    }

    private func lastCupNotes(_ last: Tasting) -> some View {
        let notes = [last.comments, last.tastingDescription]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        return Button {
            withAnimation { lastCupExpanded.toggle() }
        } label: {
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text("Last cup").printCaption()
                    Spacer()
                    if last.rating > 0 {
                        Text("\(Image(systemName: "star.fill")) \(Double(last.rating), specifier: "%.1f")")
                            .font(.subheadline.bold())
                            .accessibilityLabel("Rated \(last.rating) out of 5")
                    }
                    Image(systemName: lastCupExpanded ? "chevron.up" : "chevron.down")
                        .font(.caption.bold()).accessibilityHidden(true)
                }
                if lastCupExpanded {
                    ForEach(notes.indices, id: \.self) { i in
                        Text("“\(notes[i])”").font(.body.weight(.medium))
                    }
                    if !last.flavorNotes.isEmpty {
                        Text(last.flavorNotes.joined(separator: " · ")).font(.subheadline.weight(.medium))
                    }
                    Text(RecipeValues(last).description).font(.subheadline.monospacedDigit())
                } else if let verdict = BrewBrief.concise(plan?.brief?.lastCup, limit: 50)
                            ?? BrewBrief.concise(notes.first, limit: 50) {
                    Text(verdict).font(.body.weight(.medium))
                } else if !last.flavorNotes.isEmpty {
                    let flavors = last.flavorNotes
                    let shown = flavors.prefix(2).joined(separator: " · ")
                    Text(flavors.count > 2 ? "\(shown) +\(flavors.count - 2)" : shown)
                        .font(.subheadline.weight(.medium))
                        .lineLimit(2)
                } else if !notes.isEmpty {
                    Text("View tasting notes").font(.subheadline)
                } else {
                    Text("View previous recipe").font(.subheadline)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .multilineTextAlignment(.leading)
            .contentShape(Rectangle())
        }
        .accessibilityHint(lastCupExpanded ? "Hide last recipe" : "Show last recipe and full notes")
    }

    // MARK: - Taste phase

    @ViewBuilder
    private var tasteSections: some View {
        Section {
            VoiceNotesInput(
                description: $tastingDescription,
                notes: $flavorNotes,
                coachContext: { coachContext },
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
                    Button {
                        withAnimation { revealRoasterNotes = true }
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "eye")
                            VStack(alignment: .leading, spacing: 3) {
                                Text("Compare with roaster's notes")
                                    .font(.subheadline.weight(.semibold))
                                Text("Find your own notes first, then compare.")
                                    .font(.footnote)
                                    .foregroundStyle(Color.secondaryInk)
                            }
                        }
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
                }
            }
        }

        Section {
            VStack(spacing: 4) {
                SensoryScoreRow(label: "Acidity", value: $acidity)
                SensoryScoreRow(label: "Sweetness", value: $sweetness)
                SensoryScoreRow(label: "Body", value: $mouthfeel)
                SensoryScoreRow(label: "Bitterness", value: $bitterness)
            }
            .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 4, trailing: 16))
        } header: {
            PrintHeading("Profile")
        } footer: {
            Text("Optional — tap any bar to score 1–5, or tap again to clear.")
                .font(.footnote)
                .foregroundStyle(Color.secondaryInk)
        }

        Section {
            VStack(alignment: .leading, spacing: 4) {
                Text("Rating · optional").printCaption()
                RatingView(rating: $rating)
            }
            Toggle("Would buy again", isOn: $wouldBuyAgain)
            DatePicker("Date", selection: $date, in: ...Date.now)
        }

        Section {
            VStack(alignment: .leading, spacing: 10) {
                Text("Comments · optional").printCaption()
                TextField("Add a comment", text: $comments, axis: .vertical)
                    .lineLimit(2...8)
                    .padding(10)
                    .border(Color.primary)
            }
            .padding(.vertical, 4)
        }
    }

    // MARK: - Planning & Saving

    /// Plans the recipe when the form opens, unless there's already a plan made from the current cups.
    private func planIfNeeded() async {
        guard tasting == nil, recipeDate == nil else { return }
        guard let last = lastCup else {
            // Home can open a first brew without visiting the coffee's Guide page.
            if coffee.guide == nil { await guideLoader.prepare(coffee) }
            return
        }
        if plan != nil { coffee.upgradeVerifiedPlanBasis() }
        guard let saved = plan else {
            await makePlan(ifUnchangedFrom: filledRecipe, automatic: true)
            return
        }
        // A legacy plan can be used immediately. Only fill in its missing display text.
        guard saved.brief == nil,
              saved.summary.count > 76 || last.comments.count > 50 || last.tastingDescription.count > 50,
              let brief = try? await BrewPlanGenerator.summarize(saved, last: last),
              !Task.isCancelled, !isPlanning, plan == saved, coffee.currentBrewPlan == saved else { return }
        var updated = saved
        updated.brief = brief
        guard updated.validated(for: BrewingGear.grinder) != nil else { return }
        coffee.setBrewPlan(updated, verifiedBasis: coffee.brewPlanBasis)
        // Persist before the user can close the flow and quit, even without logging a cup.
        try? context.save()
        plan = updated
    }

    private func regenerate() {
        // They asked for a new recipe, so it replaces whatever is filled in now.
        let recipe = currentRecipe
        Task { await makePlan(ifUnchangedFrom: recipe) }
    }

    /// Gets a new plan from Claude and fills it in, unless the recipe was changed by hand while waiting.
    private func makePlan(ifUnchangedFrom recipe: RecipeValues, automatic: Bool = false) async {
        guard !isPlanning else { return }
        isPlanning = true
        planError = nil
        defer { isPlanning = false }
        do {
            let basis = coffee.brewPlanSourceDescription
            let newPlan = try await BrewPlanGenerator.generate(for: coffee, replacing: plan)
            guard !Task.isCancelled, coffee.modelContext != nil, coffee.brewPlanSourceDescription == basis else { return }
            coffee.setBrewPlan(newPlan, verifiedBasis: basis)
            try? context.save()
            withAnimation {
                plan = newPlan
                if currentRecipe == recipe { apply(RecipeValues(newPlan)) }
            }
        } catch ClaudeError.missingKey {
            if !automatic { showingKeyAlert = true }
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
                rating: target.rating, notes: target.flavorNotes, printNumber: coffee.printStyle.number
            ))
        }
    }
}

private struct RecipeComparison: View {
    let changes: [RecipeValues.Change]

    var body: some View {
        ViewThatFits(in: .horizontal) {
            if changes.count > 1 {
                HStack(alignment: .top, spacing: 12) {
                    ForEach(changes, id: \.setting) { change in
                        VStack(alignment: .leading, spacing: 3) {
                            Text(change.setting).printCaption()
                            Text(change.label).font(.subheadline.bold().monospacedDigit())
                        }
                        .fixedSize()
                        .accessibilityElement(children: .combine)
                        if change.setting != changes.last?.setting { Spacer(minLength: 0) }
                    }
                }
            }
            VStack(alignment: .leading, spacing: 4) {
                ForEach(changes, id: \.setting) { change in
                    ViewThatFits(in: .horizontal) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(change.label)
                            Spacer()
                            Text(change.setting).printCaption()
                        }
                        VStack(alignment: .leading) {
                            Text(change.setting).printCaption()
                            Text(change.label)
                        }
                    }
                    .font(changes.count == 1 ? .title2.bold() : .body.bold())
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }
}

// MARK: - Recipe Reasoning Sheet

private struct RecipeReasoning {
    var title: String
    var aim: String?
    var summary: String
    var technique: String
    var reasons: [CoffeeGuide.Reason]
    var sources: [BrewReference]

    var compactAim: String? {
        BrewBrief.concise(aim, limit: 76)
            ?? BrewBrief.concise(summary, limit: 76)
            ?? reasons.lazy.compactMap { BrewBrief.concise($0.why, limit: 76) }.first
    }
}

private struct RecipeReasoningSheet: View {
    let reasoning: RecipeReasoning
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            PrintList {
                if !reasoning.summary.isEmpty {
                    Section {
                        Text(reasoning.summary)
                            .padding(.vertical, 2)
                        if !reasoning.technique.trimmingCharacters(in: .whitespaces).isEmpty {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Technique")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(Color.secondaryInk)
                                Text(reasoning.technique)
                                    .font(.subheadline)
                            }
                            .padding(.vertical, 2)
                        }
                    }
                }

                if !reasoning.sources.isEmpty {
                    Section { BrewSources(sources: reasoning.sources) }
                }
                if !reasoning.reasons.isEmpty {
                    Section(header: PrintHeading("Why these settings")) {
                        ForEach(reasoning.reasons, id: \.self) { reason in
                            VStack(alignment: .leading, spacing: 3) {
                                Text("\(Text(reason.setting).fontWeight(.semibold))  \(reason.choice)")
                                    .font(.subheadline)
                                Text(reason.why)
                                    .font(.subheadline)
                                    .foregroundStyle(Color.secondaryInk)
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
struct RecipeValues: Equatable {
    var doseGrams: Double = 15
    var waterGrams: Double = 230
    var waterTempC: Double = 93
    var grindSetting = ""
    var brewSeconds = 120
    var inverted = false

    var ratio: Double { doseGrams > 0 ? waterGrams / doseGrams : 0 }

    var time: String { String(format: "%d:%02d", brewSeconds / 60, brewSeconds % 60) }
    private var orientation: String { inverted ? "Inverted" : "Upright" }

    var description: String {
        var parts = ["\(doseGrams.formatted()) g coffee", "\(waterGrams.formatted()) g water",
                     "\(waterTempC.formatted()) °C", time, orientation]
        if !grindSetting.isEmpty { parts.append("Grind \(grindSetting)") }
        return parts.joined(separator: " · ")
    }

    struct Change {
        let setting: String
        let before: String
        let after: String

        var label: String {
            if before.isEmpty { return "Set to \(after)" }
            if after.isEmpty { return "Clear \(before)" }
            return "\(before) → \(after)"
        }
    }

    func changes(from cup: Tasting) -> [Change] {
        let last = RecipeValues(cup)
        return [
            Change(setting: "Temp", before: "\(last.waterTempC.formatted()) °C", after: "\(waterTempC.formatted()) °C"),
            Change(setting: "Time", before: last.time, after: time),
            Change(setting: "Coffee", before: "\(last.doseGrams.formatted()) g", after: "\(doseGrams.formatted()) g"),
            Change(setting: "Water", before: "\(last.waterGrams.formatted()) g", after: "\(waterGrams.formatted()) g"),
            Change(setting: "Grind", before: last.grindSetting, after: grindSetting),
            Change(setting: "Orientation", before: last.orientation, after: orientation)
        ].filter { $0.before != $0.after }
    }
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
