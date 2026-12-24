import SwiftUI

struct SettingsProCard: View {

    /*
     MARK: - Properties
     */

    let openSubscriptionAction: () -> Void

    @EnvironmentObject private var subscriptions: SubscriptionStore
    @Environment(\.cleanerTheme) private var theme
    @Environment(\.dynamicTypeSize) private var sizeText

    /*
     MARK: - Body
     */

    var body: some View {
        Button(action: openSubscriptionAction) {
            HStack(spacing: 12) {
                if !sizeText.isAccessibilitySize {
                    Image(.splashLogo)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 68, height: 68)
                        .accessibilityHidden(true)
                }

                /*
                 */

                VStack(alignment: .leading, spacing: 5) {
                    let layout = sizeText.isAccessibilitySize
                        ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
                        : AnyLayout(HStackLayout(spacing: 6))
                    layout {
                        Text("PhotoCleaner")
                            .font(.system(.title3, design: .rounded, weight: .bold))
                        Text("PRO")
                            .font(.system(.caption, design: .rounded, weight: .heavy))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(.white.opacity(0.22), in: .capsule)
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("PhotoCleaner Pro")

                    if let plan = subscriptions.planActive {
                        Text("\(plan.title) · Manage subscription")
                            .font(.subheadline.weight(.medium))
                        if let summary = subscriptions.renewalSummary {
                            Text(summary).font(.footnote)
                        }
                    } else {
                        Text("View plans")
                            .font(.subheadline.weight(.medium))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
                .multilineTextAlignment(.leading)

                /*
                 */

                Image(systemName: "chevron.right")
                    .font(.subheadline.bold())
                    .frame(minWidth: 30, minHeight: 30)
                    .background(.white.opacity(0.14), in: .circle)
                    .accessibilityHidden(true)
            }
            .foregroundStyle(.white)
            .environment(\.colorScheme, .dark)
            .padding(16)
            .background(
                .linearGradient(colors: [theme.color, PhotoCleanerStyle.surface, theme.color.mix(with: .black, by: 0.24)],
                                startPoint: .topLeading, endPoint: .bottomTrailing),
                in: .rect(cornerRadius: 26)
            )
            .photoGlass(in: .rect(cornerRadius: 26), isInteractive: true)
        }
        .buttonStyle(.plain)
    }
}
