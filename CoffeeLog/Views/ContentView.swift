import SwiftData
import SwiftUI

extension EnvironmentValues {
    @Entry var inkTabHeight: CGFloat = 0
}

struct ContentView: View {
    @Environment(\.modelContext) private var context

    @AppStorage("darkMode") private var darkMode: Bool?
    @State private var navigation = AppNavigation()
    @State private var coffeesPath = NavigationPath()
    @State private var insightsPath = NavigationPath()
    @State private var tabHeight: CGFloat = 0

    var body: some View {
        @Bindable var navigation = navigation
        TabView(selection: $navigation.tab) {
            Tab("Home", image: "TabHome", value: AppTab.home) {
                HomeView(darkMode: $darkMode)
                    .toolbarVisibility(.hidden, for: .tabBar)
            }
            Tab("Coffees", image: "TabCoffees", value: AppTab.coffees) {
                CoffeeListView(path: $coffeesPath)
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
                    case .home: navigation.homePath = NavigationPath()
                    case .coffees: coffeesPath = NavigationPath()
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
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast

    private var selectionFill: Color {
        let strong = contrast == .increased
        return .black.opacity(scheme == .dark ? (strong ? 0.8 : 0.52) : (strong ? 0.19 : 0.09))
    }

    var body: some View {
        HStack(spacing: 0) {
            item(.home, "Home", .tabHome)
            item(.coffees, "Coffees", .tabCoffees)
            item(.insights, "Insights", .tabInsights)
        }
        .padding(4)
        .frame(maxWidth: 272)
        .background {
            Capsule()
                .fill(.white.opacity(scheme == .dark ? 0.09 : 0))
                .glassEffect(.regular, in: Capsule())
        }
        .animation(reduceMotion ? nil : .snappy(duration: 0.32), value: selection)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isTabBar)
        .padding(.horizontal, 15)
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity)
        .background {
            LinearGradient(colors: [.paper.opacity(0), .paper.opacity(0.7), .paper, .paper],
                           startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea(edges: .bottom)
                .allowsHitTesting(false)
        }
    }

    private func item(_ tab: AppTab, _ title: String, _ symbol: ImageResource) -> some View {
        let active = selection == tab
        return Button { select(tab) } label: {
            VStack(spacing: 3) {
                Image(symbol)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 25, height: 25)
                    .accessibilityHidden(true)
                Text(title)
                    .font(.caption.weight(active ? .semibold : .medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .foregroundStyle(Color.primary)
            .padding(.vertical, 4)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background {
                if active {
                    Capsule()
                        .fill(selectionFill)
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
