import SwiftData
import SwiftUI
import UIKit

struct CoffeeListView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Coffee.addedAt, order: .reverse) private var coffees: [Coffee]
    @State private var showingNewCoffee = false
    @State private var showingSettings = false
    @State private var brewingCoffee: Coffee?
    @Environment(AppNavigation.self) private var navigation

    /// The coffee of the most recent cup.
    private var nowDrinking: Coffee? {
        coffees
            .filter { $0.lastCupDate != nil }
            .max { ($0.lastCupDate ?? .distantPast) < ($1.lastCupDate ?? .distantPast) }
    }

    /// Everything else, with the ones you drank or added most recently first.
    private func otherCoffees(than current: Coffee?) -> [Coffee] {
        coffees
            .filter { $0 !== current }
            .sorted { ($0.lastCupDate ?? $0.addedAt) > ($1.lastCupDate ?? $1.addedAt) }
    }

    var body: some View {
        @Bindable var navigation = navigation
        NavigationStack(path: $navigation.coffeesPath) {
            Group {
                if coffees.isEmpty {
                    ContentUnavailableView {
                        Label("No coffees yet", systemImage: "bag")
                    } description: {
                        Text("Add the bag you're drinking right now.")
                    } actions: {
                        Button("Add coffee") { showingNewCoffee = true }
                            .buttonStyle(.borderedProminent)
                    }
                } else {
                    let current = nowDrinking
                    let others = otherCoffees(than: current)
                    List {
                        if let current {
                            Section {
                                NavigationLink(value: current) {
                                    NowDrinkingCard(coffee: current) { brewingCoffee = current }
                                }
                                .navigationLinkIndicatorVisibility(.hidden)
                                // The row reads as one element, which hides its Brew button from VoiceOver.
                                .accessibilityAction(named: "Brew a cup") { brewingCoffee = current }
                                .listRowBackground(Color.accentColor.opacity(0.16))
                                .swipeActions(edge: .trailing, allowsFullSwipe: false) { rowActions(current) }
                            } header: {
                                Text("Now drinking")
                            }
                        }

                        if !others.isEmpty {
                            Section(current == nil ? "Your coffees" : "Other coffees") {
                                ForEach(others) { coffee in
                                    NavigationLink(value: coffee) {
                                        CoffeeRow(coffee: coffee)
                                    }
                                    .swipeActions(edge: .leading) {
                                        Button("Brew", systemImage: "cup.and.saucer.fill") { brewingCoffee = coffee }
                                            .tint(Color.accentColor)
                                    }
                                    .swipeActions(edge: .trailing, allowsFullSwipe: false) { rowActions(coffee) }
                                }
                            }
                        }
                    }
                }
            }
            .overlay(alignment: .bottom) {
                if let cup = navigation.loggedCup, !cup.isFirst {
                    CupLoggedSnackbar(cup: cup)
                        .id(cup.id)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .navigationTitle("Coffees")
            .navigationDestination(for: Coffee.self) { coffee in
                CoffeeDetailView(coffee: coffee)
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Settings", systemImage: "gearshape") { showingSettings = true }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button("Add coffee", systemImage: "plus") { showingNewCoffee = true }
                }
            }
            .sheet(isPresented: $showingNewCoffee) {
                CoffeeEditView(coffee: nil)
            }
            .sheet(isPresented: $showingSettings) {
                SettingsView()
            }
            .sheet(item: $brewingCoffee) { coffee in
                TastingEditView(coffee: coffee)
            }
        }
    }

    @ViewBuilder
    private func rowActions(_ coffee: Coffee) -> some View {
        Button("Delete", role: .destructive) {
            context.delete(coffee)
        }
        Button {
            withAnimation { coffee.isFinished.toggle() }
        } label: {
            if coffee.isFinished {
                Label("Reopen", systemImage: "arrow.uturn.backward")
            } else {
                Label("Finish", systemImage: "archivebox")
            }
        }
        .tint(.orange)
    }
}

/// The coffee you logged last: bigger than the other rows, with a full-width Brew button.
struct NowDrinkingCard: View {
    let coffee: Coffee
    let onBrew: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 14) {
                CoffeeThumbnail(data: coffee.photoData, size: 84)
                VStack(alignment: .leading, spacing: 4) {
                    Text(coffee.displayName)
                        .font(.title2.weight(.semibold))
                        .fontDesign(.serif)
                        .lineLimit(2)
                    if !coffee.roasterAndOrigin.isEmpty {
                        Text(coffee.roasterAndOrigin)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    CoffeeStats(coffee: coffee)
                        .font(.subheadline)
                    if let freshness = coffee.freshnessLabel {
                        Text(freshness)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            Button(action: onBrew) {
                Text("Brew a cup")
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 32)
            }
            .buttonStyle(.borderedProminent)
        }
        .padding(.vertical, 8)
    }
}

struct CoffeeRow: View {
    let coffee: Coffee

    var body: some View {
        HStack(spacing: 12) {
            CoffeeThumbnail(data: coffee.photoData, size: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(coffee.displayName)
                    .font(.headline)
                    .fontDesign(.serif)
                if !coffee.roasterAndOrigin.isEmpty {
                    Text(coffee.roasterAndOrigin)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                CoffeeStats(coffee: coffee)
                    .font(.caption)
            }
        }
        .padding(.vertical, 2)
    }
}

/// "★ 4.0 · 2 cups · Finished". One line of text, because a `Label` in a list reserves a wide
/// column for its icon and squashes the rating.
private struct CoffeeStats: View {
    let coffee: Coffee

    var body: some View {
        let count = coffee.tastings?.count ?? 0
        let cups = count == 0 ? "Not brewed yet" : count == 1 ? "1 cup" : "\(count) cups"
        let details = coffee.isFinished ? "\(cups) · Finished" : cups
        Group {
            if let average = coffee.averageRating {
                let rating = average.formatted(.number.precision(.fractionLength(1)))
                let stars = Text("\(Image(systemName: "star.fill")) \(rating)").foregroundStyle(.orange)
                Text("\(stars) · \(details)")
                    .accessibilityLabel("Rated \(rating), \(details)")
            } else {
                Text(details)
            }
        }
        .foregroundStyle(.secondary)
    }
}

struct CoffeeThumbnail: View {
    let data: Data?
    var size: CGFloat = 48

    var body: some View {
        Group {
            if let data, let image = UIImage(data: data) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                Image(systemName: "cup.and.saucer.fill")
                    .foregroundStyle(.tint)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.accentColor.opacity(0.12))
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }
}

#Preview {
    CoffeeListView()
        .environment(AppNavigation())
        .modelContainer(SampleData.container)
}
