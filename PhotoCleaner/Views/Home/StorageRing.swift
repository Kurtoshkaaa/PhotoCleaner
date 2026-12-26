import SwiftUI

struct StorageRing: View {

    /*
     MARK: - Properties
     */

    let snapshot: StorageSnapshot
    private let lineWidth: CGFloat = 5
    @Environment(\.cleanerTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var isMotionReduced
    @State private var hasAppeared = false

    /*
     MARK: - Body
     */

    var body: some View {
        ZStack {
            Circle().stroke(.white.opacity(0.12), lineWidth: lineWidth)

            Circle()
                .trim(from: 0, to: hasAppeared ? snapshot.fraction : 0)
                .stroke(
                    AngularGradient(colors: [.white, theme.light, .white], center: .center),
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .animation(isMotionReduced ? nil : .easeOut(duration: 0.8), value: hasAppeared)

            Text(snapshot.fraction, format: .percent.precision(.fractionLength(0)))
                .font(.system(.subheadline, design: .rounded, weight: .bold))
                .minimumScaleFactor(0.5)
                .lineLimit(1)
                .padding(.horizontal, 8)
                .contentTransition(.numericText())
        }
        .padding(6)
        .frame(width: 68, height: 68)
        .onAppear { hasAppeared = true }
        .animation(isMotionReduced ? nil : .smooth(duration: 0.6), value: snapshot.fraction)
        .accessibilityLabel("Storage used")
        .accessibilityValue(snapshot.fraction.formatted(.percent.precision(.fractionLength(0))))
    }
}
