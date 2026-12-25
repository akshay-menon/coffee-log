import SwiftData
import SwiftUI
import UIKit

/// A quick overview of what you drink and what you like.
struct InsightsView: View {
    @Query(sort: \Coffee.addedAt, order: .reverse) private var coffees: [Coffee]

    var body: some View {
        NavigationStack {
            let insights = TasteInsights(coffees: coffees)
            Group {
                if insights.cupCount == 0 {
                    ContentUnavailableView(
                        "No insights yet",
                        systemImage: "chart.bar.xaxis",
                        description: Text("Log a few cups and your patterns will show up here.")
                    )
                } else {
                    List {
                        overview(insights)
                        palateProgress(insights)
                        topCoffees(insights)
                        flavorFamilies(insights)
                        favoriteNotes(insights)
                        origins(insights)
                    }
                }
            }
            .navigationTitle("Insights")
            .navigationDestination(for: Coffee.self) { coffee in
                CoffeeDetailView(coffee: coffee)
            }
        }
    }

    // MARK: - Sections

    private func overview(_ insights: TasteInsights) -> some View {
        Section {
            HStack(spacing: 0) {
                StatTile(value: "\(insights.coffeeCount)", label: insights.coffeeCount == 1 ? "coffee" : "coffees")
                Divider()
                StatTile(value: "\(insights.cupCount)", label: insights.cupCount == 1 ? "cup" : "cups")
                Divider()
                StatTile(
                    value: insights.averageRating.map { "★ " + $0.formatted(.number.precision(.fractionLength(1))) } ?? "–",
                    label: "avg rating"
                )
            }
            .padding(.vertical, 6)
        }
    }

