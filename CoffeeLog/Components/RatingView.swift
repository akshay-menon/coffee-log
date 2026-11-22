import SwiftUI

/// Tappable 1–5 stars. Tapping the current rating clears it.
struct RatingView: View {
    @Binding var rating: Int
    var maxRating = 5

    var body: some View {
        HStack(spacing: 8) {
            ForEach(1...maxRating, id: \.self) { value in
                Image(systemName: value <= rating ? "star.fill" : "star")
                    .font(.title3)
                    .foregroundStyle(value <= rating ? Color.orange : Color.secondary)
                    .onTapGesture { rating = rating == value ? 0 : value }
                    .accessibilityLabel("\(value) stars")
                    .accessibilityAddTraits(value == rating ? .isSelected : [])
            }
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
    VStack(spacing: 20) {
        RatingView(rating: $rating)
        StarsDisplay(rating: rating)
    }
}
