import SwiftData
import SwiftUI

struct TastingHistoryView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Tasting.date, order: .reverse) private var tastings: [Tasting]
    @State private var editingTasting: Tasting?

    var body: some View {
        NavigationStack {
            Group {
                if tastings.isEmpty {
                    ContentUnavailableView(
                        "No cups logged",
                        systemImage: "cup.and.saucer",
                        description: Text("Open a coffee and tap Log a cup.")
                    )
                } else {
                    List {
                        ForEach(tastings) { tasting in
                            Button {
                                editingTasting = tasting
                            } label: {
                                TastingRow(tasting: tasting)
                            }
                            .buttonStyle(.plain)
                        }
                        .onDelete(perform: delete)
                    }
                }
            }
            .navigationTitle("Cups")
            .sheet(item: $editingTasting) { tasting in
                if let coffee = tasting.coffee {
                    TastingEditView(coffee: coffee, tasting: tasting)
                }
            }
        }
    }

    private func delete(at offsets: IndexSet) {
        for index in offsets {
            context.delete(tastings[index])
        }
    }
}

struct TastingRow: View {
    let tasting: Tasting
    var showsCoffee = true

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                if showsCoffee {
                    Text(tasting.coffee?.displayName ?? "Unknown coffee")
                        .font(.headline)
                } else {
                    Text(tasting.date, format: .dateTime.weekday().day().month())
                        .font(.headline)
                }
                Spacer()
                if tasting.rating > 0 {
                    StarsDisplay(rating: tasting.rating)
                }
            }
            if showsCoffee {
                Text(tasting.date, format: .dateTime.weekday().day().month().year())
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if !tasting.flavorNotes.isEmpty {
                NoteChips(notes: tasting.flavorNotes) { tasting.matchLevel(forYourNote: $0) }
            }
            if !tasting.comments.isEmpty {
                Text(tasting.comments)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
    }
}

#Preview {
    TastingHistoryView()
        .modelContainer(SampleData.container)
}
