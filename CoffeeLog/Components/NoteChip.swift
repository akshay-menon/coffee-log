import SwiftUI
import UIKit

struct NoteChip: View {
    let note: String
    var isSelected = false
    /// Exact matches get a solid outline and ✓, close matches a dashed outline and ≈.
    var match: NoteMatchLevel = .none

    var body: some View {
        let color = FlavorWheel.color(for: note)
        let selectedText = FlavorWheel.category(for: note)?.usesDarkText == true ? Color.black : Color.white
        HStack(spacing: 4) {
            switch match {
            case .exact:
                Image(systemName: "checkmark").font(.caption2.bold())
            case .close:
                Text("≈").font(.caption.bold())
            case .none:
                EmptyView()
            }
            Text(note)
        }
        .font(.subheadline)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(isSelected ? color : color.opacity(0.15), in: Capsule())
        .foregroundStyle(isSelected ? selectedText : Color.primary)
        .overlay {
            switch match {
            case .exact:
                Capsule().strokeBorder(color, lineWidth: 1.5)
            case .close:
                Capsule().strokeBorder(color, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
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

/// The roaster's notes, each marked as matched, close, or missed, with an optional staggered reveal.
struct RoasterComparison: View {
    let matches: [NoteMatch]
    var animateReveal = true

    @State private var revealedCount = 0
    @State private var celebrateTrigger = false

    private var exactCount: Int { matches.filter { $0.level == .exact }.count }
    private var closeCount: Int { matches.filter { $0.level == .close }.count }
    private var hitCount: Int { exactCount + closeCount }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                if hitCount > 0 {
                    Image(systemName: exactCount == matches.count ? "checkmark.seal.fill" : "checkmark.circle.fill")
                        .foregroundStyle(Color.accentColor)
                        .font(.subheadline)
                }
                Text(headline)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(hitCount > 0 ? Color.primary : Color(.secondaryLabel))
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

            let close = matches.filter { $0.level == .close }
            if !close.isEmpty {
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(close) { match in
                        Text("\(match.producerNote) ≈ you noticed “\(match.because ?? "")”")
                    }
                }
                .font(.caption)
                .foregroundStyle(Color(.secondaryLabel))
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
        var parts: [String] = []
        if exactCount > 0 { parts.append("\(exactCount) exact") }
        if closeCount > 0 { parts.append("\(closeCount) close") }
        let detail = parts.joined(separator: ", ")

        if exactCount == matches.count {
            return "Spot on · \(detail) of \(matches.count)"
        }
        if exactCount > 0 {
            return "Nice catch · \(detail) of \(matches.count)"
        }
        if closeCount > 0 {
            return "In the ballpark · \(detail) of \(matches.count)"
        }
        return "Roaster's notes · 0 of \(matches.count) matched"
    }
}

#Preview {
    VStack(alignment: .leading, spacing: 16) {
        NoteChip(note: "Blueberry")
        NoteChip(note: "Jasmine", isSelected: true)
        NoteChip(note: "Milk chocolate", match: .exact)
        NoteChip(note: "Strawberry", match: .close)
        RoasterComparison(matches: NoteMatcher.match(
            producerNotes: ["Strawberry", "Pecan", "Toffee"],
            yourNotes: ["Toffee"],
            description: "Bright, berry-like acidity with a toffee sweetness"
        ))
    }
    .padding()
}
