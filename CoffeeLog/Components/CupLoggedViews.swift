import SwiftUI

/// A small celebration for the first cup of a coffee. Goes away by itself, or with a tap anywhere.
struct FirstCupCelebration: View {
    let cup: LoggedCup
    let onDismiss: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hasAppeared = false

    private var confettiColors: [Color] {
        cup.notes.map { FlavorWheel.color(for: $0) } + [BagPrint(number: cup.printNumber).color, .primary]
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.45)
                .ignoresSafeArea()

            VStack(spacing: 14) {
                PrintTile(style: BagPrint(number: cup.printNumber), size: 96)
                    .background {
                        if !reduceMotion { ConfettiBurst(colors: confettiColors) }
                    }

                VStack(spacing: 4) {
                    Text("First cup logged")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(Color.secondaryInk)
                    Text(cup.itemName)
                        .font(.title2.weight(.semibold))
                        .tracking(-0.6)
                        .multilineTextAlignment(.center)
                }

                if cup.rating > 0 {
                    StarsDisplay(rating: cup.rating)
                }
                if !cup.notes.isEmpty {
                    Text(cup.notes.prefix(4).joined(separator: " · "))
                        .font(.subheadline)
                        .foregroundStyle(Color.secondaryInk)
                        .multilineTextAlignment(.center)
                }
            }
            .padding(28)
            .frame(maxWidth: 300)
            .background(Color.paper)
            .border(Color.primary)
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
                .foregroundStyle(.primary)
            VStack(alignment: .leading, spacing: 1) {
                Text("\(cup.itemName) logged")
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                Text("Cup \(cup.cupNumber)")
                    .font(.caption)
                    .foregroundStyle(Color.secondaryInk)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .background(Color.paper)
        .border(Color.primary)
        .overlay(alignment: .leading) { BagPrint(number: cup.printNumber).color.frame(width: 6) }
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
