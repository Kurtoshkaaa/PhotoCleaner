import SwiftUI

struct DeckArtwork: View {

    /*
     MARK: - Properties
     */

    let symbol: String
    @Environment(\.cleanerTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var isMotionReduced
    @State private var isVisible = false

    /*
     MARK: - Body
     */

    var body: some View {
        ZStack {
            ForEach(0..<3) { index in
                let colors = [PhotoCleanerStyle.pink, theme.light, theme.color]
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(colors[index].gradient)
                    .overlay {
                        RoundedRectangle(cornerRadius: 22).stroke(.white.opacity(0.5))
                    }
                    .overlay {
                        if index == 2 {
                            Image(systemName: symbol).font(.system(size: 36, weight: .bold)).foregroundStyle(.white)
                        }
                    }
                    .shadow(color: colors[index].opacity(0.32), radius: 10, y: 6)
                    .frame(width: 86, height: 94)
                    .rotationEffect(.degrees(isVisible || isMotionReduced ? [-20, 17, -3][index] : 0))
                    .offset(x: isVisible || isMotionReduced ? [-21, 20, 0][index] : 0, y: index == 2 ? 5 : -5)
            }
            Image(systemName: "sparkles").font(.title.bold()).foregroundStyle(theme.light).offset(x: 71, y: -51)
        }
        .padding(30)
        .accessibilityHidden(true)
        .onAppear { withAnimation(isMotionReduced ? nil : .spring(duration: 0.5)) { isVisible = true } }
    }
}
