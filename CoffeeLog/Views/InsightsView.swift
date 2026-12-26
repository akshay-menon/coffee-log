import SwiftData
import SwiftUI
import UIKit

private enum InsightTopic: String, Hashable {
    case palate = "Palate progress"
    case flavors = "Flavor families"
    case origins = "Origins you enjoy"
}

/// A quick overview of what you drink and what you like.
struct InsightsView: View {
    @Binding var path: NavigationPath
    @State private var report: TasteInsights?
    @State private var profiles = CoffeeProfileStore()
    @AppStorage("profileFamily") private var profileFamily = ""
    @State private var originSummaries = InsightSummaryStore<OriginSummaryInput>()
    @Environment(\.inkTabHeight) private var tabHeight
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
                    CoffeeProfileCard(profile: profiles.profile(for: insights.profileInput),
                                      family: profileFamily, favorites: insights.profileInput.favorites)
                        .listRowInsets(EdgeInsets(top: 14, leading: 16, bottom: 0, trailing: 16))
                        .listRowSeparator(.hidden)
                    overview(insights)
                    guide(insights)
                    topCoffees(insights)
                } else {
                    ProgressView("Preparing insights…")
                        .frame(maxWidth: .infinity)
                        .listRowSeparator(.hidden)
                }
            }
            .contentMargins(.bottom, tabHeight + 12, for: .scrollContent)
            .task(id: bags) {
                // Reappearing after a tab switch should reuse the previous report.
                if report?.bags != bags {
                    let result = await TasteInsights.calculate(bags)
                    guard !Task.isCancelled else { return }
                    profileFamily = result.profileFamily(previous: profileFamily)
                    report = result
                }
                if let report { profiles.update(for: report.profileInput) }
            }
            .indexMastheadBackground()
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: InsightTopic.self) { topic in
                if let report {
                    details(topic, report)
                        .navigationTitle(topic.rawValue)
                        .navigationBarTitleDisplayMode(.inline)
                }
            }
            .navigationDestination(for: Tasting.self) { TastingDetailView(tasting: $0) }
            .navigationDestination(for: Coffee.self) { coffee in
                CoffeeDetailView(coffee: coffee)
            }
        }
    }

    // MARK: - Sections

    private func details(_ topic: InsightTopic, _ insights: TasteInsights) -> some View {
        PrintList {
            switch topic {
            case .palate:
                if insights.palateProgress == nil {
                    Text("Add tasting notes to a cup whose bag has roaster notes to see how they match.")
                }
                palateProgress(insights)
            case .flavors:
                if insights.families.byFrequency.isEmpty {
                    Text("Add flavor notes to your cups to see which families you notice most.")
                } else {
                    GroupRankings(rankings: insights.families, kind: .families)
                }
            case .origins:
                if insights.origins.byFrequency.isEmpty {
                    Text("Log a cup from a coffee with an origin to see your rankings.")
                } else {
                    GroupRankings(rankings: insights.origins, kind: .origins(originSummaries))
                }
            }
        }
        .contentMargins(.bottom, tabHeight + 12, for: .scrollContent)
    }

    @ViewBuilder
    private func guide(_ insights: TasteInsights) -> some View {
        if let progress = insights.palateProgress {
            let recent = progress.trend.last?.recentRate.map {
                " · \($0.formatted(.percent.precision(.fractionLength(0)))) over the last \(TasteInsights.trendWindow) cups"
            } ?? ""
            summary(.palate, "\(progress.hitCount) of \(progress.totalProducerNotes) notes spotted" + recent) {
                MatchRing(progress: progress, accent: accent)
            }
        } else {
            summary(.palate, "Compare a tasting with the roaster’s notes.") {
                Image(systemName: "scope").font(.largeTitle)
            }
        }

        let leading = insights.families.byFrequency.prefix(3)
        let labels = leading.prefix(2).map { "\($0.name) in \($0.cups) \($0.cups == 1 ? "cup" : "cups")" }
        summary(.flavors, labels.isEmpty ? "See which flavors you notice most." : labels.joined(separator: " · ")) {
            if let first = leading.first {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(leading) { family in
                        Rectangle().fill(BagPrint.family(family.name).color)
                            .frame(width: 56 * CGFloat(family.cups) / CGFloat(first.cups), height: 12)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                Image(systemName: "chart.bar.fill").font(.largeTitle)
            }
        }

        summary(.origins, originSummary(insights.origins)) {
            Image(.originContours).resizable().scaledToFit()
        }
    }

    private func originSummary(_ rankings: TasteInsights.Rankings) -> String {
        guard let common = rankings.mostFrequent.first else { return "Log a cup with an origin to start." }
        let frequent = rankings.mostFrequent.count == 1
            ? "\(common.name) brewed most" : "\(rankings.mostFrequent.count) tied for most brewed"
        guard let top = rankings.highest.first else { return frequent + " · No ratings yet" }
        if top == common && rankings.highest.count == 1 && rankings.mostFrequent.count == 1 {
            return "\(top.name) · Highest rated and most brewed"
        }
        let best = rankings.highest.count == 1
            ? "\(top.name) rates highest" : "\(rankings.highest.count) tied for highest"
        return "\(best) · \(frequent)"
    }

    private func summary<Art: View>(_ topic: InsightTopic, _ description: String,
                                    @ViewBuilder art: () -> Art) -> some View {
        NavigationLink(value: topic) {
            HStack(spacing: 14) {
                if !type.isAccessibilitySize {
                    art().frame(width: 56, height: 56).accessibilityHidden(topic != .palate)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(topic.rawValue).font(.title3.bold()).tracking(-0.6)
                    Text(description).font(.footnote).foregroundStyle(Color.secondaryInk)
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.vertical, 4)
        }
        .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
    }

    private var accent: Color {
        let print = profileFamily.isEmpty ? BagPrint(number: 1) : BagPrint.family(profileFamily)
        return print.tint(scheme)
    }

    private func overview(_ insights: TasteInsights) -> some View {
        let layout = type >= .xxLarge ? AnyLayout(VStackLayout(spacing: 8))
                                     : AnyLayout(HStackLayout(spacing: 0))
        return layout {
            StatTile(value: "\(insights.coffeeCount)", label: insights.coffeeCount == 1 ? "coffee" : "coffees")
            Divider()
            StatTile(value: "\(insights.cupCount)", label: insights.cupCount == 1 ? "cup" : "cups")
            Divider()
            StatTile(
                value: insights.averageRating.map { "★ " + $0.formatted(.number.precision(.fractionLength(1))) } ?? "–",
                label: "avg rating"
            )
        }
        .padding(.vertical, 13)
        .overlay(alignment: .bottom) { Rectangle().frame(height: 1) }
        .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16))
        .listRowSeparator(.hidden)
    }

    // Inline headings scroll away with the data instead of pinning over the chart.
    private func palateHeading(_ title: LocalizedStringKey) -> some View {
        PrintHeading(title)
            .padding(.top, 8)
            .listRowSeparator(.hidden)
    }

    @ViewBuilder
    private func palateProgress(_ insights: TasteInsights) -> some View {
        if let progress = insights.palateProgress {
            Section {
                HStack(spacing: 16) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(progress.hitCount) of \(progress.totalProducerNotes)")
                            .font(.largeTitle.bold().monospacedDigit()).tracking(-1.1)
                        Text("Roaster notes spotted in \(progress.evaluatedCups) \(progress.evaluatedCups == 1 ? "cup" : "cups")")
                            .font(.subheadline).foregroundStyle(Color.secondaryInk)
                    }
                    Spacer(minLength: 0)
                    MatchRing(progress: progress, accent: accent)
                }
                .padding(.vertical, 8)

                PalateTrendChart(trend: progress.trend, accent: accent)
                    .padding(.vertical, 4)

            }
            Section {
                palateHeading("How you matched")
                MatchBreakdown(progress: progress, accent: accent)
            } footer: {
                Text("Exact, close and same-family matches count as spotted. Only cups with notes from both you and the roaster count.")
            }
            if !progress.strongFamilies.isEmpty {
                Section {
                    palateHeading("Families you spot reliably")
                    ForEach(progress.strongFamilies) { family in
                        HStack(spacing: 12) {
                            PrintTile(style: .family(family.name), size: 36)
                            Text(family.name).font(.headline)
                            Spacer()
                            Text("\(family.hits) of \(family.total)").font(.subheadline.monospacedDigit())
                        }
                    }
                }
            }
            if !progress.missedNotes.isEmpty {
                Section {
                    palateHeading("Notes to watch for next")
                    NoteChips(notes: progress.missedNotes.map(\.note))
                }
            }
        }
    }

    private func topCoffees(_ insights: TasteInsights) -> some View {
        let ranked = insights.topCoffees.compactMap { id in
            coffees.first { $0.persistentModelID == id }
        }
        let columns = type.isAccessibilitySize ? 1 : (type >= .xxLarge ? 2 : 3)
        return VStack(alignment: .leading, spacing: 13) {
            PrintHeading("Top coffees")
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.bottom, 7)
                .overlay(alignment: .bottom) { Rectangle().frame(height: 1) }
            if ranked.isEmpty {
                Text("Rate a cup to see your highest-rated coffees.")
                    .font(.subheadline)
                    .foregroundStyle(Color.secondaryInk)
            } else {
                CoffeeGallery(columns: columns) {
                    ForEach(ranked) { coffee in
                        Button { path.append(coffee) } label: {
                            galleryItem(coffee)
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint("Opens coffee details")
                    }
                }
            }
        }
        .listRowInsets(EdgeInsets(top: 20, leading: 16, bottom: 0, trailing: 16))
        .listRowSeparator(.hidden)
    }

    private func galleryItem(_ coffee: Coffee) -> some View {
        let count = coffee.tastings?.count { $0.rating > 0 } ?? 0
        let cups = count == 1 ? "1 cup" : "\(count) cups"
        let layout = type.isAccessibilitySize ? AnyLayout(HStackLayout(alignment: .top, spacing: 12))
                                              : AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
        return layout {
            PrintTile(style: coffee.printStyle, size: type.isAccessibilitySize ? 56 : nil)
                .fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: 4) {
                Text(coffee.displayName)
                    .font(.subheadline.bold()).tracking(-0.4)
                Text([coffee.origin, cups].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.caption)
                    .foregroundStyle(Color.secondaryInk)
                if !type.isAccessibilitySize { Spacer(minLength: 0) }
                if let average = coffee.averageRating {
                    let score = average.formatted(.number.precision(.fractionLength(1)))
                    Text("\(Image(systemName: "star.fill")) \(score)")
                        .font(.subheadline.weight(.semibold).monospacedDigit())
                        .accessibilityLabel("Average rating \(score) out of 5")
                }
            }
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
}

