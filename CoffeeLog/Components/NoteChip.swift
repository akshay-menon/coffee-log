import SwiftUI

struct NoteChip: View {
    let note: String
    var isSelected = false
    /// Outlined when the note matches the roaster's notes.
    var isMatched = false

    var body: some View {
        let color = FlavorWheel.color(for: note)
        let selectedText = FlavorWheel.category(for: note)?.usesDarkText == true ? Color.black : Color.white
        HStack(spacing: 4) {
            if isMatched {
                Image(systemName: "checkmark")
                    .font(.caption2.bold())
            }
            Text(note)
        }
        .font(.subheadline)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(isSelected ? color : color.opacity(0.15), in: Capsule())
        .foregroundStyle(isSelected ? selectedText : Color.primary)
        .overlay {
            if isMatched {
                Capsule().strokeBorder(color, lineWidth: 1.5)
            }
        }
    }
}

/// A wrapping row of read-only chips.
struct NoteChips: View {
    let notes: [String]
    var isMatched: (String) -> Bool = { _ in false }

    var body: some View {
        FlowLayout(spacing: 6) {
            ForEach(notes, id: \.self) { note in
                NoteChip(note: note, isMatched: isMatched(note))
            }
        }
    }
}

#Preview {
    VStack(alignment: .leading) {
        NoteChip(note: "Blueberry")
        NoteChip(note: "Jasmine", isSelected: true)
        NoteChip(note: "Milk chocolate", isMatched: true)
        NoteChips(notes: ["Peach", "Honey", "Black tea", "Something custom"])
    }
    .padding()
}
