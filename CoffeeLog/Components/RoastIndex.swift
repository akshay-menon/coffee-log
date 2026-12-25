import SwiftUI
import UIKit

/// Never reorder these lists. A bag keeps its print number through edits and archiving.
struct BagPrint: Equatable {
    let number: Int
    private static let images = [
        "Rosette", "Tide", "Slant", "Orbit", "Petal", "Stair", "Check", "Sunburst",
        "Portal", "Bloom", "Press", "Ripple", "Daisy", "Fold", "Beans", "Spindle",
        "Peak", "Switch", "Pinwheel", "Weave"
    ]
    // Stock ink for solids, then the higher-contrast shade for text on paper.
    private static let palette: [(Color, Color)] = [
        (Color(red: 1, green: 0.44, blue: 0.26), Color(red: 0.65, green: 0.19, blue: 0.04)),
        (Color(red: 0.83, green: 0.71, blue: 0.94), Color(red: 0.42, green: 0.24, blue: 0.63)),
        (Color(red: 0.82, green: 0.91, blue: 0.29), Color(red: 0.29, green: 0.37, blue: 0.02)),
        (Color(red: 0.40, green: 0.79, blue: 0.96), Color(red: 0.02, green: 0.34, blue: 0.54)),
        (Color(red: 1, green: 0.76, blue: 0.20), Color(red: 0.53, green: 0.30, blue: 0.01)),
        (Color(red: 0.42, green: 0.86, blue: 0.72), Color(red: 0.01, green: 0.38, blue: 0.27)),
        (Color(red: 1, green: 0.62, blue: 0.72), Color(red: 0.65, green: 0.12, blue: 0.32)),
        (Color(red: 0.61, green: 0.70, blue: 1), Color(red: 0.18, green: 0.27, blue: 0.67))
    ]

    private var index: Int { max(1, number) - 1 }
    private var paletteIndex: Int {
        // Rotate the palette by one on each pass through the 20 prints.
        (index % Self.images.count + index / Self.images.count) % Self.palette.count
    }
    var imageName: String { Self.images[index % Self.images.count] }
    var color: Color { Self.palette[paletteIndex].0 }
    func tint(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? color : Self.palette[paletteIndex].1
    }
    var serial: String { String(format: "№ %02d", number) }
}

extension BagPrint {
    /// Stable family motifs shared by the picker, the palate poster and the charts.
    static func family(_ name: String) -> BagPrint {
        let number: Int = switch name {
        case "Berry": 10
        case "Citrus": 5
        case "Stone & tropical fruit": 1
        case "Orchard & dried fruit": 7
        case "Floral & tea": 2
        case "Sweet": 6
        case "Chocolate & nut": 8
        case "Spice": 4
        case "Roasted & cereal": 13
        case "Fermented & winey": 16
        case "Green & savory": 3
        default: 9
        }
        return BagPrint(number: number)
    }

    static func flavor(_ note: String) -> BagPrint {
        if let category = FlavorWheel.category(for: note) ?? NoteMatcher.family(of: note) {
            return .family(category.name)
        }
        // Custom notes keep their print between launches.
        let index = note.lowercased().utf8.reduce(0) { ($0 * 31 + Int($1)) % images.count }
        return BagPrint(number: index + 1)
    }
}

extension Coffee {
    var printStyle: BagPrint { BagPrint(number: printNumber ?? 1) }
}

extension EnvironmentValues {
    @Entry var bagPrint = BagPrint(number: 1)
}

extension Color {
    static let secondaryInk = Color.primary.opacity(0.7)
    static let paper = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
        ? UIColor(red: 0.09, green: 0.09, blue: 0.08, alpha: 1)
        : UIColor(red: 0.98, green: 0.973, blue: 0.945, alpha: 1)
    })
}

extension View {
    func printTheme(_ style: BagPrint) -> some View {
        environment(\.bagPrint, style)
    }

