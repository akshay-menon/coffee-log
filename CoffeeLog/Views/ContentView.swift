import SwiftData
import SwiftUI

struct ContentView: View {
    var body: some View {
        TabView {
            Tab("Coffees", systemImage: "bag") {
                CoffeeListView()
            }
            Tab("Cups", systemImage: "cup.and.saucer") {
                TastingHistoryView()
            }
        }
    }
}

#Preview {
    ContentView()
        .modelContainer(SampleData.container)
}
