import SwiftUI

/// Tappable 1–5 stars with haptic feedback. Tapping the current rating clears it.
struct RatingView: View {
    @Binding var rating: Int
    var maxRating = 5

    var body: some View {
        HStack(spacing: 0) {
            ForEach(1...maxRating, id: \.self) { value in
                Button {
                    withAnimation(.snappy) {
                        rating = rating == value ? 0 : value
                    }
                } label: {
                    Image(systemName: value <= rating ? "star.fill" : "star")
                        .font(.title2)
                        .foregroundStyle(Color.primary)
                        .frame(minWidth: 44, maxWidth: .infinity, minHeight: 48)
                        .contentShape(Rectangle())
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

    @Environment(\.bagPrint) private var style

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text(label).font(.subheadline.weight(.semibold))
                Spacer()
                Text(value == 0 ? "–" : "\(value) / 5")
                    .font(.footnote.monospacedDigit())
                    .foregroundStyle(Color.secondaryInk)
            }
            HStack(spacing: 6) {
                ForEach(1...5, id: \.self) { step in
                    Button {
                        value = value == step ? 0 : step
                    } label: {
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(step <= value ? style.color : Color.primary.opacity(0.12))
                            .frame(height: 16)
                            .overlay {
                                if step == value {
                                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                                        .strokeBorder(Color.primary, lineWidth: 1.5)
                                }
                            }
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(label) \(step) of 5")
                    .accessibilityAddTraits(step == value ? .isSelected : [])
                }
            }
        }
        .sensoryFeedback(.impact(weight: .light), trigger: value)
    }
}

/// Small read-only stars.
struct StarsDisplay: View {
    let rating: Int

    var body: some View {
        HStack(spacing: 2) {
            ForEach(1...5, id: \.self) { value in
                Image(systemName: value <= rating ? "star.fill" : "star")
                    .foregroundStyle(value <= rating ? Color.primary : Color.secondary)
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
