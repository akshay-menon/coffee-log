import SwiftData
import SwiftUI

/// Read-only journal view for a logged cup, with an Edit button to open the form.
struct TastingDetailView: View {
    let tasting: Tasting

    @Environment(\.dynamicTypeSize) private var type
    @State private var repeatingCup = false
    @State private var isEditing = false
    @State private var showingTranscript = false

    private var decodedTranscript: [CoachLine] {
        guard let data = tasting.coachTranscript else { return [] }
        return (try? JSONDecoder().decode([CoachLine].self, from: data)) ?? []
    }

    private var ratio: String {
        guard tasting.doseGrams > 0 else { return "–" }
        return "1:" + (tasting.waterGrams / tasting.doseGrams).formatted(.number.precision(.fractionLength(0...1)))
    }

    private var brewTimeLabel: String {
        String(format: "%d:%02d", tasting.brewSeconds / 60, tasting.brewSeconds % 60)
    }

    var body: some View {
        PrintList {
            receipt
                .listRowSeparator(.hidden)
            recipeSection
                .listRowSeparator(.hidden)
            if let coffee = tasting.coffee {
                cupActions
                    .listRowSeparator(.hidden)
                if !coffee.roasterNotes.isEmpty {
                    DisclosureGroup("Compare with roaster") {
                        ReceiptMatches(tasting: tasting)
                    }
                }
                PreviousCupComparison(coffee: coffee, tasting: tasting)
            }
            if tasting.hasSensoryScores {
                profileSection
            }

            if let data = tasting.coachTranscript, !data.isEmpty {
                transcriptSection
            }
        }
        .navigationTitle("Cup details")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if tasting.coffee != nil {
                Button("Edit") { isEditing = true }
            }
        }
        .sheet(isPresented: $isEditing) {
            if let coffee = tasting.coffee {
                TastingEditView(coffee: coffee, tasting: tasting)
            }
        }
        .fullScreenCover(isPresented: $repeatingCup) {
            if let coffee = tasting.coffee {
                TastingEditView(coffee: coffee, repeating: tasting)
            }
        }
        .printTheme(tasting.coffee?.printStyle ?? BagPrint(number: 1))
    }

    // MARK: - Sections

    private var receipt: some View {
        let style = tasting.coffee?.printStyle ?? BagPrint(number: 1)
        let comment = tasting.comments.isEmpty ? tasting.tastingDescription : tasting.comments
        let layout = type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                                              : AnyLayout(HStackLayout(spacing: 10))
        return VStack(alignment: .leading, spacing: 14) {
            layout {
                Text(tasting.date, format: .dateTime.weekday(.abbreviated).day().month().year().hour().minute())
                    .printCaption()
                    .frame(maxWidth: .infinity, alignment: .leading)
                if tasting.rating == 0 { Text("Not rated").font(.caption) }
                CupRating(rating: tasting.rating)
            }
            if let coffee = tasting.coffee {
                layout {
                    PrintTile(style: style, size: 66)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(coffee.displayName).font(.title2.bold()).tracking(-0.8)
                        if !coffee.roasterAndOrigin.isEmpty {
                            Text(coffee.roasterAndOrigin).font(.subheadline)
                        }
                        if tasting.wouldBuyAgain {
                            Label("Would buy again", systemImage: "hand.thumbsup.fill")
                                .font(.caption.weight(.semibold))
                        }
                    }
                }
            }
            if !comment.isEmpty {
                Text("“\(comment)”").font(.title3.weight(.medium)).tracking(-0.4)
            }
            if !tasting.tastingDescription.isEmpty && tasting.tastingDescription != comment {
                Text(tasting.tastingDescription).font(.subheadline)
            }
            if !tasting.flavorNotes.isEmpty {
                ReceiptRule().stroke(style: StrokeStyle(lineWidth: 1, dash: [5, 4])).frame(height: 1)
                Text(tasting.flavorNotes.joined(separator: " · ")).font(.body.weight(.medium))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .foregroundStyle(.black)
        .padding(16)
        .background(style.color)
    }

    private var recipeSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(tasting.inverted ? "AeroPress · Inverted" : "AeroPress · Upright").printCaption()
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 16), count: type >= .xxLarge ? 1 : 2), spacing: 12) {
                metric("\(tasting.doseGrams.formatted()) g", label: "Coffee")
                metric("\(tasting.waterGrams.formatted()) g", label: "Water")
                metric("\(tasting.waterTempC.formatted()) °C", label: "Temp")
                metric(brewTimeLabel, label: "Time")
                metric(ratio, label: "Ratio")
                metric(tasting.grindSetting.isEmpty ? "–" : tasting.grindSetting, label: "Grind")
            }
        }
    }

    @ViewBuilder
    private var cupActions: some View {
        if tasting.hasTastingNotes {
            BrewButton(title: "Brew this again") { repeatingCup = true }
        } else {
            VStack(spacing: 10) {
                BrewButton(title: "Add tasting notes") { isEditing = true }
                Button { repeatingCup = true } label: {
                    Label("Brew this again", systemImage: "arrow.clockwise")
                        .font(.headline)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .overlay {
                            RoundedRectangle(cornerRadius: 13, style: .continuous)
                                .strokeBorder(Color.primary, lineWidth: 1.25)
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var profileSection: some View {
        Section(header: PrintHeading("Profile")) {
            if tasting.acidity > 0 { ProfileMeterRow(label: "Acidity", value: tasting.acidity) }
            if tasting.sweetness > 0 { ProfileMeterRow(label: "Sweetness", value: tasting.sweetness) }
            if tasting.mouthfeel > 0 { ProfileMeterRow(label: "Body", value: tasting.mouthfeel) }
            if tasting.bitterness > 0 { ProfileMeterRow(label: "Bitterness", value: tasting.bitterness) }
        }
    }

    private var transcriptSection: some View {
        Section {
            DisclosureGroup("Guided tasting transcript", isExpanded: $showingTranscript) {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(showingTranscript ? decodedTranscript : []) { line in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(line.role == .coach ? "Guide" : "You")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(Color.secondaryInk)
                            Text(line.text)
                                .font(.subheadline)
                        }
                    }
                }
                .padding(.vertical, 6)
            }
        }
    }

    private func metric(_ value: String, label: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(label).printCaption()
            Spacer(minLength: 0)
            Text(value).font(.body.weight(.semibold).monospacedDigit())
                .multilineTextAlignment(.trailing)
        }
        .padding(.bottom, 6)
        .overlay(alignment: .bottom) { Rectangle().frame(height: 1) }
        .accessibilityElement(children: .combine)
    }
}

private struct ReceiptRule: Shape {
    func path(in rect: CGRect) -> Path {
        Path { p in
            p.move(to: CGPoint(x: rect.minX, y: rect.midY))
            p.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        }
    }
}

private struct ReceiptMatches: View {
    let tasting: Tasting

    var body: some View {
        let matches = tasting.roasterMatches
        VStack(alignment: .leading, spacing: 12) {
            if !tasting.flavorNotes.isEmpty {
                PrintHeading("What you tasted")
                NoteChips(notes: tasting.flavorNotes) { note in
                    matches.first { $0.yourNote == note }?.level ?? .none
                }
            }
            PrintHeading("Roaster’s notes")
            RoasterComparison(matches: matches, animateReveal: false)
        }
        .padding(.vertical, 6)
    }
}

private struct PreviousCupComparison: View {
    let coffee: Coffee
    let tasting: Tasting
    @State private var expanded = false

    var body: some View {
        if (coffee.tastings?.count ?? 0) > 1 {
            DisclosureGroup("Compare with previous cup", isExpanded: $expanded) {
                if expanded {
                    let cups = coffee.sortedTastings
                    if let i = cups.firstIndex(of: tasting), i + 1 < cups.count {
                        let previous = cups[i + 1]
                        let changes = RecipeValues(tasting).changes(from: previous)
                        VStack(alignment: .leading, spacing: 10) {
                            Text("From \(previous.date.formatted(date: .abbreviated, time: .shortened)) to this cup")
                                .font(.subheadline.weight(.semibold))
                            LabeledContent("Rating", value: "\(score(previous)) → \(score(tasting))")
                            if changes.isEmpty { Text("Same recipe").foregroundStyle(Color.secondaryInk) }
                            ForEach(changes, id: \.setting) { change in
                                LabeledContent(change.setting, value: change.label)
                            }
                            if !previous.flavorNotes.isEmpty {
                                Text("Previous notes").printCaption()
                                Text(previous.flavorNotes.joined(separator: " · "))
                            }
                        }
                        .padding(.vertical, 6)
                    } else {
                        Text("This was your first cup of this coffee.")
                    }
                }
            }
        }
    }

    private func score(_ cup: Tasting) -> String {
        cup.rating == 0 ? "Unrated" : "★ \(cup.rating)"
    }
}

private struct ProfileMeterRow: View {
    @Environment(\.bagPrint) private var style
    let label: String
    let value: Int

    var body: some View {
        LabeledContent(label) {
            HStack(spacing: 5) {
                ForEach(1...5, id: \.self) { step in
                    Rectangle()
                        .fill(step <= value ? style.color : Color(.tertiarySystemFill))
                        .frame(width: 18, height: 6)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(value) out of 5")
        }
    }
}

#Preview {
    NavigationStack {
        TastingDetailView(tasting: SampleData.coffee.sortedTastings.first ?? Tasting())
    }
    .modelContainer(SampleData.container)
}
