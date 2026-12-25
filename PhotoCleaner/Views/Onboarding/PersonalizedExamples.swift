import SwiftUI

struct BattleExample: View {

    /*
     MARK: - Properties
     */

    @State private var favorite: Int?
    @Environment(\.cleanerTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var isMotionReduced

    /*
     MARK: - Body
     */

    var body: some View {
        HStack(spacing: 12) {
            ForEach(1...2, id: \.self) { index in
                let isChosen = favorite == index
                Button { favorite = index } label: {
                    PracticeScene.coast.Artwork
                        .aspectRatio(0.74, contentMode: .fit)
                        .scaleEffect(index == 1 ? 1 : 1.5, anchor: .bottom)
                        .clipShape(.rect(cornerRadius: 25))
                        .overlay {
                            RoundedRectangle(cornerRadius: 25)
                                .strokeBorder(isChosen ? theme.light : .white.opacity(0.6), lineWidth: 3)
                        }
                        .overlay(alignment: .bottom) {
                            Image(systemName: isChosen ? "checkmark.circle.fill" : "heart")
                                .font(.title2.bold())
                                .foregroundStyle(.white)
                                .frame(width: 42, height: 42)
                                .background(isChosen ? theme.color : Color.black.opacity(0.45), in: .circle)
                                .padding(14)
                        }
                        .scaleEffect(isChosen || isMotionReduced ? 1 : 0.94)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Keep photo \(index)")
                .accessibilityIdentifier("battle-demo-\(index)")
                .accessibilityAddTraits(isChosen ? .isSelected : [])
            }
        }
        .animation(isMotionReduced ? nil : .snappy, value: favorite)
    }
}

struct PlanExample: View {

    /*
     MARK: - Properties
     */

    let focus: CleanupFocus
    let isScreenshots: Bool
    @Environment(\.cleanerTheme) private var theme

    /*
     MARK: - Body
     */

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if isScreenshots {
                row("ticket.fill", title: "Bookings", tint: .blue)
                row("text.bubble.fill", title: "Chats", tint: .teal)
                row("receipt.fill", title: "Receipts", tint: .orange)
            } else {
                ForEach(focus.benefits, id: \.rawValue) { benefit in
                    row(benefit.symbol, title: LocalizedStringKey(benefit.rawValue), tint: theme.color)
                }
            }
        }
        .padding(20)
        .photoGlass(in: .rect(cornerRadius: 27))
    }

    @ViewBuilder
    private func row(_ symbol: String, title: LocalizedStringKey, tint: Color) -> some View {
        HStack(spacing: 14) {
            Image(systemName: symbol)
                .font(.headline)
                .frame(width: 40, height: 40)
                .foregroundStyle(.white)
                .background(tint.gradient, in: .rect(cornerRadius: 14))
            Text(title)
                .font(.system(.body, design: .rounded, weight: .semibold))
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }
}
