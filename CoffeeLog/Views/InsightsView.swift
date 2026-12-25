import SwiftData
import SwiftUI
import UIKit

private struct FavoriteFlavor: Hashable {
    let note: String
}

/// A quick overview of what you drink and what you like.
struct InsightsView: View {
    @Binding var path: NavigationPath
    @State private var report: TasteInsights?
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var type
    @Query(sort: \Coffee.addedAt, order: .reverse) private var coffees: [Coffee]

    var body: some View {
        let bags = coffees.map(TasteInsights.Bag.init)
        NavigationStack(path: $path) {
            PrintList {
                PrintMasthead(title: "Insights") {}
                    .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16))
                    .listRowSeparator(.hidden)
                if bags.allSatisfy({ $0.cups.isEmpty }) {
                    ContentUnavailableView(
                        "No insights yet",
                        systemImage: "chart.bar.xaxis",
                        description: Text("Log a few cups and your patterns will show up here.")
                    )
                    .listRowSeparator(.hidden)
                } else if let insights = report {
                    palatePrint(insights)
                    overview(insights)
                    palateProgress(insights)
                    topCoffees(insights)
                    flavorFamilies(insights)
                    favoriteNotes(insights)
                    origins(insights)
                } else {
                    ProgressView("Preparing insights…")
                        .frame(maxWidth: .infinity)
                        .listRowSeparator(.hidden)
                }
            }
            .task(id: bags) {
                // Reappearing after a tab switch should reuse the previous report.
                guard report?.bags != bags else { return }
                let result = await TasteInsights.calculate(bags)
                guard !Task.isCancelled else { return }
                report = result
            }
            .indexMastheadBackground()
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: FavoriteFlavor.self) { flavor in
                Daybook(favoritesOnly: .constant(true), note: flavor.note)
                    .navigationTitle("Favorite cups")
                    .navigationBarTitleDisplayMode(.inline)
            }
            .navigationDestination(for: Tasting.self) { TastingDetailView(tasting: $0) }
            .navigationDestination(for: Coffee.self) { coffee in
                CoffeeDetailView(coffee: coffee)
            }
        }
    }

    // MARK: - Sections

    @ViewBuilder
    private func palatePrint(_ insights: TasteInsights) -> some View {
        if let first = insights.favoriteNotes.first {
            NavigationLink(value: FavoriteFlavor(note: first.note)) {
                PalatePoster(item: first)
            }
            .navigationLinkIndicatorVisibility(.hidden)
            .listRowSeparator(.hidden)
            ForEach(insights.favoriteNotes.dropFirst().prefix(2)) { item in
                flavorLink(item)
            }
        } else {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Your palate print").font(.title2.bold()).tracking(-0.6)
                    Text("Log a flavor in a cup rated 4★ or higher to see it here.")
                        .font(.subheadline)
                }
                Spacer(minLength: 0)
                PrintTile(style: BagPrint(number: 2), size: 76)
            }
            .padding(14)
            .foregroundStyle(.black)
            .background(BagPrint(number: 2).color)
            .listRowSeparator(.hidden)
        }
    }

    private func flavorLink(_ item: TasteInsights.NoteCount) -> some View {
        NavigationLink(value: FavoriteFlavor(note: item.note)) {
            HStack(spacing: 12) {
                PrintTile(style: .flavor(item.note), size: 38)
                Text(item.note).font(.headline)
                Spacer()
                Text("\(item.count) \(item.count == 1 ? "cup" : "cups")")
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(Color.secondaryInk)
            }
        }
    }

    private func accent(_ insights: TasteInsights) -> Color {
        let print = insights.favoriteNotes.first.map { BagPrint.flavor($0.note) } ?? BagPrint(number: 1)
        return print.tint(scheme)
    }

    private func overview(_ insights: TasteInsights) -> some View {
        let layout = type >= .xxLarge ? AnyLayout(VStackLayout(spacing: 8))
                                     : AnyLayout(HStackLayout(spacing: 0))
        return Section {
            layout {
                StatTile(value: "\(insights.coffeeCount)", label: insights.coffeeCount == 1 ? "coffee" : "coffees")
                Divider()
                StatTile(value: "\(insights.cupCount)", label: insights.cupCount == 1 ? "cup" : "cups")
                Divider()
                StatTile(
                    value: insights.averageRating.map { "★ " + $0.formatted(.number.precision(.fractionLength(1))) } ?? "–",
                    label: "avg rating"
                )
            }
            .padding(.vertical, 12)
            .overlay(alignment: .top) { Rectangle().frame(height: 1) }
            .overlay(alignment: .bottom) { Rectangle().frame(height: 1) }
            .listRowSeparator(.hidden)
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
                            .stroke(accent(insights), style: StrokeStyle(lineWidth: 7, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                        Text(progress.matchRate.formatted(.percent.precision(.fractionLength(0))))
                            .font(.subheadline.weight(.bold).monospacedDigit())
                    }
                    .frame(width: 62, height: 62)
                    .dynamicTypeSize(...DynamicTypeSize.large)

                    VStack(alignment: .leading, spacing: 3) {
                        Text("\(progress.hitCount) of \(progress.totalProducerNotes) roaster notes spotted")
                            .font(.subheadline.weight(.semibold))
                        Text("\(progress.exactHits) exact · \(progress.closeHits) close · \(progress.approximateHits) approximate, in \(progress.evaluatedCups) \(progress.evaluatedCups == 1 ? "cup" : "cups")")
                            .font(.caption)
                            .foregroundStyle(Color.secondaryInk)
                    }
                }
                .padding(.vertical, 4)

                PalateTrendChart(trend: progress.trend, accent: accent(insights))
                    .padding(.vertical, 4)

                if !progress.strongFamilies.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Families you spot reliably")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Color.secondaryInk)
                        FlowLayout(spacing: 6) {
                            ForEach(progress.strongFamilies) { family in
                                HStack(spacing: 5) {
                                    PrintTile(style: .family(family.name), size: 16)
                                    Text(family.name)
                                        .font(.caption.weight(.medium))
                                    Text("\(family.hits)/\(family.total)")
                                        .font(.caption2.monospacedDigit())
                                        .foregroundStyle(Color.secondaryInk)
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(BagPrint.family(family.name).color.opacity(0.16), in: Rectangle())
                            }
                        }
                    }
                    .padding(.vertical, 4)
                }

                if !progress.missedNotes.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Notes to watch for next")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Color.secondaryInk)
                        NoteChips(notes: progress.missedNotes.map(\.note))
                    }
                    .padding(.vertical, 4)
                }
            } header: {
                PrintHeading("Palate progress")
            } footer: {
                Text("Counts a roaster's note as spotted if you found it, something very close, or another flavor in its family.")
            }
        }
    }

    @ViewBuilder
    private func topCoffees(_ insights: TasteInsights) -> some View {
        let ranked = insights.topCoffees.compactMap { id in
            coffees.first { $0.persistentModelID == id }
        }
        if !ranked.isEmpty {
            Section(header: PrintHeading("Your top coffees")) {
                ForEach(Array(ranked.enumerated()), id: \.element.persistentModelID) { index, coffee in
                    NavigationLink(value: coffee) {
                        HStack(spacing: 12) {
                            Text("\(index + 1)")
                                .font(.headline.monospacedDigit())
                                .foregroundStyle(Color.secondaryInk)
                                .frame(width: 18)
                            PrintTile(style: coffee.printStyle, size: 40)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(coffee.displayName)
                                    .font(.subheadline.weight(.semibold))
                                    .tracking(-0.4)
                                Text([coffee.origin, coffee.process.label].filter { !$0.isEmpty }.joined(separator: " · "))
                                    .font(.caption)
                                    .foregroundStyle(Color.secondaryInk)
                            }
                            Spacer()
                            if let rating = coffee.averageRating {
                                Label(rating.formatted(.number.precision(.fractionLength(1))), systemImage: "star.fill")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.primary)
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
                        HStack(spacing: 12) {
                            let style = BagPrint.family(family.name)
                            PrintTile(style: style, size: 36)
                            HorizontalBarRow(
                                title: family.name,
                                detail: cupsLabel + ratingLabel,
                                fraction: Double(family.cups) / Double(maxCups),
                                color: style.tint(scheme)
                            )
                        }
                    }
                }
                .padding(.vertical, 6)
            } header: {
                PrintHeading("Flavor families you notice")
            } footer: {
                Text("How many cups each family showed up in, and your average rating for those cups.")
            }
        }
    }

    @ViewBuilder
    private func favoriteNotes(_ insights: TasteInsights) -> some View {
        if insights.favoriteNotes.count > 3 {
            Section {
                ForEach(insights.favoriteNotes.dropFirst(3)) { item in
                    flavorLink(item)
                }
            } header: {
                PrintHeading("More notes in your favorite cups")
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
                            color: accent(insights)
                        )
                    }
                }
                .padding(.vertical, 6)
            } header: {
                PrintHeading("Origins you enjoy")
            } footer: {
                Text("Your average rating out of 5 for cups from each country.")
            }
        }
    }
}

