import SwiftData
import SwiftUI

struct ContentView: View {
    @Environment(\.modelContext) private var context

    var body: some View {
        TabView {
            Tab("Coffees", systemImage: "bag") {
                CoffeeListView()
            }
            Tab("Cups", systemImage: "cup.and.saucer") {
                TastingHistoryView()
            }
        }
        .task { NoteText.cleanUpSavedNotes(in: context) }
    }
}

#Preview {
    ContentView()
        .modelContainer(SampleData.container)
}
