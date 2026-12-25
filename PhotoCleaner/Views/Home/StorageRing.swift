import SwiftUI

struct StorageRing: View {

    /*
     MARK: - Properties
     */

    let snapshot: StorageSnapshot
    var initial: StorageSnapshot?
    var isCompact = false
    var split: Double?
    private var lineWidth: CGFloat { isCompact ? 7 : 11 }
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
                .trim(from: 0, to: hasAppeared ? snapshot.fraction : initial?.fraction ?? 0)
                .stroke(
                    AngularGradient(colors: [.white, theme.light, PhotoCleanerStyle.pink, .orange], center: .center),
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .shadow(color: theme.color.opacity(0.45), radius: 6)
                .animation(isMotionReduced ? nil : .easeOut(duration: 0.8), value: hasAppeared)

            if let split {
                Circle()
                    .stroke(.pink, lineWidth: 3)
                    .overlay {
                        Circle().trim(from: 0, to: hasAppeared ? split : 0)
                            .stroke(.mint, lineWidth: 3)
                            .rotationEffect(.degrees(-90))
                            .animation(isMotionReduced ? nil : .easeOut(duration: 0.7), value: hasAppeared)
                    }
                    .padding(9)
            }

            Text(snapshot.fraction, format: .percent.precision(.fractionLength(0)))
                .font(.system(isCompact ? .subheadline : .title2, design: .rounded, weight: .heavy))
                .minimumScaleFactor(0.5)
                .lineLimit(1)
                .padding(.horizontal, 8)
                .contentTransition(.numericText())
        }
        .padding(6)
        .frame(width: isCompact ? 94 : 105, height: isCompact ? 94 : 105)
        .onAppear { hasAppeared = true }
        .animation(isMotionReduced ? nil : .smooth(duration: 0.6), value: snapshot.fraction)
        .animation(isMotionReduced ? nil : .smooth(duration: 0.6), value: split)
        .accessibilityLabel("Storage used")
        .accessibilityValue(snapshot.fraction.formatted(.percent.precision(.fractionLength(0))))
    }
}
