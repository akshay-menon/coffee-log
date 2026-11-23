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

    init(coffee: Coffee, tasting: Tasting? = nil) {
        self.coffee = coffee
        self.tasting = tasting
        // New cups start from the last recipe used for this coffee.
        let recipe = tasting ?? coffee.sortedTastings.first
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
        // With no earlier cup, start from the guide's suggested recipe if there is one.
        let suggested = recipe == nil ? coffee.guide?.recipe : nil
        _doseGrams = State(initialValue: recipe?.doseGrams ?? suggested?.doseGrams ?? 15)
        _waterGrams = State(initialValue: recipe?.waterGrams ?? suggested?.waterGrams ?? 230)
        _waterTempC = State(initialValue: recipe?.waterTempC ?? suggested?.waterTempC ?? 93)
        _grindSetting = State(initialValue: recipe?.grindSetting ?? suggested?.grind ?? "")
        _brewSeconds = State(initialValue: recipe?.brewSeconds ?? suggested?.brewTimeSeconds ?? 120)
        _inverted = State(initialValue: recipe?.inverted ?? suggested?.inverted ?? false)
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
                Section {
                    DatePicker("Date", selection: $date, in: ...Date.now)
                    LabeledContent("Rating") {
                        RatingView(rating: $rating)
                    }
                    Toggle("Would buy again", isOn: $wouldBuyAgain)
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
                        TextField("e.g. Ode 2.1", text: $grindSetting)
                            .multilineTextAlignment(.trailing)
                    }
                    Toggle("Inverted", isOn: $inverted)
                } header: {
                    Text("AeroPress recipe")
                } footer: {
                    Text("Ratio \(ratio)")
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
        }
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