/// Each tile keeps its square print. Stretch the captions to the tallest one in each row
/// so the rating rests on the same baseline, even when a name or origin wraps.
private struct CoffeeGallery: Layout {
    let columns: Int
    private let gap: CGFloat = 10

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.replacingUnspecifiedDimensions().width
        return CGSize(width: width, height: arrange(subviews, width: width))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        _ = arrange(subviews, width: bounds.width, origin: bounds.origin)
    }

    private func arrange(_ items: Subviews, width: CGFloat, origin: CGPoint? = nil) -> CGFloat {
        let tile = max(0, (width - gap * CGFloat(columns - 1)) / CGFloat(columns))
        let proposal = ProposedViewSize(width: tile, height: nil)
        var y: CGFloat = 0
        for start in stride(from: 0, to: items.count, by: columns) {
            let row = items[start..<min(start + columns, items.count)]
            let height = row.map { $0.sizeThatFits(proposal).height }.max() ?? 0
            if start > 0 { y += 16 }
            if let origin {
                for (column, item) in row.enumerated() {
                    let point = CGPoint(x: origin.x + CGFloat(column) * (tile + gap), y: origin.y + y)
                    item.place(at: point, anchor: .topLeading, proposal: ProposedViewSize(width: tile, height: height))
                }
            }
            y += height
        }
        return y
    }
}

