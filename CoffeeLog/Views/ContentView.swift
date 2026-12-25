import SwiftData
import SwiftUI

extension EnvironmentValues {
    @Entry var inkTabHeight: CGFloat = 0
}

struct ContentView: View {
    @Environment(\.modelContext) private var context

    @AppStorage("darkMode") private var darkMode: Bool?
    @State private var navigation = AppNavigation()
    @State private var cupsPath = NavigationPath()
    @State private var insightsPath = NavigationPath()
    @State private var tabHeight: CGFloat = 0

    var body: some View {
        @Bindable var navigation = navigation
        TabView(selection: $navigation.tab) {
            Tab("Coffees", image: "TabCoffees", value: AppTab.coffees) {
                CoffeeListView(darkMode: $darkMode)
                    .toolbarVisibility(.hidden, for: .tabBar)
            }
            Tab("Cups", image: "TabCups", value: AppTab.cups) {
                TastingHistoryView(path: $cupsPath)
                    .toolbarVisibility(.hidden, for: .tabBar)
            }
            Tab("Insights", image: "TabInsights", value: AppTab.insights) {
                InsightsView(path: $insightsPath)
                    .toolbarVisibility(.hidden, for: .tabBar)
            }
        }
        .toolbarVisibility(.hidden, for: .tabBar)
        .environment(\.inkTabHeight, tabHeight)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            InkTabBar { tab in
                if navigation.tab == tab {
                    switch tab {
                    case .coffees: navigation.coffeesPath = NavigationPath()
                    case .cups: cupsPath = NavigationPath()
                    case .insights: insightsPath = NavigationPath()
                    }
                } else {
                    navigation.tab = tab
                }
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { tabHeight = $0 }
        }
        .preferredColorScheme(darkMode.map { $0 ? .dark : .light })
        .tint(Color.accentColor)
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
            Coffee.assignMissingPrints(in: context)
            NoteText.cleanUpSavedNotes(in: context)
        }
    }
}

private struct InkTabBar: View {
    @Environment(AppNavigation.self) private var navigation
    private var selection: AppTab { navigation.tab }
    let select: (AppTab) -> Void
    @Namespace private var highlight
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        HStack(spacing: 4) {
            item(.coffees, "Coffees", .tabCoffees)
            item(.cups, "Cups", .tabCups)
            item(.insights, "Insights", .tabInsights)
        }
        .padding(5)
        .background {
            Color.clear.glassEffect(.regular, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        }
        .animation(reduceMotion ? nil : .snappy(duration: 0.16), value: selection)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isTabBar)
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
        .background {
            LinearGradient(colors: [.paper.opacity(0), .paper.opacity(0.8), .paper, .paper],
                           startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea(edges: .bottom)
                .allowsHitTesting(false)
        }
    }

    private func item(_ tab: AppTab, _ title: String, _ symbol: ImageResource) -> some View {
        let active = selection == tab
        let layout = type >= .xLarge ? AnyLayout(VStackLayout(spacing: 3))
                                     : AnyLayout(HStackLayout(spacing: 6))
        return Button { select(tab) } label: {
            layout {
                Image(symbol)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 22, height: 22)
                    .accessibilityHidden(true)
                Text(title).font(.footnote.weight(.semibold))
            }
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .foregroundStyle(active ? Color.paper : Color.primary)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background {
                if active {
                    RoundedRectangle(cornerRadius: 19, style: .continuous)
                        .fill(Color.primary)
                        .matchedGeometryEffect(id: "selection", in: highlight)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityShowsLargeContentViewer {
            Label { Text(title) } icon: { Image(symbol) }
        }
        .accessibilityAddTraits(active ? .isSelected : [])
    }
}

#Preview {
    ContentView()
        .modelContainer(SampleData.container)
}
