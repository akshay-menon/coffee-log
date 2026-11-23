import SwiftData
import SwiftUI
import UIKit

struct CoffeeDetailView: View {
    @Environment(\.modelContext) private var context
    let coffee: Coffee

    @State private var editingCoffee = false
    @State private var loggingCup = false
    @State private var editingTasting: Tasting?

    var body: some View {
        List {
            Section {
                Button {
                    loggingCup = true
                } label: {
                    Label("Log a cup", systemImage: "plus")
                        .labelStyle(.titleAndIcon)
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            }

            if let data = coffee.photoData, let image = UIImage(data: data) {
                Section {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(height: 220)
                        .clipped()
                        .listRowInsets(EdgeInsets())
                }
            }

            Section("Details") {
                detailRow("Roaster", coffee.roaster)
                detailRow("Origin", coffee.origin)
                detailRow("Region", coffee.region)
                detailRow("Producer", coffee.producer)
                detailRow("Variety", coffee.variety)
                detailRow("Altitude", coffee.altitude)
                LabeledContent("Process", value: coffee.process.label)
                LabeledContent("Roast", value: coffee.roastLevel.label)
                if let roastDate = coffee.roastDate {
                    LabeledContent("Roasted") {
                        Text(roastDate, format: .dateTime.day().month().year())
                    }
                }
            }

            if !coffee.roasterNotes.isEmpty {
                Section("Roaster's notes") {
                    NoteChips(notes: coffee.roasterNotes)
                        .padding(.vertical, 4)
                }
            }

            CoffeeGuideSections(coffee: coffee)

            Section {
                if coffee.sortedTastings.isEmpty {
                    Text("No cups yet.")
                        .foregroundStyle(.secondary)
                }
                ForEach(coffee.sortedTastings) { tasting in
                    Button {
                        editingTasting = tasting
                    } label: {
                        TastingRow(tasting: tasting, showsCoffee: false)
                    }
                    .buttonStyle(.plain)
                }
                .onDelete(perform: deleteTastings)
            } header: {
                Text("Cups")
            } footer: {
                if coffee.sortedTastings.contains(where: { $0.hasRoasterMatches }) {
                    Text("✓ outlined notes match the roaster's exactly; ≈ dashed ones are in the same flavor family.")
                }
            }
        }
        .navigationTitle(coffee.displayName)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            Button("Edit") { editingCoffee = true }
        }
        .sheet(isPresented: $editingCoffee) {
            CoffeeEditView(coffee: coffee)
        }
        .sheet(isPresented: $loggingCup) {
            TastingEditView(coffee: coffee)
        }
        .sheet(item: $editingTasting) { tasting in
            TastingEditView(coffee: coffee, tasting: tasting)
        }
    }

    @ViewBuilder
    private func detailRow(_ label: String, _ value: String) -> some View {
        if !value.isEmpty {
            LabeledContent(label, value: value)
        }
    }

    private func deleteTastings(at offsets: IndexSet) {
        let tastings = coffee.sortedTastings
        for index in offsets {
            context.delete(tastings[index])
        }
    }
}

#Preview {
    NavigationStack {
        CoffeeDetailView(coffee: SampleData.coffee)
    }
    .modelContainer(SampleData.container)
}
