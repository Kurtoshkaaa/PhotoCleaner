import Photos
import SwiftUI

struct SwipeCard: View {

    /*
     MARK: - Properties
     */

    struct Feedback: Equatable {
        let decision: SwipeSession.Decision?
        let tint: Color
        let strength: Double
    }

    let photo: PhotoItem
    let isFocused: Bool
    let isReversed: Bool
    let haptic: SwipeHaptic
    @Binding var accent: Color?
    let updateFeedbackAction: (Feedback?) -> Void
    let isCurrent: Bool
    let isRevealed: Bool
    let depth: CGFloat
    let isReady: Bool
    let decision: SwipeSession.Decision?
    let setReadyAction: (Bool) -> Void
    let canSkip: Bool
    let previewAction: (Bool) -> Void
    let favoriteAction: () -> Void
    let skipAction: () -> Void
    let swipeAction: (SwipeSession.Decision) -> Void

    @Environment(\.dynamicTypeSize) private var sizeText
    @Environment(\.accessibilityReduceMotion) private var isMotionReduced
    @GestureState(resetTransaction: Transaction(animation: .snappy(duration: 0.25)))
    private var translation: CGSize = .zero
    @Environment(\.cleanerTheme) private var theme

    private var isVertical: Bool {
        decision == nil && abs(translation.height) > abs(translation.width)
    }

    private var isFavoriteGesture: Bool { translation.height < 0 }

    private var title: LocalizedStringKey {
        if isVertical { return isFavoriteGesture ? "Favorite" : (canSkip ? "Later" : "Last photo") }
        return isKeeping ? "Keep" : "Trash"
    }

    private var symbol: String {
        if isVertical { return isFavoriteGesture ? "heart.fill" : "arrow.down.to.line" }
        return isKeeping ? "checkmark" : "trash.fill"
    }

    private var isKeeping: Bool {
        if let decision { return decision == .keep }
        return SwipeSession.Decision.getChoice(isRight: translation.width > 0, isReversed: isReversed) == .keep
    }

    private var movesRight: Bool {
        isKeeping != isReversed
    }

    private var tint: Color {
        if isVertical { return isFavoriteGesture ? PhotoCleanerStyle.pink : .blue }
        return isKeeping ? theme.color : PhotoCleanerStyle.coral
    }

    private let threshold: CGFloat = 80

    private var strength: Double {
        decision == nil ? min(1, max(abs(translation.width), abs(translation.height)) / threshold) : 1
    }

    private var feedback: Feedback? {
        guard
            isCurrent,
            strength > 0,
            !isVertical || isFavoriteGesture || canSkip
        else { return nil }

        return Feedback(decision: isVertical ? nil : (isKeeping ? .keep : .trash), tint: tint, strength: strength)
    }

    /*
     MARK: - Body
     */

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            let offset = decision == nil ? (isVertical ? 0 : translation.width) : width * (movesRight ? 1.35 : -1.35)

