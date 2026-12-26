import SwiftUI

struct PhotoActionStyle: ButtonStyle {

    /*
     MARK: - Properties
     */

    var isDestructive = false
    @Environment(\.cleanerTheme) private var theme
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var isMotionReduced

    private var tint: Color {
        isDestructive ? PhotoCleanerStyle.coral : theme.color
    }

    /*
     MARK: - Body
     */

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline.bold())
            .multilineTextAlignment(.center)
            .foregroundStyle(.white)
            .padding(.horizontal, 12)
            .padding(.vertical, 17)
            .frame(maxWidth: .infinity)
            .environment(\.colorScheme, .dark)
            .photoGlass(in: .capsule, tint: tint, isInteractive: true)
            .shadow(color: tint.opacity(isEnabled ? 0.18 : 0), radius: 9, y: 4)
            .contentShape(.capsule)
            .opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.45)
            .offset(y: configuration.isPressed && !isMotionReduced ? 2 : 0)
            .scaleEffect(configuration.isPressed && !isMotionReduced ? 0.96 : 1)
            .animation(isMotionReduced ? nil : .spring(duration: 0.24, bounce: 0.24), value: configuration.isPressed)
    }
}
