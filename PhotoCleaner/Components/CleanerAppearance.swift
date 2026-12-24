import SwiftUI

enum CleanerAppearance: String, CaseIterable {
    case dark = "Dark"
    case light = "Light"
    case midnight = "Midnight"
    case system = "System"

    /*
     MARK: - Properties
     */

    static let key = "cleanerAppearance"

    var scheme: ColorScheme? {
        switch self {
        case .light: .light
        case .dark, .midnight: .dark
        case .system: nil
        }
    }

    var symbol: String {
        switch self {
        case .light: "sun.max.fill"
        case .dark: "moon.fill"
        case .midnight: "moon.stars.fill"
        case .system: "circle.lefthalf.filled"
        }
    }
}
