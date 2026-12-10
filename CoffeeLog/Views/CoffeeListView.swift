import SwiftData
import SwiftUI
import UIKit

struct CoffeeListView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Coffee.addedAt, order: .reverse) private var coffees: [Coffee]
    @State private var showingNewCoffee = false
    @State private var showingSettings = false
    @State private var brewingCoffee: Coffee?

    private var activeCoffees: [Coffee] { coffees.filter { !$0.isFinished } }
    private var finishedCoffees: [Coffee] { coffees.filter(\.isFinished) }

    var body: some View {
        NavigationStack {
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
                    List {
                        if !activeCoffees.isEmpty {
                            Section("Now drinking") {
                                ForEach(activeCoffees) { coffee in
                                    NavigationLink(value: coffee) {
                                        ActiveCoffeeRow(coffee: coffee) {
                                            brewingCoffee = coffee
                                        }
                                    }
                                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                        Button("Delete", role: .destructive) {
                                            context.delete(coffee)
                                        }
                                        Button {
                                            withAnimation { coffee.isFinished = true }
                                        } label: {
                                            Label("Finish", systemImage: "archivebox")
                                        }
                                        .tint(.orange)
                                    }
                                }
                            }
                        }

                        if !finishedCoffees.isEmpty {
                            Section("Finished") {
                                ForEach(finishedCoffees) { coffee in
                                    NavigationLink(value: coffee) {
                                        CoffeeRow(coffee: coffee)
                                    }
                                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                        Button("Delete", role: .destructive) {
                                            context.delete(coffee)
                                        }
                                        Button {
                                            withAnimation { coffee.isFinished = false }
                                        } label: {
                                            Label("Reopen", systemImage: "arrow.uturn.backward")
                                        }
                                        .tint(Color.accentColor)
                                    }
                                }
                            }
                        }
                    }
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
}

/// Rich row for bags currently in rotation, with freshness info and a one-tap Brew button.
struct ActiveCoffeeRow: View {
    let coffee: Coffee
    let onBrew: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            CoffeeThumbnail(data: coffee.photoData, size: 54)
            VStack(alignment: .leading, spacing: 3) {
                Text(coffee.displayName)
                    .font(.headline)
                    .fontDesign(.serif)
                    .lineLimit(1)
                let subtitle = [coffee.roaster, coffee.origin]
                    .filter { !$0.isEmpty }
                    .joined(separator: " · ")
                if !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                HStack(spacing: 6) {
                    if let average = coffee.averageRating {
                        Label(average.formatted(.number.precision(.fractionLength(1))), systemImage: "star.fill")
                            .foregroundStyle(.orange)
                    }
                    let count = coffee.tastings?.count ?? 0
                    Text(count == 1 ? "1 cup" : "\(count) cups")
                        .foregroundStyle(.secondary)
                    if let freshness = coffee.freshnessLabel {
                        Text("·")
                            .foregroundStyle(.tertiary)
                        Text(freshness)
                            .foregroundStyle(Color.accentColor)
                            .lineLimit(1)
                    }
                }
                .font(.caption)
            }
            Spacer(minLength: 4)
            Button {
                onBrew()
            } label: {
                Text("Brew")
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.bordered)
            .tint(Color.accentColor)
            .clipShape(Capsule())
        }
        .padding(.vertical, 4)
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
                Text([coffee.roaster, coffee.origin].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                HStack(spacing: 8) {
                    if let average = coffee.averageRating {
                        Label(average.formatted(.number.precision(.fractionLength(1))), systemImage: "star.fill")
                            .foregroundStyle(.orange)
                    }
                    let count = coffee.tastings?.count ?? 0
                    Text(count == 1 ? "1 cup" : "\(count) cups")
                        .foregroundStyle(.secondary)
                }
                .font(.caption)
            }
        }
        .padding(.vertical, 2)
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
        .modelContainer(SampleData.container)
}
