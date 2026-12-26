import SwiftUI

struct SubscriptionTimeline: View {

    /*
     MARK: - Properties
     */

    let trial: String
    let price: String

    @Environment(\.cleanerTheme) private var theme

    /*
     MARK: - Body
     */

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 9) {
                Text(trial)
                    .foregroundStyle(theme.light)
                Image(systemName: "arrow.right")
                    .font(.caption.bold())
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                Text(price)
            }
            .fixedSize(horizontal: true, vertical: false)

            Text("\(trial), then \(price).")
                .fixedSize(horizontal: false, vertical: true)
        }
        .font(.subheadline.weight(.semibold))
        .multilineTextAlignment(.center)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(trial), then \(price).")
        .accessibilityIdentifier("subscription-timeline")
    }
}
