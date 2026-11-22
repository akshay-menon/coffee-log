import Charts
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
                                Text(coffee.displayName).font(.subheadline.weight(.semibold))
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
            Section {
                Chart(insights.families) { family in
                    BarMark(
                        x: .value("Cups", family.cups),
                        y: .value("Family", family.name)
                    )
                    .foregroundStyle(family.color.gradient)
                    .cornerRadius(4)
                    .annotation(position: .trailing, alignment: .leading) {
                        if let rating = family.averageRating {
                            Text("★ " + rating.formatted(.number.precision(.fractionLength(1))))
                                .font(.caption2)
                                .foregroundStyle(Color(.secondaryLabel))
                        }
                    }
                }
                .chartXAxis(.hidden)
                .chartXScale(domain: 0...Double((insights.families.map(\.cups).max() ?? 1)) * 1.25)
                .frame(height: CGFloat(insights.families.count) * 32 + 8)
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
                Chart(insights.origins) { origin in
                    BarMark(
                        x: .value("Average rating", origin.averageRating),
                        y: .value("Origin", origin.name)
                    )
                    .foregroundStyle(Color.accentColor.gradient)
                    .cornerRadius(4)
                    .annotation(position: .trailing, alignment: .leading) {
                        Text("★ " + origin.averageRating.formatted(.number.precision(.fractionLength(1)))
                             + " · \(origin.cups) \(origin.cups == 1 ? "cup" : "cups")")
                            .font(.caption2)
                            .foregroundStyle(Color(.secondaryLabel))
                    }
                }
                .chartXAxis(.hidden)
                .chartXScale(domain: 0...7.5)
                .frame(height: CGFloat(insights.origins.count) * 32 + 8)
                .padding(.vertical, 6)
            } header: {
                Text("Origins you enjoy")
            } footer: {
                Text("Your average rating for cups from each country.")
            }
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
