import SwiftUI

struct Milestones: View {

    /*
     MARK: - Properties
     */

    let progress: ReviewActivity
    @Environment(\.cleanerTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var isMotionReduced
    @State private var isVisible = false

    /*
     MARK: - Body
     */

    var body: some View {
        let total = progress.total
        let weekly = Calendar.current.dateInterval(of: .weekOfYear, for: Date()).map { progress.reviewed(in: $0) } ?? 0
        VStack(alignment: .leading, spacing: 14) {
            Label("Level \(progress.level)", systemImage: "star.fill").font(.title2.bold())
            ProgressView(value: Double(total % 100), total: 100).tint(.mint)
            LabeledContent("Next level", value: "\(total) / \(progress.level * 100)")
            LabeledContent("Best day", value: progress.bestDay, format: .number)
            Text("Weekly challenge").font(.headline)
            Text("\(weekly) of \(100) reviewed").font(.subheadline)
            ProgressView(value: Double(min(weekly, 100)), total: 100).tint(.white)
            HStack {
                medal("sparkles", title: "First steps", won: total > 0)
                medal("flame.fill", title: "Three in a row", won: progress.streak >= 3)
                medal("crown.fill", title: "Century", won: total >= 100)
                medal("calendar", title: "Weekly challenge", won: weekly >= 100)
            }
        }
        .foregroundStyle(.white)
        .padding(20)
        .background(LinearGradient(colors: [theme.color, PhotoCleanerStyle.surface], startPoint: .topLeading, endPoint: .bottomTrailing), in: .rect(cornerRadius: 26))
        .onAppear { isVisible = true }
    }

    @ViewBuilder
    private func medal(_ symbol: String, title: LocalizedStringKey, won: Bool) -> some View {
        Image(systemName: symbol)
            .font(.headline.bold())
            .foregroundStyle(won ? .yellow : .white.opacity(0.45))
            .frame(width: 46, height: 46)
            .background(.white.opacity(won ? 0.2 : 0.05), in: .circle)
            .overlay { Circle().strokeBorder(won ? .yellow : .white.opacity(0.2), lineWidth: 2) }
            .scaleEffect(won && !isVisible && !isMotionReduced ? 0.5 : 1)
            .animation(isMotionReduced ? nil : .spring(duration: 0.55), value: isVisible)
            .frame(maxWidth: .infinity)
            .accessibilityLabel(title)
            .accessibilityValue(won ? "Earned" : "Locked")
    }
}
