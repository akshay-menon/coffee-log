import Foundation

enum ProcessMethod: String, CaseIterable, Identifiable, Codable {
    case washed, natural, honey, anaerobic, other

    var id: String { rawValue }
    var label: String { rawValue.capitalized }
}

enum RoastLevel: String, CaseIterable, Identifiable, Codable {
    case light, mediumLight, medium, mediumDark, dark

    var id: String { rawValue }

    var label: String {
        switch self {
        case .light: "Light"
        case .mediumLight: "Medium-light"
        case .medium: "Medium"
        case .mediumDark: "Medium-dark"
        case .dark: "Dark"
        }
    }
}
