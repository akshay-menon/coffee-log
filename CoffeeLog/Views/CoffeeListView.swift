import SwiftData
import SwiftUI

struct CoffeeListView: View {
    @Binding var path: NavigationPath
    @Query(sort: \Coffee.addedAt, order: .reverse) private var coffees: [Coffee]
    @State private var showingNewCoffee = false
    @State private var brewingCoffee: Coffee?

    private var orderedBags: [Coffee] {
        // Read each relationship once, outside the sort comparisons.
        coffees.map { ($0, $0.lastCupDate ?? $0.addedAt) }
            .sorted { $0.1 > $1.1 }
            .map(\.0)
    }

    var body: some View {
        let bags = orderedBags
        NavigationStack(path: $path) {
            PrintList {
                PrintMasthead(title: "Coffees") {
                    Button { showingNewCoffee = true } label: {
                        Image(systemName: "plus")
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel("New bag")
                }
                .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16))
                .listRowSeparator(.hidden)

                if bags.isEmpty {
                    ContentUnavailableView {
                        Label("No coffees yet", systemImage: "bag")
                    } description: {
                        Text("Add your first bag to start brewing.")
                    } actions: {
                        PrintAction(title: "New bag") { showingNewCoffee = true }
                    }
                    .listRowSeparator(.hidden)
                } else {
                    group("Currently drinking", bags: bags.filter { !$0.isFinished })
                    group("Finished", bags: bags.filter(\.isFinished))
                }
            }
            .indexMastheadBackground()
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: Coffee.self) { CoffeeDetailView(coffee: $0) }
            .navigationDestination(for: Tasting.self) { TastingDetailView(tasting: $0) }
            .sheet(isPresented: $showingNewCoffee) {
                CoffeeEditView(coffee: nil, newNumber: (coffees.compactMap(\.printNumber).max() ?? 0) + 1)
            }
            .fullScreenCover(item: $brewingCoffee) { TastingEditView(coffee: $0) }
        }
    }

    @ViewBuilder
    private func group(_ title: String, bags: [Coffee]) -> some View {
        if !bags.isEmpty {
            HStack {
                Text(title)
                Spacer()
                Text(String(format: "%02d", bags.count))
            }
            .printCaption()
            .padding(.bottom, 7)
            .overlay(alignment: .bottom) { Rectangle().frame(height: 1) }
            .accessibilityAddTraits(.isHeader)
            .listRowInsets(EdgeInsets(top: 12, leading: 16, bottom: 0, trailing: 16))
            .listRowSeparator(.hidden)

            ForEach(bags) { coffee in
                Button { path.append(coffee) } label: {
                    CoffeeRow(coffee: coffee)
                }
                .accessibilityHint("Opens coffee details")
                .buttonStyle(.plain)
                .swipeActions(edge: .leading) {
                    Button("Brew", systemImage: "cup.and.saucer.fill") { brewingCoffee = coffee }
                        .tint(.black)
                }
                .swipeActions(edge: .trailing, allowsFullSwipe: false) { BagActions(coffee: coffee) }
            }
        }
    }
}

private struct CoffeeRow: View {
    @Environment(\.dynamicTypeSize) private var type
    let coffee: Coffee

    var body: some View {
        let count = coffee.tastings?.count ?? 0
        let cups = count == 0 ? "Unbrewed" : count == 1 ? "1 cup" : "\(count) cups"
        let layout = type >= .xxLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
                                     : AnyLayout(HStackLayout(spacing: 8))
        HStack(spacing: 12) {
            if !type.isAccessibilitySize { PrintTile(style: coffee.printStyle) }
            VStack(alignment: .leading, spacing: 3) {
                layout {
                    Text(coffee.displayName).font(.headline).tracking(-0.4)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if let average = coffee.averageRating {
                        let score = average.formatted(.number.precision(.fractionLength(1)))
                        Text("\(Image(systemName: "star.fill")) \(score)")
                            .font(.subheadline.weight(.semibold).monospacedDigit())
                            .fixedSize()
                            .accessibilityLabel("Average rating \(score) out of 5")
                    }
                }
                if !coffee.roasterAndOrigin.isEmpty {
                    Text(coffee.roasterAndOrigin).font(.subheadline).foregroundStyle(Color.secondaryInk)
                }
                Text([coffee.process.label, coffee.roastLevel.label, cups].joined(separator: " · "))
                    .font(.footnote.weight(.medium))
            }
            Image(systemName: "arrow.right").accessibilityHidden(true)
        }
        .multilineTextAlignment(.leading)
        .padding(.vertical, 4)
        .contentShape(Rectangle())
    }
}

/// Shared by the featured bag and the library.
struct BagActions: View {
    @Environment(\.modelContext) private var context
    let coffee: Coffee

    var body: some View {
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

#Preview {
    @Previewable @State var path = NavigationPath()
    CoffeeListView(path: $path)
        .modelContainer(SampleData.container)
}
