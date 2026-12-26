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
            HStack(spacing: 14) {
                step("Now", detail: trial)
                Image(systemName: "arrow.right")
                    .font(.subheadline.bold())
                    .foregroundStyle(theme.light)
                    .accessibilityHidden(true)
                step("After the trial", detail: price)
            }
            .fixedSize(horizontal: true, vertical: false)

            VStack(spacing: 9) {
                step("Now", detail: trial)
                step("After the trial", detail: price)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("subscription-timeline")
    }

    @ViewBuilder
    private func step(_ title: LocalizedStringKey, detail: String) -> some View {
        VStack(spacing: 3) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(detail)
                .font(.subheadline.weight(.semibold))
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
    }
}
