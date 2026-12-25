import SwiftData
import SwiftUI

struct CoffeeListView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Coffee.addedAt, order: .reverse) private var coffees: [Coffee]
    @Environment(AppNavigation.self) private var navigation
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var type
    @Binding var darkMode: Bool?
    @State private var showingNewCoffee = false
    @State private var showingSettings = false
    @State private var brewingCoffee: Coffee?

    private var orderedBags: (current: Coffee?, others: [Coffee]) {
        // Read each SwiftData relationship once, outside the sort comparisons.
        let dated = coffees.map { (coffee: $0, lastCup: $0.lastCupDate) }
        let current = dated.filter { !$0.coffee.isFinished }
            .max { ($0.lastCup ?? .distantPast) < ($1.lastCup ?? .distantPast) }?.coffee
        let others = dated.filter { $0.coffee !== current }
            .sorted { ($0.lastCup ?? $0.coffee.addedAt) > ($1.lastCup ?? $1.coffee.addedAt) }
            .map(\.coffee)
        return (current, others)
    }

    var body: some View {
        @Bindable var navigation = navigation
        NavigationStack(path: $navigation.coffeesPath) {
            PrintList {
                PrintMasthead(title: "Coffees") {
                    Button { darkMode = scheme != .dark } label: {
                        Image(systemName: scheme == .dark ? "sun.max" : "moon")
                            .contentTransition(.symbolEffect(.replace))
                            .frame(width: 44, height: 44).contentShape(Rectangle())
                    }
                    .accessibilityLabel(scheme == .dark ? "Switch to light mode" : "Switch to dark mode")
                    Button { showingSettings = true } label: {
                        Image(systemName: "slider.horizontal.3")
                            .frame(width: 44, height: 44).contentShape(Rectangle())
                    }
                    .accessibilityLabel("Settings")
                }
                .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16))
                .listRowSeparator(.hidden)

                if coffees.isEmpty {
                    VStack(alignment: .leading, spacing: 16) {
                        PrintTile(style: BagPrint(number: 1), size: 92)
                        Text("Your first bag").font(.title.bold())
                        Text("Photograph the label or enter the coffee details by hand.")
                            .foregroundStyle(Color.secondaryInk)
                        PrintAction(title: "New bag") { showingNewCoffee = true }
                    }
                    .padding(.vertical, 32)
                    .listRowSeparator(.hidden)
                } else {
                    let (bag, others) = orderedBags
                    if let bag {
                        featured(bag)
                    } else {
                        newBagButton
                            .listRowSeparator(.hidden)
                    }
                    if !others.isEmpty {
                        HStack {
                            Text("Past coffees")
                            Spacer()
                            Text(String(format: "%02d", others.count)).foregroundStyle(Color.secondaryInk)
                        }
                        .printCaption()
                        .padding(.bottom, 7)
                        .overlay(alignment: .bottom) { Rectangle().frame(height: 1) }
                        .accessibilityAddTraits(.isHeader)
                        .listRowInsets(EdgeInsets(top: 14, leading: 16, bottom: 0, trailing: 16))
                        .listRowSeparator(.hidden)
                        ForEach(others) { coffee in
                            NavigationLink(value: coffee) {
                                CoffeeRow(coffee: coffee)
                            }
                            .navigationLinkIndicatorVisibility(.hidden)
                            .swipeActions(edge: .leading) {
                                Button("Brew", systemImage: "cup.and.saucer.fill") { brewingCoffee = coffee }
                                    .tint(.black)
                            }
                            .swipeActions(edge: .trailing, allowsFullSwipe: false) { rowActions(coffee) }
                        }
                    }
                }
            }
            .indexMastheadBackground()
            .toolbar(.hidden, for: .navigationBar)
            .overlay(alignment: .bottom) {
                if let cup = navigation.loggedCup, !cup.isFirst {
                    CupLoggedSnackbar(cup: cup)
                        .id(cup.id)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                        .allowsHitTesting(false)
                }
            }
            .navigationDestination(for: Tasting.self) { TastingDetailView(tasting: $0) }
            .navigationDestination(for: Coffee.self) { CoffeeDetailView(coffee: $0) }
            .sheet(isPresented: $showingNewCoffee) {
                CoffeeEditView(coffee: nil, newNumber: (coffees.compactMap(\.printNumber).max() ?? 0) + 1)
            }
            .sheet(isPresented: $showingSettings) { SettingsView() }
            .fullScreenCover(item: $brewingCoffee) { TastingEditView(coffee: $0) }
        }
    }

    private func featured(_ coffee: Coffee) -> some View {
        VStack(spacing: 0) {
            Button {
                navigation.coffeesPath.append(coffee)
            } label: {
                BagLabel(coffee: coffee, caption: coffee.lastCupDate == nil ? "New bag" : "Now drinking")
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opens coffee details")
            .padding(.bottom, 12)
            let layout = type >= .xxLarge ? AnyLayout(VStackLayout(spacing: 10))
                                          : AnyLayout(HStackLayout(spacing: 10))
            layout {
                BrewButton { brewingCoffee = coffee }
                newBagButton
                    .fixedSize(horizontal: type < .xxLarge, vertical: false)
            }
        }
        .printTheme(coffee.printStyle)
        .listRowInsets(EdgeInsets(top: 16, leading: 16, bottom: 6, trailing: 16))
        .listRowSeparator(.hidden)
        .swipeActions(edge: .trailing, allowsFullSwipe: false) { rowActions(coffee) }
    }

    private var newBagButton: some View {
        Button { showingNewCoffee = true } label: {
            HStack(spacing: 7) {
                Image(systemName: "plus").font(.body.weight(.medium))
                Text("New bag").font(.headline)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: 56)
            .overlay {
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .strokeBorder(Color.primary, lineWidth: 1.25)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("New bag")
        .accessibilityHint("Add a coffee by photo or by hand")
    }

    @ViewBuilder
    private func rowActions(_ coffee: Coffee) -> some View {
        Button("Delete", role: .destructive) { context.delete(coffee) }
        Button {
            withAnimation { coffee.isFinished.toggle() }
        } label: {
            if coffee.isFinished {
                Label("Reopen", systemImage: "arrow.uturn.backward")
            } else {
                Label("Finish", systemImage: "archivebox")
            }
        }
        .tint(.gray)
    }
}

struct CoffeeRow: View {
    let coffee: Coffee
    var body: some View {
        HStack(spacing: 12) {
            PrintTile(style: coffee.printStyle)
            VStack(alignment: .leading, spacing: 3) {
                Text(coffee.displayName).font(.headline).tracking(-0.4)
                if !coffee.roasterAndOrigin.isEmpty {
                    Text(coffee.roasterAndOrigin).font(.subheadline).foregroundStyle(Color.secondaryInk)
                }
                CoffeeStats(coffee: coffee).font(.footnote)
            }
            Spacer(minLength: 0)
            Image(systemName: "arrow.right").accessibilityHidden(true)
        }
        .padding(.vertical, 4)
    }
}

#Preview {
    CoffeeListView(darkMode: .constant(nil))
        .environment(AppNavigation())
        .modelContainer(SampleData.container)
}
