import SwiftUI

enum OnboardingMotion {

    /*
     MARK: - Properties
     */

    private static let delay = 0.12
    private static let durationScale = 0.36
    static let durationTransition = delay + durationScale

    static let fadeIn = Animation.timingCurve(0, 0, 0.35, 1, duration: 0.26).delay(delay)
    static let fadeOut = Animation.timingCurve(0.4, 0, 1, 1, duration: 0.18)
    static let scaleIn = Animation.easeOut(duration: durationScale).delay(delay)
    static let progress = Animation.easeOut(duration: 0.34)
}