private struct GroupRankings: View {
    enum Kind {
        case families
        case origins(InsightSummaryStore<OriginSummaryInput>)
    }

    enum Order: CaseIterable { case rating, frequency }

    let rankings: TasteInsights.Rankings
    let kind: Kind
    @State private var order = Order.rating
    @Environment(\.colorScheme) private var scheme

    private var isOrigin: Bool {
        if case .origins = kind { return true }
        return false
    }

    var body: some View {
        let byRating = order == .rating
        let rows = byRating ? rankings.byRating : rankings.byFrequency
        Section {
            VStack(alignment: .leading, spacing: 14) {
                if let leader = rankings.byRating.first, let rating = leader.averageRating {
                    switch kind {
                    case .families:
                        let style = BagPrint.family(leader.name)
                        RankingPoster(title: "Top score", name: leader.name, rating: rating,
                                      color: style.color,
                                      artwork: leader.name == "Citrus" ? Image(.citrusSlice) : Image(style.imageName))
                    case .origins(let store):
                        let input = OriginSummaryInput(origins: rankings.byFrequency)
                        RankingPoster(title: "Top origin", name: leader.name, rating: rating,
                                      color: BagPrint(number: 2).color, artwork: Image(.contourRings),
                                      summary: store.profile(for: input).summary)
                    }
                }
                PrintTabs(options: Order.allCases, selection: order, color: BagPrint(number: 6).color,
                          select: { order = $0 }) { tab in
                    tab == .rating ? "Highest rated" : (isOrigin ? "Most brewed" : "Most frequent")
                }
            }
            .task(id: rankings.byFrequency) {
                if case .origins(let store) = kind {
                    store.update(for: OriginSummaryInput(origins: rankings.byFrequency))
                }
            }
            .padding(.top, 8)
            .listRowSeparator(.hidden)

            if rows.isEmpty {
                Text(isOrigin ? "Rate a cup to rank origins. Most brewed shows all your cups." :
                     "Rate a cup to see your highest-scoring families.")
                    .foregroundStyle(Color.secondaryInk)
            } else {
                VStack(spacing: 16) {
                    ForEach(rows) { group in
                        rankingRow(group)
                    }
                }
                .padding(.vertical, 6)
            }
        } footer: {
            if !rows.isEmpty {
                if isOrigin {
                    Text(byRating ? "Average out of 5 by origin. Only rated cups count." :
                         "All cups count, including those you haven’t rated.")
                } else {
                    Text(byRating ? "Average rating out of 5 for rated cups containing each family." :
                         "Each cup counts once per family and can include several families.")
                }
            }
        }
    }

