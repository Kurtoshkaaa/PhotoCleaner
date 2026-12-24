import SwiftUI

struct GoalMeter: View {

    /*
     MARK: - Properties
     */

    let ledger: CleanupLedger
    let selected: Int64
    @Environment(\.accessibilityReduceMotion) private var isMotionReduced
    @Environment(\.cleanerTheme) private var theme

    /*
     MARK: - Body
     */

    var body: some View {
        let total = ledger.completed + selected
        let reached = total >= ledger.target
        VStack(spacing: 5) {
            HStack {
                Image(systemName: reached ? "checkmark.seal.fill" : "scope")
                Text(ledger.isComplete ? "Goal complete" : selected > 0 ? "With selection" : "Space goal")
                Spacer(minLength: 2)
                Text("\(total.fileSizeTitle) / \(ledger.target.fileSizeTitle)")
                    .monospacedDigit()
                    .contentTransition(.numericText())
            }
            ProgressView(value: Double(min(ledger.target, total)), total: Double(max(ledger.target, 1)))
                .tint(reached ? .mint : theme.light)
        }
        .font(.footnote.bold())
        .accessibilityElement(children: .combine)
        .animation(isMotionReduced ? nil : .snappy, value: total)
    }
}