    /// The root tabs hide the native navigation bar. Keep scrolling text clear of the status bar.
    func indexMastheadBackground() -> some View {
        overlay(alignment: .top) {
            Color.clear.frame(height: 1)
                .background(Color.paper, ignoresSafeAreaEdges: .top)
                .allowsHitTesting(false)
        }
    }

    func paperList() -> some View {
        listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(Color.paper.ignoresSafeArea())
            .environment(\.defaultMinListRowHeight, 48)
            .scrollDismissesKeyboard(.interactively)
    }

    func printCaption() -> some View {
        font(.system(.footnote, design: .monospaced, weight: .semibold))
            .tracking(0.6)
            .textCase(.uppercase)
    }
}

struct PrintHeading: View {
    let title: LocalizedStringKey

    init(_ title: LocalizedStringKey) {
        self.title = title
    }

    var body: some View {
        Text(title)
            .printCaption()
            .foregroundStyle(Color.primary)
            .accessibilityAddTraits(.isHeader)
    }
}

struct PrintButton: ButtonStyle {
    enum Kind { case solid, outline }
    var kind: Kind = .solid
    @Environment(\.isEnabled) private var enabled
    @Environment(\.bagPrint) private var style

    func makeBody(configuration: Configuration) -> some View {
        let colored = configuration.isPressed
        return configuration.label
            .font(kind == .outline ? .subheadline.weight(.semibold) : .headline)
            .padding(.horizontal, kind == .outline ? 6 : 12)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, minHeight: kind == .solid ? 52 : 44)
            .foregroundStyle(colored ? Color.black : kind == .solid ? Color.paper : Color.primary)
            .background(colored ? style.color : kind == .solid ? Color.primary : .clear)
            .border(Color.primary, width: kind == .outline ? 1 : 0)
            .contentShape(Rectangle())
            .opacity(enabled ? 1 : 0.55)
    }
}

struct PrintAction: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack {
                Text(title)
                Spacer()
                Image(systemName: "arrow.right").accessibilityHidden(true)
            }
            .padding(.horizontal, 4)
        }
        .buttonStyle(PrintButton())
    }
}

struct BrewButton: View {
    var title = "Brew a cup"
    let action: () -> Void
    @Environment(\.bagPrint) private var style
    @State private var feedback = false

    var body: some View {
        Button {
            feedback.toggle()
            action()
        } label: {
            HStack(spacing: 12) {
                Text(title).font(.headline)
                Spacer()
                Image(systemName: "arrow.right")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(.black)
                    .frame(width: 34, height: 34)
                    .background(style.color, in: Circle())
                    .accessibilityHidden(true)
            }
            .padding(.leading, 18)
            .padding(.trailing, 12)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: 56)
            .foregroundStyle(Color.paper)
            .background(Color.primary, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(BrewButtonStyle())
        .sensoryFeedback(.impact(weight: .light), trigger: feedback)
    }
}

private struct BrewButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.85 : 1)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.98 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

struct PrintMasthead<Actions: View>: View {
    let title: String
    @ViewBuilder let actions: () -> Actions

    var body: some View {
        HStack(spacing: 4) {
            Text(title)
                .font(.largeTitle.bold())
                .tracking(-1.4)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            actions()
        }
        .buttonStyle(.plain)
        .padding(.vertical, 6)
        .overlay(alignment: .bottom) { Rectangle().frame(height: 1.5) }
    }
}

struct PrintTile: View {
    let style: BagPrint
    var size: CGFloat = 48

    var body: some View {
        Image(style.imageName)
            .renderingMode(.template)
            .resizable()
            .foregroundStyle(.black)
            .frame(width: size, height: size)
            .background(style.color)
            .accessibilityHidden(true)
    }
}

/// The text determines the poster's height. The print is clipped to a separate
/// region below the name, so even unusually long bag and roaster names wrap safely.
struct BagLabel: View {
    let coffee: Coffee
    var caption: String
    @ScaledMetric(relativeTo: .largeTitle) private var titleSize: CGFloat = 52
    @Environment(\.dynamicTypeSize) private var type

