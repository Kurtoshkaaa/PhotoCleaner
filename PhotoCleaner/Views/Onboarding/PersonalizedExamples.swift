import SwiftUI

struct BattleExample: View {

    /*
     MARK: - Properties
     */

    let isDuplicate: Bool
    @State private var favorite: Int?
    @Environment(\.cleanerTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var isMotionReduced

    /*
     MARK: - Body
     */

    var body: some View {
        let scene: PracticeScene = isDuplicate ? .alpine : .coast
        HStack(spacing: 12) {
            ForEach(1...2, id: \.self) { index in
                let isChosen = favorite == index
                let isMarked = isDuplicate && favorite != nil && !isChosen
                Button { favorite = index } label: {
                    scene.Artwork
                        .aspectRatio(0.74, contentMode: .fit)
                        .scaleEffect(isDuplicate || index == 1 ? 1 : 1.5, anchor: .bottom)
                        .clipShape(.rect(cornerRadius: 25))
                        .overlay {
                            RoundedRectangle(cornerRadius: 25)
                                .strokeBorder(isChosen ? theme.light : .white.opacity(0.6), lineWidth: 3)
                        }
                        .overlay(alignment: .bottom) {
                            if isMarked {
                                badge(symbol: "trash.fill", tint: PhotoCleanerStyle.coral)
                            } else if isChosen {
                                badge(symbol: "checkmark.circle.fill", tint: theme.color)
                            } else {
                                badge(symbol: "heart", tint: .black.opacity(0.45))
                            }
                        }
                        .scaleEffect(isChosen || isMotionReduced ? 1 : 0.94)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Keep photo \(index)")
                .accessibilityIdentifier(isDuplicate ? "duplicate-demo-\(index)" : "battle-demo-\(index)")
                .accessibilityAddTraits(isChosen ? .isSelected : [])
            }
        }
        .animation(isMotionReduced ? nil : .snappy, value: favorite)
    }

    @ViewBuilder
    private func badge(symbol: String, tint: Color) -> some View {
        Image(systemName: symbol)
            .font(.title2.bold())
            .foregroundStyle(.white)
            .frame(width: 42, height: 42)
            .background(tint, in: .circle)
            .padding(14)
    }
}

struct PlanExample: View {

    /*
     MARK: - Properties
     */

    let focus: CleanupFocus
    let isScreenshots: Bool
    @Binding var categoriesKept: Set<CollectionKind>
    @Environment(\.cleanerTheme) private var theme

    /*
     MARK: - Body
     */

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if isScreenshots {
                screenshotButton(.booking, tint: .blue)
                screenshotButton(.chat, tint: .teal)
                screenshotButton(.receipts, tint: .orange)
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
    private func screenshotButton(_ category: CollectionKind, tint: Color) -> some View {
        let isKept = categoriesKept.contains(category)
        Button {
            if isKept {
                categoriesKept.remove(category)
            } else {
                categoriesKept.insert(category)
            }
        } label: {
            HStack(spacing: 8) {
                row(category.symbol, title: LocalizedStringKey(category.rawValue), tint: tint)
                Image(systemName: isKept ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundStyle(isKept ? theme.light : .secondary)
                    .accessibilityHidden(true)
            }
            .padding(.vertical, 3)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(category.title)
        .accessibilityAddTraits(isKept ? .isSelected : [])
        .accessibilityIdentifier("screenshot-demo-\(category.rawValue.lowercased())")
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
