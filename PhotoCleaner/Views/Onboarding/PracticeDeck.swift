import SwiftUI

struct PracticeDeck: View {

    /*
     MARK: - Properties
     */

    private enum Choice {
        case keep, review
    }

    @Environment(\.accessibilityReduceMotion) private var isMotionReduced
    @Environment(\.cleanerTheme) private var theme
    @AppStorage("swipeReversed") private var isReversed = false
    @AppStorage("swipeHaptic") private var haptic = "medium"

    @State private var history: [Choice] = []
    @GestureState private var drag: CGFloat = 0

    private var count: Int { PracticeScene.allCases.count }
    private var isFinished: Bool { history.count == count }
    private var right: Choice { isReversed ? .review : .keep }
    private var left: Choice { isReversed ? .keep : .review }

    /*
     MARK: - Body
     */

    var body: some View {
        VStack(spacing: 16) {
            GeometryReader { geometry in
                let side = min(geometry.size.height * 0.92, geometry.size.width * 0.71)
                ZStack {
                    if isFinished {
                        Summary
                    }

                    ForEach(PracticeScene.allCases.reversed(), id: \.rawValue) { scene in
                        card(scene, size: side, width: geometry.size.width)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

            /*
             */

            HStack(spacing: 22) {
                decisionButton(left)

                Button("Undo practice swipe", systemImage: "arrow.uturn.backward") {
                    _ = history.popLast()
                }
                .labelStyle(.iconOnly)
                .photoControlStyle()
                .buttonBorderShape(.circle)
                .controlSize(.large)
                .disabled(history.isEmpty)
                .accessibilityIdentifier("practice-undo")

                decisionButton(right)
            }
        }
        .animation(isMotionReduced ? nil : .snappy(duration: 0.27), value: history)
        .sensoryFeedback(trigger: history) { _, _ in
            switch haptic {
            case "off": nil
            case "light": .impact(weight: .light)
            case "strong": .impact(weight: .heavy)
            default: .impact(weight: .medium)
            }
        }
    }

    @ViewBuilder
    private func card(_ scene: PracticeScene, size: CGFloat, width: CGFloat) -> some View {
        let index = scene.rawValue
        let position = index - history.count
        let isCurrent = position == 0
        let direction: CGFloat = index.isMultiple(of: 2) ? 1 : -1
        let resting = isCurrent ? drag : direction * 19
        let offset = position < 0 ? (history[index] == right ? width : -width) : resting
        let angle = isCurrent ? drag / 13 : direction * 10

        scene.Artwork
            .frame(width: size, height: size)
            .clipShape(.rect(cornerRadius: 24))
            .overlay {
                RoundedRectangle(cornerRadius: 24)
                    .strokeBorder(.white.opacity(0.88), lineWidth: 4)
            }
            .overlay(alignment: .topLeading) {
                if isCurrent {
                    Text("Demo \(index + 1)/\(count)")
                        .font(.caption.bold())
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(.black.opacity(0.4), in: .capsule)
                        .padding(12)
                }
            }
            .overlay {
                if isCurrent && abs(drag) > 12 {
                    let isKeeping = (drag > 0 ? right : left) == .keep
                    Image(systemName: isKeeping ? "checkmark" : "trash.fill")
                        .font(.title.bold())
                        .foregroundStyle(.white)
                        .padding(18)
                        .background(isKeeping ? theme.color : PhotoCleanerStyle.coral, in: .circle)
                        .opacity(min(1, abs(drag) / 54))
                }
            }
            .shadow(color: .black.opacity(0.24), radius: 12, y: 8)
            .scaleEffect(position > 0 ? 0.94 : 1)
            .rotationEffect(.degrees(isMotionReduced ? (isCurrent ? 0 : direction * 8) : angle))
            .offset(x: isMotionReduced && position < 0 ? 0 : offset)
            .opacity(position < 0 ? 0 : 1)
            .allowsHitTesting(isCurrent)
            .accessibilityElement(children: .ignore)
            .accessibilityHidden(!isCurrent)
            .accessibilityLabel(scene.title)
            .accessibilityValue("Practice card \(index + 1) of \(count)")
            .accessibilityAction(named: "Keep") { decide(.keep) }
            .accessibilityAction(named: "Review") { decide(.review) }
            .simultaneousGesture(swipeGesture(width: size), isEnabled: isCurrent)
    }

    @ViewBuilder
    private var Summary: some View {
        let kept = history.filter { $0 == .keep }.count
        VStack(spacing: 12) {
            Image(systemName: "checkmark.seal.fill")
                .font(.largeTitle)
                .foregroundStyle(theme.light)
                .accessibilityHidden(true)
            Text("Practice complete")
                .font(.system(.title3, design: .rounded, weight: .bold))
            Text("\(kept) kept · \(count - kept) for review")
                .font(.subheadline)
            Button("Try again", systemImage: "arrow.counterclockwise") {
                history.removeAll()
            }
            .photoControlStyle()
        }
        .padding(16)
        .photoGlass(in: .rect(cornerRadius: 26))
        .transition(.opacity)
    }

    @ViewBuilder
    private func decisionButton(_ choice: Choice) -> some View {
        let isKeeping = choice == .keep
        Button {
            decide(choice)
        } label: {
            Image(systemName: isKeeping ? "checkmark" : "trash.fill")
                .font(.title3.bold())
                .frame(width: 52, height: 52)
                .photoGlass(in: .circle, tint: isKeeping ? theme.color : PhotoCleanerStyle.coral, isInteractive: true)
        }
        .buttonStyle(.plain)
        .disabled(isFinished)
        .opacity(isFinished ? 0.4 : 1)
        .accessibilityLabel(isKeeping ? "Keep demo photo" : "Review demo photo")
        .accessibilityIdentifier(isKeeping ? "practice-keep" : "practice-review")
    }

    /*
     MARK: - Actions
     */

    private func swipeGesture(width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 10)
            .updating($drag) { value, state, _ in
                if abs(value.translation.width) > abs(value.translation.height) {
                    state = value.translation.width
                }
            }
            .onEnded { value in
                let translation = value.translation
                guard
                    abs(translation.width) > abs(translation.height),
                    abs(translation.width) > width * 0.2
                else { return }

                decide(translation.width > 0 ? right : left)
            }
    }

    private func decide(_ choice: Choice) {
        guard
            !isFinished
        else { return }

        history.append(choice)
    }
}
