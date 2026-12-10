import SwiftUI
import UIKit

/// "About this coffee" and "How to brew it". Used inside the coffee detail List;
/// each part is its own Section. Generates once when a coffee is first opened (with an API key set),
/// then keeps it on the coffee until refreshed.
struct CoffeeGuideSections: View {
    let coffee: Coffee

    @State private var isGenerating = false
    @State private var errorMessage: String?
    @State private var hasKey = APIKeyStore.current != nil
    @State private var showingSettings = false
    @State private var showingMore = false
    @State private var showingReasons = false
    @State private var showingAdjustments = false

    var body: some View {
        if let guide = coffee.guide {
            aboutSection(guide)
            brewSection(guide)
        } else {
            placeholderSection
        }
    }

    // MARK: - Sections

    private var placeholderSection: some View {
        Section("About this coffee") {
            placeholderRow
                // Attached to the row: modifiers on whole List sections aren't reliably applied.
                .task { await generateIfNeeded() }
                .sheet(isPresented: $showingSettings, onDismiss: {
                    hasKey = APIKeyStore.current != nil
                    Task { await generateIfNeeded() }
                }) {
                    SettingsView()
                }
        }
    }

    @ViewBuilder
    private var placeholderRow: some View {
        Group {
            if isGenerating {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Preparing coffee notes and recipe…")
                        .foregroundStyle(Color(.secondaryLabel))
                }
            } else if !hasKey {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Add an Anthropic API key in Settings for origin notes and a starting AeroPress recipe.")
                        .font(.subheadline)
                        .foregroundStyle(Color(.secondaryLabel))
                    Button("Open Settings", systemImage: "gearshape") { showingSettings = true }
                        .buttonStyle(.borderless)
                }
                .padding(.vertical, 2)
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    if let errorMessage {
                        Text(errorMessage)
                            .font(.subheadline)
                            .foregroundStyle(Color(.secondaryLabel))
                    }
                    Button("Generate coffee guide", systemImage: "arrow.clockwise") {
                        Task { await generate() }
                    }
                    .buttonStyle(.borderless)
                }
                .padding(.vertical, 2)
            }
        }
    }

    private func aboutSection(_ guide: CoffeeGuide) -> some View {
        Section {
            Text(guide.overview)
                .padding(.vertical, 2)
            DisclosureGroup("More about this coffee", isExpanded: $showingMore) {
                VStack(alignment: .leading, spacing: 12) {
                    paragraph("Origin", guide.origin)
                    paragraph("Process", guide.process)
                    paragraph("Variety", guide.variety)
                    paragraph("Altitude", guide.altitude)
                    paragraph("What to look for", guide.whatToExpect)
                }
                .padding(.vertical, 6)
            }
            if let errorMessage {
                Text(errorMessage)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        } header: {
            HStack {
                Text("About this coffee")
                Spacer()
                if hasKey {
                    Button {
                        Task { await generate() }
                    } label: {
                        if isGenerating {
                            ProgressView()
                                .controlSize(.mini)
                        } else {
                            Image(systemName: "arrow.clockwise")
                                .font(.caption.weight(.semibold))
                        }
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(coffee.guideIsOutdated ? Color.accentColor : Color(.secondaryLabel))
                    .disabled(isGenerating)
                    .accessibilityLabel("Refresh coffee guide")
                }
            }
        } footer: {
            if coffee.guideIsOutdated {
                Text("Bag details changed since this guide was created. Tap refresh to update.")
            } else if isGenerating {
                Text("Updating coffee notes and recipe…")
            }
        }
    }

    private func brewSection(_ guide: CoffeeGuide) -> some View {
        let recipe = guide.recipe
        let ratio = recipe.doseGrams > 0 ? recipe.waterGrams / recipe.doseGrams : 0
        return Section {
            FlowLayout(spacing: 6) {
                pill("\(recipe.doseGrams.formatted()) g coffee")
                pill("\(recipe.waterGrams.formatted()) g water")
                pill("1:" + ratio.formatted(.number.precision(.fractionLength(0...1))))
                pill("\(recipe.waterTempC.formatted()) °C")
                pill(String(format: "%d:%02d", recipe.brewTimeSeconds / 60, recipe.brewTimeSeconds % 60))
                if recipe.inverted { pill("Inverted") }
            }
            .padding(.vertical, 4)

            LabeledContent("Grind", value: recipe.grind)

            if !recipe.technique.trimmingCharacters(in: .whitespaces).isEmpty {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Technique").font(.subheadline.weight(.semibold))
                    Text(recipe.technique).font(.subheadline)
                }
                .padding(.vertical, 2)
            }

            Text(guide.approach)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .padding(.vertical, 2)

            if !guide.reasons.isEmpty {
                DisclosureGroup("Why these settings", isExpanded: $showingReasons) {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(guide.reasons, id: \.self) { reason in
                            VStack(alignment: .leading, spacing: 2) {
                                (Text(reason.setting).fontWeight(.semibold) + Text("  ") + Text(reason.choice))
                                    .font(.subheadline)
                                Text(reason.why)
                                    .font(.subheadline)
                                    .foregroundStyle(Color(.secondaryLabel))
                            }
                        }
                    }
                    .padding(.vertical, 4)
                }
            }

            if !guide.adjustments.isEmpty {
                DisclosureGroup("Troubleshooting", isExpanded: $showingAdjustments) {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(guide.adjustments, id: \.self) { adjustment in
                            VStack(alignment: .leading, spacing: 1) {
                                Text(adjustment.problem).font(.subheadline.weight(.medium))
                                Text(adjustment.fix)
                                    .font(.subheadline)
                                    .foregroundStyle(Color(.secondaryLabel))
                            }
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
        } header: {
            Text("How to brew it")
        } footer: {
            Text("New cups start from this recipe until you've logged one.")
        }
    }

    @ViewBuilder
    private func paragraph(_ title: String, _ text: String) -> some View {
        if !text.trimmingCharacters(in: .whitespaces).isEmpty {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.semibold))
                Text(text).font(.subheadline)
            }
        }
    }

    private func pill(_ text: String) -> some View {
        Text(text)
            .font(.subheadline.weight(.medium))
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Color.accentColor.opacity(0.15), in: Capsule())
    }

    // MARK: - Generation

    private func generateIfNeeded() async {
        // `guide` is nil both when there's none and when one was saved in an older shape.
        guard coffee.guide == nil, hasKey, !isGenerating, errorMessage == nil else { return }
        await generate()
    }

    private func generate() async {
        guard !isGenerating else { return }
        isGenerating = true
        errorMessage = nil
        defer { isGenerating = false }
        do {
            let guide = try await CoffeeGuideGenerator.generate(for: coffee)
            withAnimation { coffee.setGuide(guide) }
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
