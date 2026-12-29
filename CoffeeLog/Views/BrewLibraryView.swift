import SwiftData
import SwiftUI

struct BrewLibraryView: View {
    private enum Shelf: String, CaseIterable { case recipes = "Recipes", principles = "Principles" }
    @State private var shelf = Shelf.recipes

    var body: some View {
        PrintList {
            PrintTabs(options: Shelf.allCases, selection: shelf, color: BagPrint(number: 6).color,
                      select: { shelf = $0 }) { $0.rawValue }
                .listRowSeparator(.hidden)
            let rows = shelf == .recipes ? BrewLibrary.recipes : BrewLibrary.principles
            ForEach(Array(rows.enumerated()), id: \.element.id) { index, reference in
                HStack(alignment: .top, spacing: 12) {
                    PrintTile(style: BagPrint(number: index + (shelf == .recipes ? 1 : 11)), size: 42)
                    ReferenceRow(reference: reference)
                }
                .padding(.vertical, 8)
            }
        }
        .navigationTitle("AeroPress library")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct BrewSources: View {
    let sources: [BrewReference]
    var title: LocalizedStringKey = "Sources"
    @State private var expanded = false

    var body: some View {
        DisclosureGroup(title, isExpanded: $expanded) {
            VStack(alignment: .leading, spacing: 14) {
                ForEach(sources) { source in
                    ReferenceRow(reference: source)
                }
            }
            .padding(.vertical, 8)
        }
    }
}

private struct ReferenceRow: View {
    let reference: BrewReference

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            if let match = reference.match {
                Text(verbatim: match.rawValue).printCaption()
            }
            Text(verbatim: reference.title).font(.headline)
            Text(verbatim: reference.detail)
                .font(.subheadline).foregroundStyle(Color.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
            Link(destination: reference.url) {
                HStack(spacing: 4) {
                    Text(verbatim: reference.publisher)
                    Image(systemName: "arrow.up.right").font(.caption.bold())
                }
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Color.primary)
                .padding(.vertical, 4)
            }
            .buttonStyle(.borderless)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

#Preview {
    NavigationStack { BrewLibraryView() }
        .modelContainer(SampleData.container)
}
