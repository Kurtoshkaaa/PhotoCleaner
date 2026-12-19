import SwiftUI

struct SwipeButtonFeedback: ViewModifier {

    /*
     MARK: - Properties
     */

    let decision: SwipeSession.Decision
    let feedback: SwipeCard.Feedback?
    @Environment(\.accessibilityReduceMotion) private var isMotionReduced

    /*
     MARK: - Body
     */

    func body(content: Content) -> some View {
        let active = feedback?.decision == decision
        let progress = feedback?.decision == nil ? 0 : feedback?.strength ?? 0
        let strength = active ? progress : 0
        content
            .overlay {
                Capsule().strokeBorder(.white.opacity(0.64 * strength), lineWidth: 2)
            }
            .shadow(color: (feedback?.tint ?? .clear).opacity(0.7 * strength), radius: 14)
            .scaleEffect(isMotionReduced ? 1 : 1 + (active ? 0.055 : -0.04) * progress)
            .offset(y: isMotionReduced ? 0 : -5 * strength)
            .opacity(active ? 1 : 1 - 0.35 * progress)
            .animation(isMotionReduced ? nil : .snappy(duration: 0.18), value: feedback == nil)
    }
}
