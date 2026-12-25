import SwiftUI
import UIKit

struct NoteChip: View {
    @Environment(\.bagPrint) private var style
    let note: String
    var isSelected = false
    /// Exact matches get a solid outline and ✓, close ones a thinner outline and ≈, approximate ones a dashed outline and ~.
    var match: NoteMatchLevel = .none

    var body: some View {
        let color = style.color
        HStack(spacing: 4) {
            switch match {
            case .exact:
                Image(systemName: "checkmark").font(.caption2.bold())
            case .close:
                Text("≈").font(.caption.bold())
            case .approximate:
                Text("~").font(.caption.bold())
            case .none:
                EmptyView()
            }
            if isSelected {
                Image(systemName: "checkmark").font(.caption.bold())
            }
            Text(note)
        }
        .font(.subheadline)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(isSelected ? color : color.opacity(0.16))
        .foregroundStyle(isSelected ? Color.black : Color.primary)
        .overlay {
            switch match {
            case .exact:
                Rectangle().strokeBorder(Color.primary, lineWidth: 1.5)
            case .close:
                Rectangle().strokeBorder(Color.primary, lineWidth: 1)
            case .approximate:
                Rectangle().strokeBorder(Color.primary, style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
            case .none:
                EmptyView()
            }
        }
    }
}

/// A wrapping row of read-only chips.
struct NoteChips: View {
    let notes: [String]
    var matchLevel: (String) -> NoteMatchLevel = { _ in .none }

    var body: some View {
        FlowLayout(spacing: 6) {
            ForEach(notes, id: \.self) { note in
                NoteChip(note: note, match: matchLevel(note))
            }
        }
    }
}

/// The roaster's notes, each marked with how near you came, and an overall match score, with an
/// optional staggered reveal.
struct RoasterComparison: View {
    let matches: [NoteMatch]
    var animateReveal = true

    @State private var revealedCount = 0
    @State private var celebrateTrigger = false

    private var hitCount: Int { matches.filter { $0.level > .none }.count }

    private var scoreLabel: String {
        NoteMatcher.score(matches).formatted(.percent.precision(.fractionLength(0)))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    if hitCount > 0 {
                        Image(systemName: NoteMatcher.score(matches) == 1 ? "checkmark.seal.fill" : "checkmark.circle.fill")
                            .foregroundStyle(.tint)
                            .font(.subheadline)
                    }
                    Text(headline)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(hitCount > 0 ? Color.primary : Color(.secondaryLabel))
                }
                if hitCount > 0 {
                    Text(breakdown)
                        .font(.caption)
                        .foregroundStyle(Color.secondaryInk)
                }
            }

            FlowLayout(spacing: 6) {
                ForEach(Array(matches.enumerated()), id: \.element.id) { index, match in
                    let isVisible = !animateReveal || index < revealedCount
                    NoteChip(note: match.producerNote, match: match.level)
                        .opacity(isVisible ? 1 : 0)
                        .scaleEffect(isVisible ? 1 : 0.85)
                        .animation(.spring(response: 0.35, dampingFraction: 0.72), value: revealedCount)
                }
            }

            let partial = matches.filter { $0.level == .close || $0.level == .approximate }
            if !partial.isEmpty {
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(partial) { match in
                        Text(match.level == .close
                            ? "\(match.producerNote) ≈ very close to your “\(match.because ?? "")”"
                            : "\(match.producerNote) ~ same family as your “\(match.because ?? "")”")
                    }
                }
                .font(.caption)
                .foregroundStyle(Color.secondaryInk)
            }
        }
        .task(id: matches.count) {
            guard animateReveal else {
                revealedCount = matches.count
                return
            }
            revealedCount = 0
            for i in 1...max(matches.count, 1) {
                try? await Task.sleep(for: .milliseconds(90))
                revealedCount = i
            }
            if hitCount > 0 {
                celebrateTrigger.toggle()
            }
        }
        .sensoryFeedback(.success, trigger: celebrateTrigger)
    }

    private var headline: String {
        if matches.isEmpty { return "No roaster notes" }
        let score = NoteMatcher.score(matches)
        if hitCount == 0 { return "Roaster's notes · 0 of \(matches.count) matched" }
        if score == 1 { return "Spot on · \(scoreLabel) match" }
        if score >= 0.6 { return "Nice catch · \(scoreLabel) match" }
        return "In the ballpark · \(scoreLabel) match"
    }

    /// "1 exact · 1 approximate · 1 missed".
    private var breakdown: String {
        let labels: [(NoteMatchLevel, String)] = [
            (.exact, "exact"), (.close, "close"), (.approximate, "approximate"), (.none, "missed"),
        ]
        return labels.compactMap { level, label in
            let count = matches.filter { $0.level == level }.count
            return count > 0 ? "\(count) \(label)" : nil
        }.joined(separator: " · ")
    }
}

#Preview {
    VStack(alignment: .leading, spacing: 16) {
        NoteChip(note: "Blueberry")
        NoteChip(note: "Jasmine", isSelected: true)
        NoteChip(note: "Milk chocolate", match: .exact)
        NoteChip(note: "Strawberry", match: .close)
        NoteChip(note: "Black tea", match: .approximate)
        RoasterComparison(matches: NoteMatcher.match(
            producerNotes: ["Strawberry", "Pecan", "Toffee"],
            yourNotes: ["Toffee"],
            description: "Bright, berry-like acidity with a toffee sweetness"
        ))
    }
    .padding()
}
