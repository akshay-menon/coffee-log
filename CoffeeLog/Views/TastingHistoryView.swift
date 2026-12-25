import SwiftData
import SwiftUI

struct TastingHistoryView: View {
    @Binding var path: NavigationPath
    @State private var favoritesOnly = false

    var body: some View {
        NavigationStack(path: $path) {
            Daybook(favoritesOnly: $favoritesOnly)
                .indexMastheadBackground()
                .toolbar(.hidden, for: .navigationBar)
                .navigationDestination(for: Tasting.self) { TastingDetailView(tasting: $0) }
        }
    }
}

/// Insights opens this same journal scoped to cups behind a particular note.
struct Daybook: View {
    @Environment(\.dynamicTypeSize) private var type
    @Binding private var favoritesOnly: Bool
    @Query private var tastings: [Tasting]
    private let note: String?

    init(favoritesOnly: Binding<Bool>, note: String? = nil) {
        self._favoritesOnly = favoritesOnly
        self.note = note
        let filter: Predicate<Tasting>? = favoritesOnly.wrappedValue ? #Predicate { $0.rating >= 4 } : nil
        _tastings = Query(filter: filter, sort: \Tasting.date, order: .reverse)
    }

    var body: some View {
        let cups = note.map { flavor in
            tastings.filter { $0.flavorNotes.contains(flavor) && $0.coffee != nil }
        } ?? tastings
        PrintList {
            if let note {
                VStack(alignment: .leading, spacing: 6) {
                    Text(note).font(.largeTitle.bold()).tracking(-1)
                    Text("\(cups.count) \(cups.count == 1 ? "cup" : "cups") rated 4★ or higher")
                        .foregroundStyle(Color.secondaryInk)
                }
            } else {
                PrintMasthead(title: "Cups") {
                    Text("\(cups.count) \(favoritesOnly ? "shown" : "logged")").printCaption()
                }
                .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16))
                .listRowSeparator(.hidden)
                if !cups.isEmpty || favoritesOnly {
                    let layout = type.isAccessibilitySize
                        ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
                        : AnyLayout(HStackLayout())
                    layout {
                        if let first = cups.first {
                            Text(first.date, format: .dateTime.month(.wide).year()).printCaption()
                        }
                        if !type.isAccessibilitySize { Spacer() }
                        Button {
                            favoritesOnly.toggle()
                        } label: {
                            HStack(spacing: 4) {
                                if favoritesOnly || !type.isAccessibilitySize {
                                    Image(systemName: "checkmark").opacity(favoritesOnly ? 1 : 0)
                                }
                                Text("4\(Image(systemName: "star.fill")) & up")
                            }
                            .font(.subheadline.weight(.semibold))
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("4 stars and up")
                        .accessibilityValue(favoritesOnly ? "On" : "Off")
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, type.isAccessibilitySize ? 8 : 0)
                    .overlay(alignment: .bottom) { Rectangle().frame(height: 1) }
                    .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16))
                    .listRowSeparator(.hidden)
                }
            }
            if cups.isEmpty {
                ContentUnavailableView(
                    favoritesOnly ? "No matching cups" : "No cups logged",
                    systemImage: "cup.and.saucer",
                    description: Text(favoritesOnly ? "No cups match this selection." : "Open a coffee and tap Brew a cup.")
                )
                .listRowSeparator(.hidden)
            } else {
                DaybookRows(cups: cups, showFirstMonth: note != nil)
            }
        }
    }
}

struct DaybookRows: View {
    @Environment(\.modelContext) private var context
    let cups: [Tasting]
    var showFirstMonth = true
    var showsCoffee = true

    var body: some View {
        // One lazy List row per cup. Only visible rows need dates, artwork and notes.
        ForEach(cups.enumerated(), id: \.element.persistentModelID) { index, cup in
            VStack(alignment: .leading, spacing: 8) {
                if index == 0 ? showFirstMonth : !Calendar.current.isDate(
                    cup.date, equalTo: cups[index - 1].date, toGranularity: .month
                ) {
                    Text(cup.date, format: .dateTime.month(.wide).year())
                        .printCaption()
                        .padding(.top, 6)
                        .padding(.bottom, 8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .overlay(alignment: .bottom) { Rectangle().frame(height: 1) }
                        .accessibilityAddTraits(.isHeader)
                }
                NavigationLink(value: cup) {
                    TastingRow(tasting: cup, showsCoffee: showsCoffee)
                }
                .navigationLinkIndicatorVisibility(.hidden)
            }
        }
        .onDelete { offsets in
            for index in offsets { context.delete(cups[index]) }
        }
    }
}

struct CupRating: View {
    let rating: Int

