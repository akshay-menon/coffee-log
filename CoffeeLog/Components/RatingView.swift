import SwiftUI

/// Tappable 1–5 stars with haptic feedback. Tapping the current rating clears it.
struct RatingView: View {
    @Binding var rating: Int
    var maxRating = 5

    var body: some View {
        HStack(spacing: 8) {
            ForEach(1...maxRating, id: \.self) { value in
                Button {
                    withAnimation(.snappy) {
                        rating = rating == value ? 0 : value
                    }
                } label: {
                    Image(systemName: value <= rating ? "star.fill" : "star")
                        .font(.title3)
                        .foregroundStyle(value <= rating ? Color.orange : Color.secondary.opacity(0.6))
                        .symbolEffect(.bounce, value: rating == value)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(value) stars")
                .accessibilityAddTraits(value == rating ? .isSelected : [])
            }
        }
        .sensoryFeedback(.impact(weight: .light), trigger: rating)
    }
}

/// Optional 1–5 tactile sensory score control. Value 0 means unscored; tapping the active value clears it.
struct SensoryScoreRow: View {
    let label: String
    @Binding var value: Int

    var body: some View {
        LabeledContent {
            HStack(spacing: 6) {
                ForEach(1...5, id: \.self) { step in
                    Button {
                        withAnimation(.snappy) {
                            value = value == step ? 0 : step
                        }
                    } label: {
                        Capsule()
                            .fill(step <= value ? Color.accentColor : Color(.tertiarySystemFill))
                            .frame(width: 28, height: 14)
                            .overlay {
                                if step == value {
                                    Capsule().strokeBorder(Color.accentColor, lineWidth: 1)
                                }
                            }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(label) \(step) of 5")
                    .accessibilityAddTraits(step == value ? .isSelected : [])
                }
                Text(value > 0 ? "\(value)" : "–")
                    .font(.caption.weight(.semibold).monospacedDigit())
                    .foregroundStyle(value > 0 ? Color.primary : Color.secondary)
                    .frame(width: 14, alignment: .trailing)
            }
            .sensoryFeedback(.impact(weight: .light), trigger: value)
        } label: {
            Text(label)
        }
    }
}

/// Small read-only stars.
struct StarsDisplay: View {
    let rating: Int

    var body: some View {
        HStack(spacing: 2) {
            ForEach(1...5, id: \.self) { value in
                Image(systemName: value <= rating ? "star.fill" : "star")
                    .foregroundStyle(value <= rating ? Color.orange : Color.secondary.opacity(0.5))
            }
        }
        .font(.caption)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(rating) out of 5 stars")
    }
}

#Preview {
    @Previewable @State var rating = 3
    @Previewable @State var acidity = 4
    @Previewable @State var bitterness = 0
    Form {
        LabeledContent("Rating") { RatingView(rating: $rating) }
        SensoryScoreRow(label: "Acidity", value: $acidity)
        SensoryScoreRow(label: "Bitterness", value: $bitterness)
        StarsDisplay(rating: rating)
    }
}
