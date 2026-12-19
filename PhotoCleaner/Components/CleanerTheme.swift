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
        case .aurora: Color(red: 0.29, green: 0.22, blue: 0.83)
        }
    }

    var light: Color {
        switch self {
        case .purple: PhotoCleanerStyle.lavender
        case .midnight: .cyan
        case .pink: Color(red: 1, green: 0.67, blue: 0.82)
        case .ocean: .mint
        case .sunset: Color(red: 1, green: 0.79, blue: 0.49)
        case .emerald: Color(red: 0.55, green: 0.99, blue: 0.71)
        case .graphite: Color(red: 0.84, green: 0.87, blue: 0.94)
        case .aurora: Color(red: 0.35, green: 1, blue: 0.89)
        }
    }
}

extension EnvironmentValues {
    @Entry var cleanerTheme = CleanerTheme.purple
}