    var body: some View {
        if rating > 0 {
            Text("\(Image(systemName: "star.fill")) \(Double(rating).formatted(.number.precision(.fractionLength(1))))")
                .font(.headline.monospacedDigit())
                .fixedSize()
                .accessibilityLabel("Rated \(rating) out of 5")
        }
    }
}

private struct TastingRow: View {
    @Environment(\.dynamicTypeSize) private var type
    let tasting: Tasting
    let showsCoffee: Bool

    var body: some View {
        let notes = tasting.flavorNotes.joined(separator: "\u{00A0}· ")
        let comment = tasting.comments.isEmpty ? tasting.tastingDescription : tasting.comments
        VStack(alignment: .leading, spacing: 6) {
            if type >= .xxLarge {
                HStack(spacing: 10) {
                    stamp
                    Spacer(minLength: 0)
                    CupRating(rating: tasting.rating)
                }
                title
                details(notes, comment: comment)
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 12) {
                        stamp
                        VStack(alignment: .leading, spacing: 4) {
                            heading
                            details(notes, comment: comment)
                        }
                    }
                    // Long names and flavor lists can use the entire row below the heading.
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 12) {
                            stamp
                            heading
                        }
                        details(notes, comment: comment)
                    }
                }
            }

            if !comment.isEmpty {
                let excerpt = firstSentence(of: comment)
                Text(excerpt ?? comment)
                    .foregroundStyle(Color.secondaryInk)
                if excerpt != nil {
                    Text("Read full note\u{00A0}\(Image(systemName: "arrow.right"))")
                        .font(.subheadline.weight(.semibold))
                }
            }
        }
        .font(.subheadline)
        .foregroundStyle(Color.primary)
        .lineLimit(nil)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 5)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private var stamp: some View {
        HStack(spacing: 10) {
            VStack(spacing: 0) {
                Text(tasting.date, format: .dateTime.day(.twoDigits))
                    .font(.title.bold().monospacedDigit()).tracking(-1)
                Text(tasting.date, format: .dateTime.weekday(.abbreviated))
                    .printCaption()
            }
            if showsCoffee, let coffee = tasting.coffee {
                PrintTile(style: coffee.printStyle, size: 40)
            }
        }
        .fixedSize()
    }

    private var title: some View {
        Group {
            if showsCoffee {
                Text(tasting.coffee?.displayName ?? "Unknown coffee")
            } else {
                Text(tasting.date, format: .dateTime.hour().minute())
            }
        }
        .font(.headline)
    }

    private var heading: some View {
        HStack(alignment: .firstTextBaseline) {
            title
            Spacer(minLength: 4)
            CupRating(rating: tasting.rating)
        }
    }

    @ViewBuilder
    private func details(_ notes: String, comment: String) -> some View {
        if !notes.isEmpty {
            Text(notes)
        } else if comment.isEmpty {
            Text("\(tasting.doseGrams.formatted()) g · \(tasting.waterGrams.formatted()) g · \(tasting.waterTempC.formatted()) °C")
        }
    }

    /// Keep a long journal entry scannable without rewriting it or slicing through a sentence.
    /// Single-sentence entries and unpunctuated voice notes always wrap in full.
    private func firstSentence(of comment: String) -> String? {
        let limit = 180
        guard !comment.dropFirst(limit).isEmpty else { return nil }
        var excerpt: String?
        comment.enumerateSubstrings(in: comment.startIndex..., options: .bySentences) { sentence, _, _, stop in
            stop = true
            if let sentence, sentence.count <= limit {
                excerpt = sentence.trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
        return excerpt
    }
}

#Preview {
    @Previewable @State var path = NavigationPath()
    TastingHistoryView(path: $path)
        .modelContainer(SampleData.container)
}
