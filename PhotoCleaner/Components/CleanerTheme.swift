import SwiftUI

enum CleanerTheme: String, CaseIterable, Identifiable {
    case purple = "Purple"
    case midnight = "Midnight"
    case pink = "Pink"
    case ocean = "Ocean"
    case sunset = "Sunset"
    case emerald = "Emerald"
    case graphite = "Graphite"
    case aurora = "Aurora"
    case forest = "Forest"
    case pureBlack = "Pure Black"
    case adaptive = "Adaptive"

    /*
     MARK: - Properties
     */

    static let key = "cleanerTheme"

    static let appIcons: [Self] = [.purple, .midnight, .pink, .ocean]
    var name: String { String(localized: String.LocalizationValue(rawValue)) }

    var id: String { rawValue }
    var color: Color {
        switch self {
        case .purple: PhotoCleanerStyle.violet
        case .midnight: Color(red: 0.24, green: 0.33, blue: 0.78)
        case .pink: Color(red: 0.8, green: 0.15, blue: 0.48)
        case .ocean: Color(red: 0, green: 0.45, blue: 0.57)
        case .sunset: Color(red: 0.78, green: 0.26, blue: 0.16)
        case .emerald: Color(red: 0.03, green: 0.48, blue: 0.33)
        case .graphite: Color(red: 0.31, green: 0.33, blue: 0.40)
        case .aurora: Color(red: 0.43, green: 0.21, blue: 0.84)
        case .forest: Color(red: 0.12, green: 0.39, blue: 0.22)
        case .pureBlack: Color(white: 0.27)
        case .adaptive: AdaptivePalette.shared.tint
        }
    }

    var light: Color {
        switch self {
        case .forest: Color.primary.mix(with: .green, by: 0.42)
        case .adaptive: Color.primary.mix(with: AdaptivePalette.shared.sample, by: 0.42)
        case .pureBlack: .primary
        default: Color("Ink\(rawValue)")
        }
    }

    var highlight: Color {
        switch self {
        case .aurora: PhotoCleanerStyle.pink
        case .ocean: .cyan
        case .sunset: .orange
        case .forest: .mint
        case .pureBlack: .gray
        case .adaptive: AdaptivePalette.shared.sample
        default: light
        }
    }
}

extension EnvironmentValues {
    @Entry var cleanerTheme = CleanerTheme.purple
}
