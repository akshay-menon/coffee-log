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

/// The roaster's notes, each marked as matched, close, or missed, with a line explaining close matches.
struct RoasterComparison: View {
    let matches: [NoteMatch]

    private var exactCount: Int { matches.filter { $0.level == .exact }.count }
    private var closeCount: Int { matches.filter { $0.level == .close }.count }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(summary)
                .font(.subheadline)
                .foregroundStyle(Color(.secondaryLabel))
            FlowLayout(spacing: 6) {
                ForEach(matches) { match in
                    NoteChip(note: match.producerNote, match: match.level)
                }
            }
            let close = matches.filter { $0.level == .close }
            if !close.isEmpty {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(close) { match in
                        Text("\(match.producerNote) ≈ you said “\(match.because ?? "")”")
                    }
                }
                .font(.caption)
                .foregroundStyle(Color(.secondaryLabel))
            }
        }
    }

    private var summary: String {
        var parts: [String] = []
        if exactCount > 0 { parts.append("\(exactCount) exact") }
        if closeCount > 0 { parts.append("\(closeCount) close") }
        let found = parts.isEmpty ? "No matches yet" : parts.joined(separator: ", ")
        return "Roaster's notes · \(found) of \(matches.count)"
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
