import SwiftUI

/// A small celebration for the first cup of a coffee. Goes away by itself, or with a tap anywhere.
struct FirstCupCelebration: View {
    let cup: LoggedCup
    let onDismiss: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hasAppeared = false

    private var confettiColors: [Color] {
        cup.notes.map { FlavorWheel.color(for: $0) } + [.accentColor, .orange]
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.45)
                .ignoresSafeArea()

            VStack(spacing: 14) {
                Image(systemName: "cup.and.saucer.fill")
                    .font(.system(size: 44))
                    .foregroundStyle(Color.accentColor)
                    .symbolEffect(.bounce, value: hasAppeared)
                    .frame(width: 96, height: 96)
                    .background(Color.accentColor.opacity(0.15), in: Circle())
                    .background {
                        if !reduceMotion { ConfettiBurst(colors: confettiColors) }
                    }

                VStack(spacing: 4) {
                    Text("First cup logged")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.secondary)
                    Text(cup.itemName)
                        .font(.title2.weight(.semibold))
                        .fontDesign(.serif)
                        .multilineTextAlignment(.center)
                }

                if cup.rating > 0 {
                    StarsDisplay(rating: cup.rating)
                }
                if !cup.notes.isEmpty {
                    Text(cup.notes.prefix(4).joined(separator: " · "))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
            }
            .padding(28)
            .frame(maxWidth: 300)
            .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 28))
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits([.isButton, .isModal])
            .accessibilityHint("Dismisses")
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: onDismiss)
        .onAppear { hasAppeared = true }
        .sensoryFeedback(.success, trigger: hasAppeared)
    }
}

/// Dots that fly out from the center once and fade.
private struct ConfettiBurst: View {
    let colors: [Color]

    private struct Piece: Identifiable {
        let id: Int
        let offset: CGSize
        let size: CGFloat
        let color: Color
    }

    @State private var pieces: [Piece] = []
    @State private var isOut = false
    @State private var isFaded = false

    var body: some View {
        ZStack {
            ForEach(pieces) { piece in
                Circle()
                    .fill(piece.color)
                    .frame(width: piece.size, height: piece.size)
                    .offset(isOut ? piece.offset : .zero)
                    .opacity(isFaded ? 0 : 1)
            }
        }
        .accessibilityHidden(true)
        .onAppear {
            let count = 26
            pieces = (0..<count).map { index in
                let angle = Double(index) / Double(count) * 2 * .pi + .random(in: -0.12...0.12)
                let distance = Double.random(in: 75...150)
                return Piece(
                    id: index,
                    offset: CGSize(width: cos(angle) * distance, height: sin(angle) * distance),
                    size: .random(in: 6...11),
                    color: colors[index % colors.count]
                )
            }
        }
        .task {
            // Let the card land first.
            try? await Task.sleep(for: .milliseconds(150))
            withAnimation(.spring(response: 0.7, dampingFraction: 0.65)) { isOut = true }
            withAnimation(.easeIn(duration: 0.8).delay(0.9)) { isFaded = true }
        }
    }
}

/// The short confirmation for another cup of a coffee you've logged before.
struct CupLoggedSnackbar: View {
    let cup: LoggedCup

    @State private var hasAppeared = false

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "checkmark.circle.fill")
                .font(.title3)
                .foregroundStyle(Color.accentColor)
            VStack(alignment: .leading, spacing: 1) {
                Text("\(cup.itemName) logged")
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                Text("Cup \(cup.cupNumber)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .glassEffect(.regular, in: Capsule())
        .padding(.horizontal, 16)
        .padding(.bottom, 10)
        .accessibilityElement(children: .combine)
        .onAppear { hasAppeared = true }
        .sensoryFeedback(.success, trigger: hasAppeared)
    }
}

#Preview("First cup") {
    FirstCupCelebration(
        cup: LoggedCup(itemName: "Guji Hambela", cupNumber: 1, rating: 4, notes: ["Blueberry", "Jasmine", "Honey"])
    ) {}
}

#Preview("Repeat cup") {
    CupLoggedSnackbar(cup: LoggedCup(itemName: "Guji Hambela", cupNumber: 3, rating: 4, notes: []))
}