    private func rankingRow(_ group: TasteInsights.GroupStat) -> some View {
        let style = isOrigin ? BagPrint(number: 2) : BagPrint.family(group.name)
        let score = group.averageRating.map {
            "★ " + $0.formatted(.number.precision(.fractionLength(1)))
        } ?? "Unrated"
        let count = order == .rating ? group.ratedCups : group.cups
        let cups = count == 1 ? "1 cup" : "\(count) cups"
        let maxCups = rankings.byFrequency.first?.cups ?? 1
        return HStack(spacing: 12) {
            if !isOrigin { PrintTile(style: style, size: 36) }
            HorizontalBarRow(
                title: group.name,
                detail: order == .rating ? "\(score) · \(cups)" : "\(cups) · \(score)",
                fraction: order == .rating ? (group.averageRating ?? 0) / 5 : Double(count) / Double(maxCups),
                color: style.tint(scheme)
            )
        }
    }
}

private struct RankingPoster: View {
    let title: LocalizedStringKey
    let name: String
    let rating: Double
    let color: Color
    let artwork: Image
    var summary: String? = nil
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let layout = type >= .xxLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
                                     : AnyLayout(HStackLayout(spacing: 10))
        VStack(alignment: .leading, spacing: 10) {
            layout {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).printCaption()
                    Text(name)
                        .font(.largeTitle.bold()).tracking(-1.2)
                        .fixedSize(horizontal: false, vertical: true)
                    let score = rating.formatted(.number.precision(.fractionLength(1)))
                    Text("\(Image(systemName: "star.fill")) \(score)")
                        .font(.title3.bold().monospacedDigit())
                        .accessibilityLabel("\(score) out of 5")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                artwork.renderingMode(.template).resizable().scaledToFit()
                    .frame(width: 82, height: 82)
                    .accessibilityHidden(true)
            }
            if let summary {
                Text(summary)
                    .font(.subheadline)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 15)
        .padding(.vertical, 14)
        .foregroundStyle(.black)
        .background(color)
        .accessibilityElement(children: .combine)
    }
}

private struct MatchRing: View {
    let progress: TasteInsights.PalateProgress
    let accent: Color

    var body: some View {
        ZStack {
            Circle().stroke(Color(.tertiarySystemFill), lineWidth: 6)
            Circle().trim(from: 0, to: progress.matchRate)
                .stroke(accent, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text(progress.matchRate.formatted(.percent.precision(.fractionLength(0))))
                .font(.subheadline.bold().monospacedDigit())
                .minimumScaleFactor(0.75)
        }
        .frame(width: 52, height: 52)
        .dynamicTypeSize(...DynamicTypeSize.large)
    }
}

private struct MatchBreakdown: View {
    let progress: TasteInsights.PalateProgress
    let accent: Color
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let groups: [(label: String, count: Int, color: Color)] = [
            ("Exact", progress.exactHits, accent),
            ("Close", progress.closeHits, accent.opacity(0.65)),
            ("Same family", progress.approximateHits, accent.opacity(0.35)),
            ("Missed", progress.totalProducerNotes - progress.hitCount, Color(.tertiarySystemFill))
        ]
        VStack(spacing: 14) {
            GeometryReader { geo in
                HStack(spacing: 0) {
                    ForEach(groups, id: \.label) { group in
                        Rectangle().fill(group.color)
                            .frame(width: geo.size.width * CGFloat(group.count) / CGFloat(progress.totalProducerNotes))
                    }
                }
            }
            .frame(height: 14)
            .accessibilityHidden(true)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 18),
                                     count: type >= .xxLarge ? 1 : 2), spacing: 10) {
                ForEach(groups, id: \.label) { group in
                    HStack {
                        Rectangle().fill(group.color).frame(width: 10, height: 10)
                        Text(group.label)
                        Spacer(minLength: 0)
                        Text(group.count.formatted()).bold()
                    }
                    .font(.subheadline)
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .padding(.vertical, 6)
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
                        .frame(width: geo.size.width * fraction)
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
                .font(.title2.bold())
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
