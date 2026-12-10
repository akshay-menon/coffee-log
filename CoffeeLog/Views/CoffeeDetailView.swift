import SwiftData
import SwiftUI
import UIKit

struct CoffeeDetailView: View {
    @Environment(\.modelContext) private var context
    let coffee: Coffee

    @State private var editingCoffee = false
    @State private var loggingCup = false
    @State private var peekedRoasterNotes = false

    private var shouldHideRoasterNotes: Bool {
        coffee.sortedTastings.isEmpty && !peekedRoasterNotes
    }

    private var subtitleLine: String {
        [coffee.roaster, [coffee.region, coffee.origin].filter { !$0.isEmpty }.joined(separator: ", ")]
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
    }

    private var specTags: [String] {
        var tags: [String] = [coffee.process.label, coffee.roastLevel.label + " roast"]
        if !coffee.variety.isEmpty { tags.append(coffee.variety) }
        if !coffee.altitude.isEmpty { tags.append(coffee.altitude) }
        if !coffee.producer.isEmpty { tags.append(coffee.producer) }
        return tags
    }

    var body: some View {
        List {
            heroSection

            if !coffee.roasterNotes.isEmpty {
                roasterNotesSection
            }

            CoffeeGuideSections(coffee: coffee)

            cupsSection
        }
        .navigationTitle(coffee.displayName)
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(for: Tasting.self) { tasting in
            TastingDetailView(tasting: tasting)
        }
        .safeAreaInset(edge: .bottom) {
            brewBottomBar
        }
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button("Edit") { editingCoffee = true }
                Menu {
                    Button {
                        withAnimation { coffee.isFinished.toggle() }
                    } label: {
                        Label(
                            coffee.isFinished ? "Move to Now drinking" : "Mark bag finished",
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
        .sheet(isPresented: $loggingCup) {
            TastingEditView(coffee: coffee)
        }
    }

    // MARK: - Sections

    private var heroSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 14) {
                if let data = coffee.photoData, let image = UIImage(data: data) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(maxWidth: .infinity)
                        .frame(height: 210)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                }

                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .top) {
                        Text(coffee.displayName)
                            .font(.title2.weight(.semibold))
                            .fontDesign(.serif)
                        Spacer()
                        if coffee.isFinished {
                            Text("Finished")
                                .font(.caption2.weight(.semibold))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(Color(.tertiarySystemFill), in: Capsule())
                                .foregroundStyle(.secondary)
                        }
                    }

                    if !subtitleLine.isEmpty {
                        Text(subtitleLine)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }

                HStack(spacing: 12) {
                    if let average = coffee.averageRating {
                        Label(average.formatted(.number.precision(.fractionLength(1))), systemImage: "star.fill")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.orange)
                    }
                    let count = coffee.tastings?.count ?? 0
                    Text(count == 1 ? "1 cup" : "\(count) cups")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    if let freshness = coffee.freshnessLabel {
                        Text("·")
                            .foregroundStyle(.tertiary)
                        Label(freshness, systemImage: "flame")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(Color.accentColor)
                    }
                }

                FlowLayout(spacing: 6) {
                    ForEach(specTags, id: \.self) { tag in
                        Text(tag)
                            .font(.caption.weight(.medium))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Color(.tertiarySystemFill), in: Capsule())
                            .foregroundStyle(.secondary)
                    }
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
                            .foregroundStyle(Color.accentColor)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Hidden for blind tasting")
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(.primary)
                            Text("Log your first cup to reveal, or tap to peek.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text("Peek")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(Color.accentColor)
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
            Text("Roaster's notes")
        }
    }

    private var cupsSection: some View {
        Section {
            if coffee.sortedTastings.isEmpty {
                Text("No cups logged yet.")
                    .foregroundStyle(.secondary)
            }
            ForEach(coffee.sortedTastings) { tasting in
                NavigationLink(value: tasting) {
                    TastingRow(tasting: tasting, showsCoffee: false)
                }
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

    private var brewBottomBar: some View {
        VStack(spacing: 0) {
            Divider()
            Button {
                loggingCup = true
            } label: {
                Label("Brew a cup", systemImage: "cup.and.saucer.fill")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
            }
            .buttonStyle(.borderedProminent)
            .clipShape(Capsule())
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
        }
        .background(.bar)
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