    @ViewBuilder
    private func palateProgress(_ insights: TasteInsights) -> some View {
        if let progress = insights.palateProgress {
            Section {
                HStack(spacing: 16) {
                    ZStack {
                        Circle()
                            .stroke(Color(.tertiarySystemFill), lineWidth: 7)
                        Circle()
                            .trim(from: 0, to: progress.matchRate)
                            .stroke(Color.accentColor, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                        Text(progress.matchRate.formatted(.percent.precision(.fractionLength(0))))
                            .font(.subheadline.weight(.bold).monospacedDigit())
                    }
                    .frame(width: 58, height: 58)

                    VStack(alignment: .leading, spacing: 3) {
                        Text("\(progress.hitCount) of \(progress.totalProducerNotes) roaster notes spotted")
                            .font(.subheadline.weight(.semibold))
                        Text("\(progress.exactHits) exact · \(progress.closeHits) close · \(progress.approximateHits) approximate, in \(progress.evaluatedCups) \(progress.evaluatedCups == 1 ? "cup" : "cups")")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 4)

                PalateTrendChart(trend: progress.trend)
                    .padding(.vertical, 4)

                if !progress.strongFamilies.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Families you spot reliably")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        FlowLayout(spacing: 6) {
                            ForEach(progress.strongFamilies) { family in
                                HStack(spacing: 5) {
                                    Circle()
                                        .fill(family.color)
                                        .frame(width: 8, height: 8)
                                    Text(family.name)
                                        .font(.caption.weight(.medium))
                                    Text("\(family.hits)/\(family.total)")
                                        .font(.caption2.monospacedDigit())
                                        .foregroundStyle(.secondary)
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(family.color.opacity(0.14), in: Capsule())
                            }
                        }
                    }
                    .padding(.vertical, 4)
                }

                if !progress.missedNotes.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Notes to watch for next")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        NoteChips(notes: progress.missedNotes.map(\.note))
                    }
                    .padding(.vertical, 4)
                }
            } header: {
                Text("Palate progress")
            } footer: {
                Text("Counts a roaster's note as spotted if you found it, something very close, or another flavor in its family.")
            }
        }
    }

    @ViewBuilder
    private func topCoffees(_ insights: TasteInsights) -> some View {
        if !insights.topCoffees.isEmpty {
            Section("Your top coffees") {
                ForEach(Array(insights.topCoffees.enumerated()), id: \.element.persistentModelID) { index, coffee in
                    NavigationLink(value: coffee) {
                        HStack(spacing: 12) {
                            Text("\(index + 1)")
                                .font(.headline.monospacedDigit())
                                .foregroundStyle(Color(.secondaryLabel))
                                .frame(width: 18)
                            CoffeeThumbnail(data: coffee.photoData, size: 40)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(coffee.displayName)
                                    .font(.subheadline.weight(.semibold))
                                    .fontDesign(.serif)
                                Text([coffee.origin, coffee.process.label].filter { !$0.isEmpty }.joined(separator: " · "))
                                    .font(.caption)
                                    .foregroundStyle(Color(.secondaryLabel))
                            }
                            Spacer()
                            if let rating = coffee.averageRating {
                                Label(rating.formatted(.number.precision(.fractionLength(1))), systemImage: "star.fill")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.orange)
                            }
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func flavorFamilies(_ insights: TasteInsights) -> some View {
        if !insights.families.isEmpty {
            let maxCups = max(insights.families.map(\.cups).max() ?? 1, 1)
            Section {
                VStack(spacing: 14) {
                    ForEach(insights.families) { family in
                        let cupsLabel = family.cups == 1 ? "1 cup" : "\(family.cups) cups"
                        let ratingLabel = family.averageRating.map {
                            " · ★ " + $0.formatted(.number.precision(.fractionLength(1)))
                        } ?? ""
                        HorizontalBarRow(
                            title: family.name,
                            detail: cupsLabel + ratingLabel,
                            fraction: Double(family.cups) / Double(maxCups),
                            color: family.color
                        )
                    }
                }
                .padding(.vertical, 6)
            } header: {
                Text("Flavor families you notice")
            } footer: {
                Text("How many cups each family showed up in, and your average rating for those cups.")
            }
        }
    }

    @ViewBuilder
    private func favoriteNotes(_ insights: TasteInsights) -> some View {
        if !insights.favoriteNotes.isEmpty {
            Section {
                FlowLayout(spacing: 6) {
                    ForEach(insights.favoriteNotes) { item in
                        HStack(spacing: 4) {
                            NoteChip(note: item.note)
                            if item.count > 1 {
                                Text("×\(item.count)")
                                    .font(.caption2)
                                    .foregroundStyle(Color(.secondaryLabel))
                            }
                        }
                    }
                }
                .padding(.vertical, 4)
            } header: {
                Text("In your favorite cups")
            } footer: {
                Text("Notes from cups you rated 4★ or higher.")
            }
        }
    }

    @ViewBuilder
    private func origins(_ insights: TasteInsights) -> some View {
        if !insights.origins.isEmpty {
            Section {
                VStack(spacing: 14) {
                    ForEach(insights.origins) { origin in
                        let ratingLabel = "★ " + origin.averageRating.formatted(.number.precision(.fractionLength(1)))
                        let cupsLabel = origin.cups == 1 ? "1 cup" : "\(origin.cups) cups"
                        HorizontalBarRow(
                            title: origin.name,
                            detail: "\(ratingLabel) · \(cupsLabel)",
                            fraction: min(max(origin.averageRating / 5.0, 0), 1),
                            color: Color.accentColor
                        )
                    }
                }
                .padding(.vertical, 6)
            } header: {
                Text("Origins you enjoy")
            } footer: {
                Text("Your average rating out of 5 for cups from each country.")
            }
        }
    }
}

private struct HorizontalBarRow: View {
    let title: String
    let detail: String
    let fraction: Double
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(title)
                    .font(.subheadline.weight(.medium))
                    .lineLimit(1)
                Spacer(minLength: 8)
                Text(detail)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color(.tertiarySystemFill))
                    Capsule()
                        .fill(color.gradient)
                        .frame(width: max(geo.size.width * fraction, 8))
                }
            }
            .frame(height: 8)
        }
    }
}

private struct StatTile: View {
    let value: String
    let label: String

    var body: some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.title2.weight(.semibold))
            Text(label)
                .font(.caption)
                .foregroundStyle(Color(.secondaryLabel))
        }
        .frame(maxWidth: .infinity)
    }
}

#Preview {
    InsightsView()
        .modelContainer(SampleData.container)
}
