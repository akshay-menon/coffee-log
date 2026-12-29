import SwiftData
import SwiftUI
import UIKit

/// "About this coffee" and "How to brew it". Used inside the coffee detail List;
/// each part is its own Section. Generates once when a coffee is first opened (with an API key set),
/// then keeps it on the coffee until refreshed.
struct CoffeeGuideSections: View {
    @Environment(\.colorScheme) private var scheme
    let coffee: Coffee

    let page: CoffeePage
    let loader: CoffeeGuideLoader
    @State private var showingSettings = false
    @State private var showingMore = false
    @State private var showingReasons = false
    @State private var showingAdjustments = false

    var body: some View {
        if let guide = coffee.guide {
            if page == .about { aboutSection(guide) }
            else { brewSection(guide) }
        } else {
            placeholderSection
        }
    }

    // MARK: - Sections

    private var placeholderSection: some View {
        Section(header: PrintHeading(page == .about ? "About this coffee" : "How to brew it")) {
            placeholderRow
                .sheet(isPresented: $showingSettings, onDismiss: {
                    Task { await loader.prepare(coffee) }
                }) {
                    SettingsView()
                }
        }
    }

    @ViewBuilder
    private var placeholderRow: some View {
        Group {
            if loader.isGenerating || loader.hasKey == nil {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Preparing coffee notes and recipe…")
                        .foregroundStyle(Color.secondaryInk)
                }
            } else if loader.hasKey == false {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Add an Anthropic API key in Settings for origin notes and a starting AeroPress recipe.")
                        .font(.subheadline)
                        .foregroundStyle(Color.secondaryInk)
                    Button("Open Settings", systemImage: "gearshape") { showingSettings = true }
                        .buttonStyle(.borderless)
                }
                .padding(.vertical, 2)
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    if let errorMessage = loader.errorMessage {
                        Text(errorMessage)
                            .font(.subheadline)
                            .foregroundStyle(Color.secondaryInk)
                    }
                    Button("Generate coffee guide", systemImage: "arrow.clockwise") {
                        Task { await loader.generate(coffee) }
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
            if let errorMessage = loader.errorMessage {
                Text(errorMessage)
                    .font(.caption)
                    .foregroundStyle(Color.secondaryInk)
            }
        } header: {
            guideHeader("About this coffee")
        } footer: {
            guideStatus
        }
    }

    private func guideHeader(_ title: LocalizedStringKey) -> some View {
        HStack {
            PrintHeading(title)
            Spacer()
            if loader.hasKey == true {
                Button {
                    Task { await loader.generate(coffee) }
                } label: {
                    if loader.isGenerating {
                        ProgressView()
                            .controlSize(.mini)
                    } else {
                        Image(systemName: "arrow.clockwise")
                            .font(.caption.weight(.semibold))
                    }
                }
                .buttonStyle(.plain)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
                .foregroundStyle(coffee.guideIsOutdated ? coffee.printStyle.tint(scheme) : Color(.secondaryLabel))
                .disabled(loader.isGenerating)
                .accessibilityLabel("Refresh coffee guide")
            }
        }
    }

    @ViewBuilder private var guideStatus: some View {
        if coffee.guideIsOutdated {
            Text("Bag details changed since this guide was created. Tap refresh to update.")
        } else if loader.isGenerating {
            Text("Updating coffee notes and recipe…")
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

            LabeledContent("Grind", value: OdeDial.matches(BrewingGear.grinder)
                           ? OdeDial.label(recipe.grind) : recipe.grind)

            if !recipe.technique.trimmingCharacters(in: .whitespaces).isEmpty {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Technique").font(.subheadline.weight(.semibold))
                    Text(recipe.technique).font(.subheadline)
                }
                .padding(.vertical, 2)
            }

            Text(guide.approach)
                .font(.subheadline)
                .foregroundStyle(Color.secondaryInk)
                .padding(.vertical, 2)

            if !guide.reasons.isEmpty {
                DisclosureGroup("Why these settings", isExpanded: $showingReasons) {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(guide.reasons, id: \.self) { reason in
                            VStack(alignment: .leading, spacing: 2) {
                                Text("\(Text(reason.setting).fontWeight(.semibold))  \(reason.choice)")
                                    .font(.subheadline)
                                Text(reason.why)
                                    .font(.subheadline)
                                    .foregroundStyle(Color.secondaryInk)
                            }
                        }
                    }
                    .padding(.vertical, 4)
                }
            }

            if let sources = guide.sources, !sources.isEmpty {
                BrewSources(sources: sources)
            }
            if let research = BrewResearch.cached(for: coffee) {
                let additional = research.sources.filter { source in
                    guide.sources?.contains(where: { $0.url == source.url }) != true
                }
                if !additional.isEmpty {
                    BrewSources(sources: additional, title: "More from the web")
                } else if research.sources.isEmpty {
                    Text(research.retryAfter == nil
                         ? "No matching web sources turned up for this bag."
                         : "Web research was unavailable. New recipes can still use the AeroPress library.")
                        .font(.footnote)
                        .foregroundStyle(Color.secondaryInk)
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
                                    .foregroundStyle(Color.secondaryInk)
                            }
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
        } header: {
            guideHeader("How to brew it")
        } footer: {
            guideStatus
            if let errorMessage = loader.errorMessage { Text(errorMessage) }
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
            .background(coffee.printStyle.color.opacity(0.20), in: Rectangle())
    }

}

// Keep a single in-flight guide request alive while switching detail pages.
@MainActor @Observable
final class CoffeeGuideLoader {
    var isGenerating = false
    var errorMessage: String?
    var hasKey: Bool?

    func prepare(_ coffee: Coffee) async {
        hasKey = await APIKeyStore.load() != nil
        guard !Task.isCancelled else { return }
        // `guide` is nil both when there's none and when one was saved in an older shape.
        guard coffee.guide == nil, hasKey == true, !isGenerating, errorMessage == nil else { return }
        await generate(coffee)
    }

    func generate(_ coffee: Coffee) async {
        guard !isGenerating else { return }
        isGenerating = true
        errorMessage = nil
        defer { isGenerating = false }
        do {
            let grinder = BrewingGear.grinder
            let bag = coffee.guideSourceDescription
            let guide = try await CoffeeGuideGenerator.generate(for: coffee)
            guard !Task.isCancelled, !coffee.isDeleted, BrewingGear.grinder == grinder,
                  coffee.guideSourceDescription == bag else { return }
            withAnimation { coffee.setGuide(guide) }
        } catch {
            if !Task.isCancelled { errorMessage = error.localizedDescription }
        }
    }
}
