import SwiftUI

struct GoalPicker: View {

    /*
     MARK: - Properties
     */

    @Binding var selection: CleanupFocus
    @Environment(\.cleanerTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var isMotionReduced
    @AppStorage("swipeHaptic") private var haptic = "medium"

    /*
     MARK: - Body
     */

    var body: some View {
        VStack(spacing: 10) {
            ForEach(CleanupFocus.allCases) { focus in
                let isSelected = selection == focus
                Button { selection = focus } label: {
                    HStack(spacing: 12) {
                        Image(systemName: focus.symbol)
                            .font(.headline)
                            .foregroundStyle(.white)
                            .frame(width: 40, height: 40)
                            .background(focus.tint.gradient, in: .rect(cornerRadius: 14))
                            .accessibilityHidden(true)
                        Text(focus.title)
                            .font(.system(.body, design: .rounded, weight: .semibold))
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                            .font(.title3.bold())
                            .foregroundStyle(isSelected ? theme.light : Color.secondary.opacity(0.6))
                            .accessibilityHidden(true)
                    }
                    .padding(13)
                    .photoGlass(in: .rect(cornerRadius: 22), isInteractive: true)
                    .overlay {
                        RoundedRectangle(cornerRadius: 22)
                            .strokeBorder(theme.light.opacity(isSelected ? 1 : 0), lineWidth: 2)
                    }
                    .contentShape(.rect(cornerRadius: 22))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
                .accessibilityIdentifier("onboarding-goal-\(focus.rawValue)")
            }
        }
        .animation(isMotionReduced ? nil : .snappy, value: selection)
        .sensoryFeedback(.selection, trigger: selection) { _, _ in haptic != "off" }
    }
}
