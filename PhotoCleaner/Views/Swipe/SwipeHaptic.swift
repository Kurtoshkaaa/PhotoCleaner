import SwiftUI

enum SwipeHaptic: String {

    /*
     MARK: - Properties
     */

    case off, light, medium, strong

    var impact: SensoryFeedback? {
        switch self {
        case .off: nil
        case .light: .impact(weight: .light)
        case .medium: .impact(weight: .medium)
        case .strong: .impact(weight: .heavy)
        }
    }
}
