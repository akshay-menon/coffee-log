import SwiftData
import SwiftUI
import UIKit

struct CoffeeListView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Coffee.addedAt, order: .reverse) private var coffees: [Coffee]
    @State private var showingNewCoffee = false
    @State private var showingSettings = false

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
                        ForEach(coffees) { coffee in
                            NavigationLink(value: coffee) {
                                CoffeeRow(coffee: coffee)
                            }
                        }
                        .onDelete(perform: delete)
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
        }
    }

    private func delete(at offsets: IndexSet) {
        for index in offsets {
            context.delete(coffees[index])
        }
    }
}

struct CoffeeRow: View {
    let coffee: Coffee

    var body: some View {
        HStack(spacing: 12) {
            CoffeeThumbnail(data: coffee.photoData)
            VStack(alignment: .leading, spacing: 2) {
                Text(coffee.displayName)
                    .font(.headline)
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
