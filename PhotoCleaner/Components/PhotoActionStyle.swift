import SwiftUI

struct PhotoActionStyle: ButtonStyle {

    /*
     MARK: - Properties
     */

    var isDestructive = false
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var isMotionReduced

    private var tint: Color {
        isDestructive ? PhotoCleanerStyle.coral : PhotoCleanerStyle.violet
    }

    /*
     MARK: - Body
     */

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline.bold())
            .foregroundStyle(.white)
            .padding(.horizontal, 12)
            .padding(.vertical, 17)
            .frame(maxWidth: .infinity)
            .background {
                Capsule()
                    .fill(tint.gradient)
                    .strokeBorder(
                        .linearGradient(colors: [.white.opacity(0.45), .white.opacity(0.06)], startPoint: .top, endPoint: .bottom),
                        lineWidth: 1
                    )
                    .shadow(color: tint.opacity(0.28), radius: 12, y: 5)
            }
            .contentShape(.capsule)
            .opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.45)
            .scaleEffect(configuration.isPressed && !isMotionReduced ? 0.96 : 1)
            .animation(isMotionReduced ? nil : .snappy(duration: 0.16), value: configuration.isPressed)
    }
}
