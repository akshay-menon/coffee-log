import SwiftUI

/// The title and artwork use the same local signal, independent of the cached summary.
struct CoffeeProfileCard: View {
    let profile: CoffeeProfile
    let family: String
    let favorites: CoffeeProfileInput.Group
    @Environment(\.dynamicTypeSize) private var type

    private var headline: String {
        switch family {
        case "Berry": "Jam Session"
        case "Citrus": "The Zest Collector"
        case "Stone & tropical fruit": "Island Time"
        case "Orchard & dried fruit": "Orchard at Dawn"
        case "Floral & tea": "Sunday in Bloom"
        case "Sweet": "The Golden Hour"
        case "Chocolate & nut": "Velvet Underground"
        case "Spice": "The Spice Route"
        case "Roasted & cereal": "Toast of the Town"
        case "Fermented & winey": "After Hours"
        case "Green & savory": "The Secret Garden"
        default: favorites.cups < 2 ? "First Impressions" : "The Variety Show"
        }
    }

    private var style: BagPrint {
        switch family {
        case "Berry", "": BagPrint(number: 2)
        case "Citrus", "Sweet": BagPrint(number: 5)
        default: BagPrint.family(family)
        }
    }

    private var illustration: Image {
        switch family {
        case "Berry": Image(.jamSession)
        case "Citrus": Image(.zestCollector)
        default: Image(style.imageName).renderingMode(.template)
        }
    }

    var body: some View {
        let layout = type >= .xxLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
                                     : AnyLayout(HStackLayout(spacing: 8))
        VStack(alignment: .leading, spacing: 12) {
            layout {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Your coffee profile").printCaption()
                    Text(headline)
                        .font(.largeTitle.bold()).tracking(-1.3)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                illustration.resizable().scaledToFit()
                    .frame(width: 88, height: 88)
                    .accessibilityHidden(true)
            }
            Text(profile.summary)
                .font(.subheadline)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(15)
        .foregroundStyle(.black)
        .background(style.color)
        .accessibilityElement(children: .combine)
    }
}
