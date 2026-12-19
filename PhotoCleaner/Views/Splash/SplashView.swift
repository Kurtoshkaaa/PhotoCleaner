import SwiftUI

struct SplashView: View {

    /*
     MARK: - Properties
     */

    let startAction: () -> Void

    @Environment(\.accessibilityReduceMotion) private var isMotionReduced
    @State private var isAnimating = false
    @State private var hasShownIntro = false

    /*
     MARK: - Body
     */

    var body: some View {
        ZStack {
            PhotoCleanerBackground()

            Logo
                .aspectRatio(1, contentMode: .fit)
                .frame(maxWidth: 256)
                .padding(.horizontal, 48)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("PhotoCleaner")
        }
        .task {
            await startAfterIntro()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            if hasShownIntro {
                startAction()
            }
        }
    }

    @ViewBuilder
    private var Logo: some View {
        let logo = Image(.splashLogo).resizable().scaledToFit()

        if isMotionReduced {
            logo
        } else {
            ZStack {
                EllipticalGradient(
                    colors: [PhotoCleanerStyle.violet.opacity(0.52), .clear],
                    endRadiusFraction: 0.5
                )
                .scaleEffect(1.65)
                .opacity(isAnimating ? 0.85 : 0)
                .animation(.easeOut(duration: 0.68), value: isAnimating)

                /*
                 */

                logo
                    .overlay { Shine.mask(logo) }
                    .opacity(isAnimating ? 1 : 0)
                    .animation(.easeOut(duration: 0.34).delay(0.43), value: isAnimating)

                SplashOutline(isDrawing: isAnimating)
                    .opacity(isAnimating ? 0 : 1)
                    .animation(.easeIn(duration: 0.27).delay(0.57), value: isAnimating)

                GeometryReader { geometry in
                    let scale = geometry.size.width / 720
                    sparkle(delay: 0.38)
                        .position(x: 122 * scale, y: 137 * scale)
                    sparkle(delay: 0.64)
                        .position(x: 369 * scale, y: 567 * scale)
                }
            }
            .scaleEffect(isAnimating ? 1 : 0.91)
            .animation(.timingCurve(0.16, 1, 0.3, 1, duration: 0.86), value: isAnimating)
        }
    }

    @ViewBuilder
    private var Shine: some View {
        GeometryReader { geometry in
            LinearGradient(
                colors: [.clear, .white.opacity(0.62), .clear],
                startPoint: .leading,
                endPoint: .trailing
            )
            .frame(width: geometry.size.width * 0.32)
            .scaleEffect(y: 1.4)
            .rotationEffect(.degrees(20))
            .offset(x: geometry.size.width * (isAnimating ? 1.18 : -0.48))
            .animation(.easeInOut(duration: 0.78).delay(0.58), value: isAnimating)
        }
    }

    /*
     MARK: - Helpers
     */

    private func sparkle(delay: Double) -> some View {
        Image(systemName: "sparkle")
            .font(.system(size: 30))
            .foregroundStyle(.white)
            .shadow(color: .orange, radius: 5)
            .shadow(color: .yellow, radius: 12)
            .scaleEffect(isAnimating ? 1 : 0.15)
            .opacity(isAnimating ? 1 : 0)
            .animation(.easeOut(duration: 0.22).delay(delay), value: isAnimating)
            .opacity(isAnimating ? 0 : 1)
            .animation(.easeIn(duration: 0.22).delay(delay + 0.22), value: isAnimating)
    }

    /*
     MARK: - Actions
     */

    private func startAfterIntro() async {
        if !isMotionReduced {
            isAnimating = true
            // The light sweep can finish behind ATT or fade out with the splash.
            do {
                try await Task.sleep(for: .milliseconds(950))
            } catch {
                return
            }
        }

        hasShownIntro = true
        startAction()
    }
}

#Preview {
    SplashView {}
}