            PhotoImage(photo: photo, style: .card, accent: $accent, setReadyAction: setReadyAction)
                .background(PhotoCleanerStyle.background)
                .overlay {
                    if isRevealed {
                        PhotoOverlay
                    }
                }
                .clipShape(.rect(cornerRadius: 30))
                .overlay {
                    RoundedRectangle(cornerRadius: 30)
                        .strokeBorder(.white.opacity(0.22), lineWidth: 1)
                    RoundedRectangle(cornerRadius: 30)
                        .strokeBorder(
                            LinearGradient(colors: [tint, .white, tint],
                                           startPoint: UnitPoint(x: strength - 1, y: 0),
                                           endPoint: UnitPoint(x: strength, y: 1)),
                            lineWidth: 3
                        )
                        .opacity(strength)
                }
                .contentShape(.rect(cornerRadius: 30))
                .shadow(color: .black.opacity(0.26), radius: 12, y: 5)
                .brightness(-0.12 * depth)
                .scaleEffect(1 - 0.052 * depth, anchor: .bottom)
                .offset(y: 9 * depth)
                .rotation3DEffect(.degrees(isMotionReduced ? 0 : -2 * depth), axis: (x: 1, y: 0, z: 0))
                .animation(isMotionReduced ? nil : .easeOut(duration: 0.22), value: isRevealed)
                .rotationEffect(.degrees(isMotionReduced ? 0 : offset / max(width, 1) * 12))
                .offset(x: isMotionReduced ? 0 : offset, y: isVertical && !isMotionReduced ? translation.height * 0.44 : 0)
                .onChange(of: feedback) {
                    if isCurrent { updateFeedbackAction(feedback) }
                }
                .sensoryFeedback(trigger: feedback?.strength == 1 && decision == nil) { _, reached in
                    reached ? haptic.impact : nil
                }
                .opacity(isMotionReduced && decision != nil ? 0 : 1)
                .highPriorityGesture(dragGesture(width: width), isEnabled: isCurrent && isReady && decision == nil)
                .allowsHitTesting(isCurrent && decision == nil)
                .accessibilityHidden(!isCurrent)
        }
    }

    @ViewBuilder
    private var PhotoOverlay: some View {
        ZStack(alignment: .bottomLeading) {
            LinearGradient(colors: [.clear, .black.opacity(isFocused ? 0.18 : 0.8)], startPoint: .init(x: 0.5, y: 0.72), endPoint: .bottom)
                .contentShape(.rect)
                .gesture(
                    TapGesture(count: 2).onEnded { previewAction(true) }
                        .exclusively(before: TapGesture().onEnded { previewAction(false) })
                )
                .onLongPressGesture { previewAction(true) }
                .allowsHitTesting(isReady)
                .accessibilityHidden(true)

            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(photo.dateTitle)
                            .font(.title3.bold())
                            .lineLimit(1)
                            .minimumScaleFactor(0.5)
                        if photo.isLive {
                            Image(systemName: "livephoto")
                        } else if photo.isVideo {
                            Image(systemName: "play.fill")
                        }
                        if photo.isFavorite {
                            Image(systemName: "heart.fill")
                                .accessibilityLabel("Favorite")
                        }
                    }
                    if !sizeText.isAccessibilitySize {
                        Text(photo.detailTitle)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                            .monospacedDigit()
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.white.opacity(0.8))
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .photoGlass(in: .rect(cornerRadius: 20))
                .allowsHitTesting(false)
                .opacity(isFocused ? 0 : 1)
                .accessibilityHidden(isFocused)

                Spacer(minLength: 10)

                Button("View full photo", systemImage: "arrow.up.left.and.arrow.down.right") { previewAction(false) }
                    .labelStyle(.iconOnly)
                    .buttonBorderShape(.circle)
                    .photoControlStyle()
                    .controlSize(.large)
                    .disabled(!isReady)
            }
            .foregroundStyle(.white)
            .padding(14)
        }
        .overlay(alignment: movesRight ? .topLeading : .topTrailing) {
            Label(title, systemImage: symbol)
                .font(.title3.bold())
                .foregroundStyle(.white)
                .padding(.horizontal, 18)
                .padding(.vertical, 11)
                .photoGlass(in: .capsule, tint: tint)
                .overlay { Capsule().strokeBorder(.white.opacity(0.85), lineWidth: 2) }
                .scaleEffect(isMotionReduced ? 1 : 0.78 + 0.22 * strength)
                .rotationEffect(.degrees(isMotionReduced ? 0 : (movesRight ? -9 : 9) * strength))
                .padding(20)
                .opacity(strength)
                .accessibilityHidden(true)
        }
    }

    /*
     MARK: - Actions
     */

    private func dragGesture(width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 10, coordinateSpace: .global)
            .updating($translation) { value, translation, _ in
                translation = value.translation
            }
            .onEnded { value in
                let isVerticalDrag = abs(value.translation.height) > abs(value.translation.width)
                let distance = isVerticalDrag ? value.translation.height : value.translation.width
                let prediction = isVerticalDrag ? value.predictedEndTranslation.height : value.predictedEndTranslation.width
                let isFlick = abs(distance) > 24 && abs(prediction) > width * 0.48 && distance.sign == prediction.sign

                guard
                    abs(distance) >= threshold || isFlick
                else { return }

                if !isVerticalDrag {
                    swipeAction(.getChoice(isRight: distance > 0, isReversed: isReversed))
                } else if distance < 0 {
                    favoriteAction()
                } else if canSkip {
                    skipAction()
                }
            }
    }
}