private struct PalatePoster: View {
    let item: TasteInsights.NoteCount
    @Environment(\.dynamicTypeSize) private var type
    @ScaledMetric(relativeTo: .largeTitle) private var titleSize: CGFloat = 48

    var body: some View {
        let style = BagPrint.flavor(item.note)
        let layout = type >= .xxLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
                                     : AnyLayout(HStackLayout(spacing: 12))
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text("In cups rated 4★ or higher")
                Spacer()
                Text("№ 01").fixedSize()
            }
            .printCaption()
            .padding([.top, .horizontal], 14)
            layout {
                VStack(alignment: .leading, spacing: 12) {
                    Text(item.note)
                        .font(.system(size: item.note.count > 10 ? titleSize * 0.74 : titleSize, weight: .bold))
                        .tracking(-1.4)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("\(item.count) \(item.count == 1 ? "cup" : "cups")").font(.headline)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                PrintTile(style: style, size: type >= .xxLarge ? 76 : 114)
            }
            .padding(14)
            HStack {
                Text("See these cups")
                Spacer()
                Image(systemName: "arrow.right")
            }
            .font(.headline)
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .overlay(alignment: .top) { Rectangle().frame(height: 1.5) }
        }
        .foregroundStyle(.black)
        .background(style.color)
        .accessibilityElement(children: .combine)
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
                Spacer(minLength: 8)
                Text(detail)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(Color.secondaryInk)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Rectangle()
                        .fill(Color(.tertiarySystemFill))
                    Rectangle()
                        .fill(color)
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
                .font(.title3.bold())
            Text(label)
                .printCaption()
        }
        .frame(maxWidth: .infinity)
    }
}

#Preview {
    @Previewable @State var path = NavigationPath()
    InsightsView(path: $path)
        .modelContainer(SampleData.container)
}
