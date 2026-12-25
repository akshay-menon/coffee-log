import SwiftData
import SwiftUI
import UIKit

enum CoffeePage: String, CaseIterable {
    case about = "About", guide = "Guide", cups = "Cups"
}

struct CoffeeDetailView: View {
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.inkTabHeight) private var tabHeight
    let coffee: Coffee

    @State private var selectedPage: CoffeePage?
    @State private var guideLoader = CoffeeGuideLoader()
    private var page: CoffeePage {
        selectedPage ?? ((coffee.tastings ?? []).isEmpty ? .about : .cups)
    }

    @State private var editingCoffee = false
    @State private var loggingCup = false
    @State private var peekedRoasterNotes = false

    private var shouldHideRoasterNotes: Bool {
        (coffee.tastings ?? []).isEmpty && !peekedRoasterNotes
    }

    private var specTags: [String] {
        var tags: [String] = [coffee.roastLevel.label + " roast"]
        if !coffee.region.isEmpty { tags.append(coffee.region) }
        if !coffee.variety.isEmpty { tags.append(coffee.variety) }
        if !coffee.altitude.isEmpty { tags.append(coffee.altitude) }
        if !coffee.producer.isEmpty { tags.append(coffee.producer) }
        return tags
    }

    var body: some View {
        VStack(spacing: 0) {
            PrintList {
                splitLabel
                    .listRowSeparator(.hidden)
                if page == .about {
                    bagDetails
                    if !coffee.roasterNotes.isEmpty { roasterNotesSection }
                }
                if page == .cups {
                    cupsSection
                } else {
                    CoffeeGuideSections(coffee: coffee, page: page, loader: guideLoader)
                }
            }
            brewBottomBar
                .padding(.bottom, tabHeight)
        }
        .background(Color.paper)
        .task { await guideLoader.prepare(coffee) }
        .navigationTitle("Coffee details")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button("Edit") { editingCoffee = true }
                Menu {
                    Button {
                        withAnimation { coffee.isFinished.toggle() }
                    } label: {
                        Label(
                            coffee.isFinished ? "Mark bag not finished" : "Mark bag finished",
                            systemImage: coffee.isFinished ? "arrow.uturn.backward" : "archivebox"
                        )
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
            }
        }
        .sheet(isPresented: $editingCoffee) {
            CoffeeEditView(coffee: coffee)
        }
        .fullScreenCover(isPresented: $loggingCup) {
            TastingEditView(coffee: coffee)
        }
        .printTheme(coffee.printStyle)
    }

    // MARK: - Sections

    private var splitLabel: some View {
        let count = coffee.tastings?.count ?? 0
        let layout = type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                                              : AnyLayout(HStackLayout(spacing: 14))
        return VStack(spacing: 0) {
            layout {
                PrintTile(style: coffee.printStyle, size: 76)
                VStack(alignment: .leading, spacing: 4) {
                    Text([coffee.origin, coffee.process.label].filter { !$0.isEmpty }.joined(separator: " · "))
                        .printCaption()
                    Text(coffee.displayName).font(.title2.bold()).tracking(-0.7)
                    if !coffee.roaster.isEmpty { Text(coffee.roaster).font(.subheadline) }
                    if coffee.isFinished { Text("Finished").printCaption() }
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .foregroundStyle(.black)
            .background(coffee.printStyle.color)
            HStack(spacing: 0) {
                ForEach(CoffeePage.allCases, id: \.self) { tab in
                    let active = tab == page
                    let title = tab == .cups ? "\(count) \(count == 1 ? "cup" : "cups")" : tab.rawValue
                    Button { selectedPage = tab } label: {
                        Text(title)
                            .font(.headline)
                            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                            .multilineTextAlignment(.center)
                            .padding(.vertical, 6)
                            .frame(maxWidth: .infinity, minHeight: 46)
                            .foregroundStyle(active ? .black : Color.primary)
                            .background(active ? coffee.printStyle.color : Color.paper)
                            .overlay(alignment: .bottom) {
                                if active { Rectangle().fill(.black).frame(height: 3) }
                            }
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(active ? .isSelected : [])
                    .accessibilityShowsLargeContentViewer { Text(title) }
                }
            }
            .overlay(alignment: .bottom) { Rectangle().frame(height: 1) }
        }
    }

    private var bagDetails: some View {
        Section {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text(coffee.printStyle.serial).printCaption()
                    Spacer()
                    CoffeeStats(coffee: coffee)
                }
                Text(specTags.joined(separator: " · "))
                    .font(.subheadline)
                    .foregroundStyle(Color.secondaryInk)
                if let data = coffee.photoData {
                    BagPhoto(data: data, maxPixels: 780)
                        .frame(maxWidth: .infinity, maxHeight: 260)
                        .padding(.top, 12)
                        .accessibilityLabel("Bag photo")
                }
            }
            .padding(.vertical, 6)
        }
    }

    private var roasterNotesSection: some View {
        Section {
            if shouldHideRoasterNotes {
                Button {
                    withAnimation(.snappy) { peekedRoasterNotes = true }
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "eye.slash")
                            .foregroundStyle(.tint)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Hidden for blind tasting")
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(.primary)
                            Text("Log your first cup to reveal, or tap to peek.")
                                .font(.caption)
                                .foregroundStyle(Color.secondaryInk)
                        }
                        Spacer()
                        Text("Peek")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.tint)
                    }
                    .padding(.vertical, 4)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            } else {
                NoteChips(notes: coffee.roasterNotes)
                    .padding(.vertical, 4)
            }
        } header: {
            PrintHeading("Roaster's notes")
        }
    }

    @ViewBuilder
    private var cupsSection: some View {
        let cups = coffee.sortedTastings
        if cups.isEmpty {
            Text("No cups logged yet.").foregroundStyle(Color.secondaryInk)
        } else {
            DaybookRows(cups: cups, showsCoffee: false)
        }
    }

    private var brewBottomBar: some View {
        VStack(spacing: 0) {
            Divider()
            BrewButton { loggingCup = true }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
        }
        .background(Color.paper)
    }

}

#Preview {
    NavigationStack {
        CoffeeDetailView(coffee: SampleData.coffee)
    }
    .modelContainer(SampleData.container)
}
