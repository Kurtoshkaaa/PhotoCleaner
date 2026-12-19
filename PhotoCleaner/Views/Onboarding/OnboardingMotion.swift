import SwiftUI

enum OnboardingMotion {

    /*
     MARK: - Properties
     */

    private static let delay = 0.28
    private static let durationScale = 0.75
    static let durationTransition = delay + durationScale

    static let fadeIn = Animation.timingCurve(0, 0, 0.35, 1, duration: 0.37).delay(delay)
    static let fadeOut = Animation.timingCurve(0.4, 0, 1, 1, duration: 0.34)
    static let scaleIn = Animation.easeOut(duration: durationScale).delay(delay)
    static let progress = Animation.easeOut(duration: 0.34)
}
