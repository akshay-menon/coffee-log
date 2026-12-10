import SwiftData
import SwiftUI

/// Read-only journal view for a logged cup, with an Edit button to open the form.
struct TastingDetailView: View {
    let tasting: Tasting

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
        List {
            headerSection

            if !tasting.flavorNotes.isEmpty || !tasting.tastingDescription.isEmpty {
                notesSection
            }

            if let coffee = tasting.coffee, !coffee.roasterNotes.isEmpty {
                Section("Compared with roaster") {
                    RoasterComparison(matches: tasting.roasterMatches, animateReveal: false)
                        .padding(.vertical, 4)
                }
            }

            if !tasting.comments.isEmpty {
                Section("Comments") {
                    Text(tasting.comments)
                        .padding(.vertical, 2)
                }
            }

            recipeSection
            if tasting.hasSensoryScores {
                profileSection
            }

            if !decodedTranscript.isEmpty {
                transcriptSection
            }
        }
        .navigationTitle(tasting.date.formatted(.dateTime.weekday(.abbreviated).day().month()))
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
    }

    // MARK: - Sections

    private var headerSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 10) {
                if let coffee = tasting.coffee {
                    HStack(spacing: 12) {
                        CoffeeThumbnail(data: coffee.photoData, size: 44)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(coffee.displayName)
                                .font(.headline)
                                .fontDesign(.serif)
                            let subtitle = [coffee.roaster, coffee.origin]
                                .filter { !$0.isEmpty }
                                .joined(separator: " · ")
                            if !subtitle.isEmpty {
                                Text(subtitle)
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }

                HStack(spacing: 12) {
                    if tasting.rating > 0 {
                        StarsDisplay(rating: tasting.rating)
                    } else {
                        Text("Not rated")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    if tasting.wouldBuyAgain {
                        Label("Would buy again", systemImage: "hand.thumbsup.fill")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(Color.accentColor)
                    }

                    Spacer()

                    Text(tasting.date, format: .dateTime.day().month().year())
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.vertical, 4)
        }
    }

    private var notesSection: some View {
        Section("What you tasted") {
            if !tasting.flavorNotes.isEmpty {
                NoteChips(notes: tasting.flavorNotes) { tasting.matchLevel(forYourNote: $0) }
                    .padding(.vertical, 4)
            }
            if !tasting.tastingDescription.isEmpty {
                Text("“\(tasting.tastingDescription)”")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 2)
            }
        }
    }

    private var recipeSection: some View {
        Section("AeroPress recipe") {
            FlowLayout(spacing: 8) {
                metricPill("\(tasting.doseGrams.formatted()) g", label: "Dose")
                metricPill("\(tasting.waterGrams.formatted()) g", label: "Water")
                metricPill(ratio, label: "Ratio")
                metricPill("\(tasting.waterTempC.formatted()) °C", label: "Temp")
                metricPill(brewTimeLabel, label: "Time")
                if !tasting.grindSetting.isEmpty {
                    metricPill(tasting.grindSetting, label: "Grind")
                }
                if tasting.inverted {
                    metricPill("Inverted", label: "Method")
                }
            }
            .padding(.vertical, 4)
        }
    }

    private var profileSection: some View {
        Section("Profile") {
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
                    ForEach(decodedTranscript) { line in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(line.role == .coach ? "Guide" : "You")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.secondary)
                            Text(line.text)
                                .font(.subheadline)
                        }
                    }
                }
                .padding(.vertical, 6)
            }
        }
    }

    private func metricPill(_ value: String, label: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.subheadline.weight(.semibold).monospacedDigit())
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 10))
    }
}

private struct ProfileMeterRow: View {
    let label: String
    let value: Int

    var body: some View {
        LabeledContent(label) {
            HStack(spacing: 5) {
                ForEach(1...5, id: \.self) { step in
                    Capsule()
                        .fill(step <= value ? Color.accentColor : Color(.tertiarySystemFill))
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