    private var title: String {
        let words = coffee.displayName.split(separator: " ")
        guard words.count > 1 && coffee.displayName.count <= 18 else { return coffee.displayName }
        let middle = (words.count + 1) / 2
        return words.prefix(middle).joined(separator: " ") + "\n" + words.dropFirst(middle).joined(separator: " ")
    }

    var body: some View {
        let style = coffee.printStyle
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text(caption)
                Spacer()
                Text(style.serial)
            }
            .printCaption()
            .padding([.horizontal, .top], 16)
            Text(title)
                .font(.system(size: coffee.displayName.count > 18 ? titleSize * 0.8 : titleSize, weight: .bold))
                .tracking(-1.8)
                .accessibilityLabel(coffee.displayName)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 16)
                .padding(.top, 14)
                .padding(.bottom, 4)
            HStack(alignment: .bottom, spacing: 0) {
                VStack(alignment: .leading, spacing: 1) {
                    if !coffee.origin.isEmpty { Text(coffee.origin) }
                    Text(coffee.process.label)
                    if !coffee.roaster.isEmpty { Text(coffee.roaster) }
                }
                .font(.subheadline.weight(.semibold))
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.leading, 16)
                .padding(.bottom, 16)
                .frame(maxWidth: .infinity, alignment: .leading)
                if !type.isAccessibilitySize {
                    Color.clear.frame(maxWidth: 150, minHeight: 122)
                        .overlay(alignment: .topLeading) {
                            PrintTile(style: style, size: 166)
                        }
                        .clipped()
                } else {
                    PrintTile(style: style, size: 58).padding(12)
                }
            }
            footer
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .foregroundStyle(.black)
        .background(style.color)
        .accessibilityElement(children: .combine)
    }

    private var footer: some View {
        let count = coffee.tastings?.count ?? 0
        let layout = type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
                                              : AnyLayout(HStackLayout(spacing: 8))
        return layout {
            if let rating = coffee.averageRating {
                let score = rating.formatted(.number.precision(.fractionLength(1)))
                Text("\(Image(systemName: "star.fill")) \(score)")
                    .accessibilityLabel("Average rating \(score) out of 5")
                if !type.isAccessibilitySize { Spacer() }
            }
            Text(count == 0 ? "Unbrewed" : count == 1 ? "1 cup" : "\(count) cups")
        }
        .font(.subheadline.weight(.semibold).monospacedDigit())
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
        .overlay(alignment: .top) { Rectangle().frame(height: 1.5) }
    }
}

struct CoffeeStats: View {
    let coffee: Coffee

    var body: some View {
        let count = coffee.tastings?.count ?? 0
        let cups = count == 0 ? "Unbrewed" : count == 1 ? "1 cup" : "\(count) cups"
        let details = coffee.isFinished ? "\(cups) · Finished" : cups
        if let average = coffee.averageRating {
            let score = average.formatted(.number.precision(.fractionLength(1)))
            Text("\(Image(systemName: "star.fill")) \(score) · \(details)")
                .fontWeight(.semibold)
                .accessibilityLabel("Rated \(score), \(details)")
        } else {
            Text(details)
        }
    }
}

/// Native List preserves row actions, focus handling and accessible sections.
struct PrintList<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        List {
            content()
                .listRowBackground(Color.paper)
                .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
        }
        .paperList()
    }
}

#Preview("Print library") {
    ScrollView {
        VStack(alignment: .leading, spacing: 18) {
            PrintMasthead(title: "Roast Index") {}
            PrintHeading("Print library")
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 80), spacing: 6)], spacing: 6) {
                ForEach(1...20, id: \.self) { number in
                    PrintTile(style: BagPrint(number: number), size: 80)
                }
            }
        }
        .padding(16)
    }
    .background(Color.paper)
}
