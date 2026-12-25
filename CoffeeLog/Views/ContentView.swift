import SwiftData
import SwiftUI

struct ContentView: View {
    @Environment(\.modelContext) private var context

    @State private var navigation = AppNavigation()

    var body: some View {
        TabView(selection: $navigation.tab) {
            Tab("Coffees", systemImage: "bag", value: AppTab.coffees) {
                CoffeeListView()
            }
            Tab("Cups", systemImage: "cup.and.saucer", value: AppTab.cups) {
                TastingHistoryView()
            }
            Tab("Insights", systemImage: "chart.bar.xaxis", value: AppTab.insights) {
                InsightsView()
            }
        }
        .overlay {
            if let cup = navigation.loggedCup, cup.isFirst {
                FirstCupCelebration(cup: cup, onDismiss: navigation.dismissConfirmation)
                    .id(cup.id)
                    .transition(.opacity.combined(with: .scale(scale: 0.92)))
            }
        }
        .environment(navigation)
        .task {
            SampleData.seedIfRequested(into: context)
            NoteText.cleanUpSavedNotes(in: context)
        }
    }
}

#Preview {
    ContentView()
        .modelContainer(SampleData.container)
}
