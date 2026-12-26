import SwiftData
import SwiftUI

enum AppTab: Hashable {
    case home, coffees, insights
}

/// What the confirmation shows about a cup that was just logged.
struct LoggedCup: Identifiable, Equatable {
    let id = UUID()
    var itemName: String
    /// 1 for the first cup of this coffee.
    var cupNumber: Int
    var rating: Int
    var notes: [String]
    var printNumber: Int = 1

    var isFirst: Bool { cupNumber == 1 }
}

/// The selected tab and the Home tab's stack, plus the confirmation shown after logging a cup.
@Observable
final class AppNavigation {
    var tab = AppTab.home
    var homePath = NavigationPath()
    /// Temporary override while choosing which open bag to brew next.
    var featuredBagID: PersistentIdentifier?

    /// The cup being confirmed: a celebration if it's the first of its coffee, otherwise a snackbar.
    private(set) var loggedCup: LoggedCup?

    @ObservationIgnored private var confirmation: Task<Void, Never>?

    /// Goes back to Home and confirms the cup there.
    func cupLogged(_ cup: LoggedCup) {
        // The cup form still covers the screen, so jump there without animating.
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            loggedCup = nil
            featuredBagID = nil
            tab = .home
            homePath = NavigationPath()
        }

        confirmation?.cancel()
        confirmation = Task {
            // Wait for the form to slide away.
            try? await Task.sleep(for: .milliseconds(450))
            guard !Task.isCancelled else { return }
            withAnimation(.spring(response: 0.45, dampingFraction: 0.75)) { loggedCup = cup }
            AccessibilityNotification.Announcement(
                cup.isFirst ? "First cup of \(cup.itemName) logged" : "\(cup.itemName) logged, cup \(cup.cupNumber)"
            ).post()

            // With VoiceOver, the celebration stays until it's dismissed.
            if cup.isFirst && UIAccessibility.isVoiceOverRunning { return }
            try? await Task.sleep(for: .seconds(cup.isFirst ? 4.5 : 3))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.25)) { loggedCup = nil }
        }
    }

    func dismissConfirmation() {
        confirmation?.cancel()
        withAnimation(.easeOut(duration: 0.25)) { loggedCup = nil }
    }
}
