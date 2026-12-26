import SwiftData
import SwiftUI

private enum HomeRoute: Hashable {
    case allCups
}

struct HomeView: View {
    @Query(sort: \Coffee.addedAt, order: .reverse) private var coffees: [Coffee]
    @Environment(AppNavigation.self) private var navigation
    @Environment(\.colorScheme) private var scheme
    @Environment(\.inkTabHeight) private var tabHeight
    @Environment(\.dynamicTypeSize) private var type
    @Binding var darkMode: Bool?
    @State private var showingNewCoffee = false
    @State private var showingSettings = false
    @State private var brewingCoffee: Coffee?
    @State private var addingNotes: Tasting?

    var body: some View {
        @Bindable var navigation = navigation
        let available = coffees.filter { !$0.isFinished }
        let current = available.first { $0.persistentModelID == navigation.featuredBagID }
            ?? available.compactMap { bag in bag.lastCupDate.map { (bag, $0) } }.max { $0.1 < $1.1 }?.0
            ?? available.first
        NavigationStack(path: $navigation.homePath) {
            PrintList {
                PrintMasthead(title: "Home") {
                    if available.count > 1, let current {
                        Menu {
                            ForEach(available) { bag in
                                Button {
                                    navigation.featuredBagID = bag.persistentModelID
                                } label: {
                                    if bag == current {
                                        Label(bag.displayName, systemImage: "checkmark")
                                    } else {
                                        Text(bag.displayName)
                                    }
                                }
                            }
                        } label: {
                            Image(systemName: "arrow.triangle.2.circlepath")
                                .frame(width: 44, height: 44).contentShape(Rectangle())
                        }
                        .accessibilityLabel("Switch coffee")
                        .accessibilityValue(current.displayName)
                    }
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
                    if let current {
                        featured(current)
                    } else {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("All bags finished").font(.title2.bold())
                            Text("Add a bag or reopen one in Coffees.").foregroundStyle(Color.secondaryInk)
                            newBagButton
                        }
                        .listRowSeparator(.hidden)
                    }
                    RecentCups(addingNotes: $addingNotes)
                }
            }
            .onChange(of: available.map(\.persistentModelID)) { _, ids in
                if let id = navigation.featuredBagID, !ids.contains(id) { navigation.featuredBagID = nil }
            }
            .indexMastheadBackground()
            .toolbar(.hidden, for: .navigationBar)
            .overlay(alignment: .bottom) {
                if let cup = navigation.loggedCup, !cup.isFirst {
                    CupLoggedSnackbar(cup: cup)
                        .padding(.bottom, tabHeight)
                        .id(cup.id)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                        .allowsHitTesting(false)
                }
            }
            .navigationDestination(for: HomeRoute.self) { _ in TastingHistoryView() }
            .navigationDestination(for: Tasting.self) { TastingDetailView(tasting: $0) }
            .navigationDestination(for: Coffee.self) { CoffeeDetailView(coffee: $0) }
            .sheet(isPresented: $showingNewCoffee) {
                CoffeeEditView(coffee: nil, newNumber: (coffees.compactMap(\.printNumber).max() ?? 0) + 1)
            }
            .sheet(isPresented: $showingSettings) { SettingsView() }
            .sheet(item: $addingNotes) { cup in
                if let coffee = cup.coffee { TastingEditView(coffee: coffee, tasting: cup) }
            }
            .fullScreenCover(item: $brewingCoffee) { TastingEditView(coffee: $0) }
        }
    }

    private func featured(_ coffee: Coffee) -> some View {
        VStack(spacing: 0) {
            Button {
                navigation.homePath.append(coffee)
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
        .swipeActions(edge: .trailing, allowsFullSwipe: false) { BagActions(coffee: coffee) }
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
}

private struct RecentCups: View {
    private static let previewLimit = 4
    @Environment(AppNavigation.self) private var navigation
    @Environment(\.dynamicTypeSize) private var type
    @Query private var cups: [Tasting]
    @Binding var addingNotes: Tasting?

    init(addingNotes: Binding<Tasting?>) {
        _addingNotes = addingNotes
        var latest = FetchDescriptor<Tasting>(sortBy: [SortDescriptor(\.date, order: .reverse)])
        latest.fetchLimit = 3
        _cups = Query(latest)
    }

    var body: some View {
        HStack {
            PrintHeading("Recent cups")
            Spacer()
            if !cups.isEmpty {
                NavigationLink(value: HomeRoute.allCups) {
                    HStack(spacing: 4) {
                        Text("All cups")
                        Image(systemName: "chevron.right").font(.caption.bold())
                    }
                    .font(.subheadline.weight(.semibold))
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .navigationLinkIndicatorVisibility(.hidden)
                .buttonStyle(.plain)
            }
        }
        .overlay(alignment: .bottom) { Rectangle().frame(height: 1) }
        .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16))
        .listRowSeparator(.hidden)

        if cups.isEmpty {
            Text("Your last three cups will appear here after you brew.")
                .foregroundStyle(Color.secondaryInk)
                .listRowSeparator(.hidden)
        }
        ForEach(cups.prefix(3)) { cup in
            recentRow(cup)
                .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16))
        }
    }

    private func recentRow(_ cup: Tasting) -> some View {
        let needsNotes = !cup.hasTastingNotes && cup.coffee != nil
        let highlighted = needsNotes && cup == cups.first
        let style = cup.coffee?.printStyle ?? BagPrint(number: 1)
        let layout = type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
                                              : AnyLayout(HStackLayout(spacing: 8))
        return layout {
            Button {
                navigation.homePath.append(cup)
            } label: {
                HStack(spacing: 9) {
                    if !highlighted && !type.isAccessibilitySize {
                        VStack(spacing: 0) {
                            Text(cup.date, format: .dateTime.day(.twoDigits)).font(.title3.bold().monospacedDigit())
                            Text(cup.date, format: .dateTime.weekday(.abbreviated)).printCaption()
                        }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(cup.date.formatted(date: .abbreviated, time: .shortened))
                    }
                    PrintTile(style: style, size: 36)
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(alignment: .firstTextBaseline, spacing: 4) {
                            Text(cup.coffee?.displayName ?? "Unknown coffee")
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity, alignment: .leading)
                            if !needsNotes && !type.isAccessibilitySize { CupRating(rating: cup.rating) }
                        }
                        if type.isAccessibilitySize {
                            Text(cup.date, format: .dateTime.day().month().hour().minute())
                                .font(.footnote)
                            CupRating(rating: cup.rating)
                        }
                        summary(cup, highlighted: highlighted)
                            .font(.footnote)
                            .foregroundStyle(Color.secondaryInk)
                            .lineLimit(type.isAccessibilitySize ? nil : 2)
                    }
                    .lineLimit(nil)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .multilineTextAlignment(.leading)
                .frame(minHeight: 52)
                .padding(.vertical, needsNotes ? 0 : 9)
                .contentShape(Rectangle())
            }
            .accessibilityHint("Opens cup details")
            if needsNotes {
                Button { addingNotes = cup } label: {
                    HStack(spacing: 4) {
                        Text("Add notes").font(.footnote.weight(.semibold))
                        if !highlighted { Image(systemName: "chevron.right").font(.caption2.bold()) }
                    }
                    .padding(.horizontal, highlighted ? 12 : 0)
                    .padding(.vertical, 9)
                    .foregroundStyle(highlighted ? Color.paper : Color.primary)
                    .background(highlighted ? Color.primary : .clear, in: Capsule())
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .accessibilityLabel("Add tasting notes for \(cup.coffee?.displayName ?? "this cup")")
            }
        }
        .buttonStyle(.plain)
        .padding(.horizontal, highlighted ? 10 : 0)
        .padding(.vertical, highlighted ? 4 : 0)
        .background(highlighted ? style.color.opacity(0.18) : .clear)
        .padding(.top, highlighted ? 6 : 0)
    }

    @ViewBuilder
    private func summary(_ cup: Tasting, highlighted: Bool) -> some View {
        if !cup.flavorNotes.isEmpty {
            let notes = cup.flavorNotes.prefix(type.isAccessibilitySize ? cup.flavorNotes.count : Self.previewLimit)
            // Keep multi-word flavors together and balance a four-note preview across two lines.
            let whole = notes.map { $0.replacingOccurrences(of: " ", with: "\u{00a0}") }
            ViewThatFits(in: .horizontal) {
                Text(whole.joined(separator: ", ")).fixedSize()
                if whole.count == 4 {
                    Text(whole.prefix(2).joined(separator: ", ") + ",\n" + whole.suffix(2).joined(separator: ", "))
                        .fixedSize()
                }
                Text(whole.joined(separator: ", "))
            }
        } else if !cup.tastingDescription.isEmpty {
            Text(cup.tastingDescription)
        } else {
            let weights = "\(cup.doseGrams.formatted()) g · \(cup.waterGrams.formatted()) g"
            if highlighted && !type.isAccessibilitySize {
                let timestamp = Calendar.current.isDateInToday(cup.date)
                    ? cup.date.formatted(date: .omitted, time: .shortened)
                    : cup.date.formatted(.dateTime.day().month(.abbreviated).hour().minute())
                Text(timestamp + " · " + weights)
            } else {
                Text(weights + " · \(cup.waterTempC.formatted()) °C")
            }
        }
    }
}

#Preview {
    HomeView(darkMode: .constant(nil))
        .environment(AppNavigation())
        .modelContainer(SampleData.container)
}
