import SwiftUI

struct SubscriptionRow: View {

    /*
     MARK: - Properties
     */

    let title: String
    let price: String
    let badge: String?
    let isSelected: Bool
    var detail: String? = nil

    @Environment(\.cleanerTheme) private var theme
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var isMotionReduced

    /*
     MARK: - Body
     */

    var body: some View {
        HStack(spacing: 11) {
            Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                .font(.title2)
                .foregroundStyle(isSelected ? Color.white : .primary.opacity(0.42))
                .contentTransition(.symbolEffect(.replace))
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 5) {
                Plan
                if let detail {
                    Text(detail)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(isSelected ? .white : theme.light)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .environment(\.colorScheme, isSelected ? .dark : scheme)
        .padding(.horizontal, 16)
        .padding(.vertical, 13)
        .frame(maxWidth: .infinity)
        .photoGlass(in: .rect(cornerRadius: 21), tint: isSelected ? theme.color.mix(with: .black, by: 0.16) : nil, isInteractive: true)
        .overlay {
            RoundedRectangle(cornerRadius: 21).strokeBorder(theme.light.opacity(isSelected ? 0.95 : 0), lineWidth: 2)
        }
        .contentShape(.rect(cornerRadius: 21))
        .animation(isMotionReduced ? nil : .snappy(duration: 0.22), value: isSelected)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var Plan: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                Title.fixedSize()
                Badge.fixedSize()
                Spacer(minLength: 0)
                Price.fixedSize()
            }

            if badge != nil {
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 4) {
                        Title
                        Badge
                    }
                    .fixedSize()
                    Spacer(minLength: 0)
                    Price.fixedSize()
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                Title
                Badge
                Price
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder
    private var Title: some View {
        Text(title).font(.system(.headline, design: .rounded, weight: .bold))
    }

    @ViewBuilder
    private var Badge: some View {
        if let badge {
            Text(badge)
                .font(.caption.bold())
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .foregroundStyle(isSelected ? .white : theme.light)
                .background((isSelected ? Color.white : theme.color).opacity(0.16), in: .capsule)
        }
    }

    @ViewBuilder
    private var Price: some View {
        Text(price).font(.subheadline.weight(.semibold)).monospacedDigit()
    }
}

#Preview {
    VStack {
        SubscriptionRow(title: "Weekly", price: "$8.99/week", badge: "3 days free", isSelected: true)
        SubscriptionRow(title: "Monthly", price: "$13.99/month", badge: nil, isSelected: false)
        SubscriptionRow(title: "Yearly", price: "$39.99/year", badge: "Save 76%", isSelected: false)
    }
    .padding()
    .background { PhotoCleanerBackground() }
    .preferredColorScheme(.dark)
}
