import SwiftUI

struct SwipePracticeCard: View {

    /*
     MARK: - Properties
     */

    private enum Direction: String, CaseIterable {
        case left, up, down, right
    }

    @AppStorage("swipeUp") private var up = SwipeShortcut.favorite
    @AppStorage("swipeDown") private var down = SwipeShortcut.tomorrow
    @AppStorage("swipeReversed") private var isReversed = false
    @AppStorage("swipeHaptic") private var haptic = SwipeHaptic.medium
    @Environment(\.cleanerTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var isMotionReduced
    @GestureState private var offset = CGSize.zero
    @State private var direction: Direction?
    @State private var step = 0

    private var scene: PracticeScene {
        PracticeScene.allCases[step % PracticeScene.allCases.count]
    }

    /*
     MARK: - Body
     */

    var body: some View {
        VStack(spacing: 14) {
            scene.Artwork
                .aspectRatio(1.7, contentMode: .fit)
                .clipShape(.rect(cornerRadius: 22))
                .overlay {
                    RoundedRectangle(cornerRadius: 22).strokeBorder(.white.opacity(0.76), lineWidth: 2)
                }
                .overlay(alignment: .bottom) {
                    Label("Example", systemImage: "hand.draw.fill")
                        .foregroundStyle(.white)
                        .font(.caption.weight(.semibold))
                        .padding(10)
                        .background(.black.opacity(0.42), in: .capsule)
                        .padding(10)
                }
                .offset(x: isMotionReduced ? 0 : offset.width / 4, y: isMotionReduced ? 0 : offset.height / 4)
                .rotationEffect(.degrees(isMotionReduced ? 0 : offset.width / 18))
                .gesture(practiceGesture())
                .accessibilityHidden(true)

            /*
             */

            GlassEffectContainer(spacing: 6) {
                HStack(spacing: 10) {
                    ForEach(Direction.allCases, id: \.self) { action in
                        Button {
                            tryGesture(action)
                        } label: {
                            Image(systemName: "arrow.\(action.rawValue)")
                                .font(.headline.bold())
                                .frame(width: 46, height: 46)
                                .foregroundStyle(direction == action ? .white : Color.primary)
                                .photoGlass(in: .circle, tint: direction == action ? theme.color : nil, isInteractive: true)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(title(action))
                        .accessibilityIdentifier("practice-direction-\(action.rawValue)")
                    }
                }
            }

            Text(direction.map { title($0) } ?? "Try swiping")
                .font(.headline)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .contentTransition(.opacity)
        }
        .padding(.horizontal, 12)
        .animation(isMotionReduced ? nil : .snappy(duration: 0.18), value: step)
        .sensoryFeedback(trigger: step) { _, _ in haptic.impact }
    }

    /*
     MARK: - Actions
     */

    private func tryGesture(_ action: Direction) {
        direction = action
        step += 1
    }

    private func practiceGesture() -> some Gesture {
        DragGesture(minimumDistance: 12)
            .updating($offset) { value, state, _ in state = value.translation }
            .onEnded { value in
                let distance = value.translation
                guard
                    max(abs(distance.width), abs(distance.height)) >= 32
                else { return }

                if abs(distance.width) > abs(distance.height) {
                    tryGesture(distance.width > 0 ? .right : .left)
                } else {
                    tryGesture(distance.height > 0 ? .down : .up)
                }
            }
    }

    /*
     MARK: - Helpers
     */

    private func title(_ action: Direction) -> LocalizedStringKey {
        switch action {
        case .left: isReversed ? "Keep" : "Trash"
        case .right: isReversed ? "Trash" : "Keep"
        case .up: LocalizedStringKey(up.rawValue)
        case .down: LocalizedStringKey(down.rawValue)
        }
    }
}
