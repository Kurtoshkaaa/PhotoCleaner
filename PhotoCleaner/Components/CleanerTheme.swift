import SwiftUI

enum CleanerTheme: String, CaseIterable, Identifiable {
    case purple = "Purple"
    case midnight = "Midnight"
    case pink = "Pink"
    case ocean = "Ocean"

    var id: String { rawValue }
    var color: Color {
        switch self {
        case .purple: PhotoCleanerStyle.violet
        case .midnight: Color(red: 0.24, green: 0.33, blue: 0.78)
        case .pink: Color(red: 0.8, green: 0.15, blue: 0.48)
        case .ocean: Color(red: 0, green: 0.45, blue: 0.57)
        }
    }

    var light: Color {
        switch self {
        case .purple: PhotoCleanerStyle.lavender
        case .midnight: .cyan
        case .pink: Color(red: 1, green: 0.67, blue: 0.82)
        case .ocean: .mint
        }
    }
}

extension EnvironmentValues {
    @Entry var cleanerTheme = CleanerTheme.purple
}
