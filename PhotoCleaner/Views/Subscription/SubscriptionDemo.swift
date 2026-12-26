import SwiftUI

/// The example uses only the vector illustrations from the practice deck.
struct SubscriptionDemo: View {

    /*
     MARK: - Properties
     */

    let focus: CleanupFocus
    let height: CGFloat

    @Environment(\.cleanerTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var isMotionReduced
    @Environment(\.dynamicTypeSize) private var sizeText
    @State private var isComplete = false

    private var isVideo: Bool { focus == .videos }
    private var original: String { Int64(isVideo ? 120_000_000 : 8_000_000).fileSizeTitle }
    private var compressed: String { Int64(isVideo ? 48_000_000 : 3_000_000).fileSizeTitle }
    private var isCompression: Bool { focus == .space || isVideo }

    /*
     MARK: - Body
     */

    var body: some View {
        HStack(spacing: 18) {
            if !sizeText.isAccessibilitySize {
                ZStack {
                    switch focus {
                    case .space, .videos: Compression
                    case .screenshots: Screenshots
                    case .organize: Sorting
                    case .similar: Comparison
                    }
                }
                .frame(width: height * 1.15, height: height)
                .accessibilityHidden(true)
            }

            VStack(alignment: .leading, spacing: 6) {
                Label("Example", systemImage: focus.symbol)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(theme.light)

                if isCompression {
                    Text(isVideo ? "Shrink large videos" : "Make room for new photos")
                        .font(.headline)
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 6) {
                            Text(original)
                            Image(systemName: "arrow.right")
                            Text(compressed).foregroundStyle(theme.light)
                        }
                        .fixedSize()
                        Text("From \(original) to \(compressed)")
                    }
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                } else if let benefit = focus.benefits.first {
                    Text(LocalizedStringKey(benefit.rawValue))
                        .font(.headline)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .photoGlass(in: .rect(cornerRadius: 26), tint: theme.color.opacity(0.1))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("subscription-example-\(focus.rawValue)")
        .task(id: isMotionReduced) {
            guard
                !isMotionReduced,
                !sizeText.isAccessibilitySize
            else {
                isComplete = true
                return
            }

            try? await Task.sleep(for: .milliseconds(400))
            guard
                !Task.isCancelled
            else { return }

            withAnimation(.smooth(duration: 0.85)) { isComplete = true }
        }
    }

    @ViewBuilder
    private var Compression: some View {
        card(isVideo ? .coast : .alpine, fraction: 0.80)
            .rotationEffect(.degrees(-10))
            .offset(x: -height * 0.12)
        card(isVideo ? .coast : .alpine, fraction: 0.8)
            .overlay {
                Image(systemName: isVideo ? "play.fill" : "arrow.down.right.and.arrow.up.left")
                    .font(.headline.bold())
                    .foregroundStyle(.white)
                    .padding(9)
                    .background(.black.opacity(0.38), in: .circle)
            }
            .rotationEffect(.degrees(isComplete ? 8 : -10))
            .scaleEffect(isComplete ? 0.69 : 1)
            .offset(x: height * (isComplete ? 0.25 : -0.12), y: isComplete ? height * 0.13 : 0)
    }

    @ViewBuilder
    private var Comparison: some View {
        card(.coast, fraction: 0.72)
            .offset(x: -height * 0.18)
            .rotationEffect(.degrees(-10))
            .opacity(isComplete ? 0.55 : 1)
        card(.coast, fraction: 0.72)
            .overlay(alignment: .bottomTrailing) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.title3.bold())
                    .foregroundStyle(.white, .green)
                    .opacity(isComplete ? 1 : 0)
                    .padding(6)
            }
            .offset(x: height * 0.18)
            .rotationEffect(.degrees(8))
            .scaleEffect(isComplete ? 1.1 : 0.9)
    }

    @ViewBuilder
    private var Sorting: some View {
        card(.desert, fraction: 0.74)
            .rotationEffect(.degrees(-10))
        card(.alpine, fraction: 0.74)
            .overlay {
                Image(systemName: "checkmark")
                    .foregroundStyle(.white)
                    .font(.headline.bold())
                    .padding(8)
                    .background(theme.color, in: .circle)
                    .opacity(isComplete ? 1 : 0)
            }
            .rotationEffect(.degrees(isComplete ? 14 : 0))
            .offset(x: isComplete ? height * 0.25 : 0)
    }

    @ViewBuilder
    private var Screenshots: some View {
        ForEach(0..<3, id: \.self) { index in
            let offset = CGFloat(index - 1)
            Image(systemName: ["ticket.fill", "receipt.fill", "text.bubble.fill"][index])
                .font(.headline.bold())
                .foregroundStyle(.white)
                .frame(width: height * 0.47, height: height * 0.68)
                .background([Color.blue, .pink, .indigo][index].gradient, in: .rect(cornerRadius: 12))
                .overlay {
                    RoundedRectangle(cornerRadius: 12).strokeBorder(.white.opacity(0.6), lineWidth: 2)
                }
                .offset(x: isComplete ? offset * height * 0.3 : 0)
                .rotationEffect(.degrees(isComplete ? Double(offset) * 13 : 0))
        }
    }

    @ViewBuilder
    private func card(_ scene: PracticeScene, fraction: CGFloat) -> some View {
        scene.Artwork
            .frame(width: height * fraction, height: height * fraction)
            .clipShape(.rect(cornerRadius: 15))
            .overlay {
                RoundedRectangle(cornerRadius: 15).strokeBorder(.white.opacity(0.9), lineWidth: 2)
            }
            .shadow(color: .black.opacity(0.18), radius: 5, y: 3)
    }
}
