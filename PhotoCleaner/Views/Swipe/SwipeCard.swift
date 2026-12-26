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
    @State private var frames: [CGImage] = []
    @State private var scrubFraction: Double?
    let isCurrent: Bool
    let isRevealed: Bool
    let depth: CGFloat
    let isReady: Bool
    let decision: SwipeSession.Decision?
    let setReadyAction: (Bool) -> Void
    let canSkip: Bool
    let toggleControlsAction: () -> Void
    let previewAction: (Bool) -> Void
    let favoriteAction: () -> Void
    let albumAction: () -> Void
    let postponeAction: (Int) -> Void
    let moveAction: () -> Void
    @AppStorage("swipeUp") private var up = SwipeShortcut.favorite
    @AppStorage("swipeDown") private var down = SwipeShortcut.tomorrow
    let swipeAction: (SwipeSession.Decision) -> Void

    @Environment(\.isPrivateReview) private var isPrivateReview
    @Environment(\.dynamicTypeSize) private var sizeText
    @Environment(\.accessibilityReduceMotion) private var isMotionReduced
    @GestureState(resetTransaction: Transaction(animation: .snappy(duration: 0.25)))
    private var translation: CGSize = .zero
    @Environment(\.cleanerTheme) private var theme

    private var isVertical: Bool {
        decision == nil && abs(translation.height) > abs(translation.width)
    }

    private var shortcut: SwipeShortcut { translation.height < 0 ? up : down }
    private var canPerformShortcut: Bool { shortcut != .off && (shortcut != .move || canSkip) }

    private var title: LocalizedStringKey {
        if isVertical { return shortcut == .move && !canSkip ? "Last photo" : LocalizedStringKey(shortcut.rawValue) }
        return isKeeping ? "Keep" : "Trash"
    }

    private var symbol: String {
        if isVertical { return shortcut.symbol }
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
        if isVertical { return shortcut == .favorite ? PhotoCleanerStyle.pink : .blue }
        return isKeeping ? theme.color : PhotoCleanerStyle.coral
    }

    private let threshold: CGFloat = 80
    private var cornerRadius: CGFloat { isFocused ? 0 : 30 }

    private var strength: Double {
        if isVertical && shortcut == .off { return 0 }
        return decision == nil ? min(1, max(abs(translation.width), abs(translation.height)) / threshold) : 1
    }

    private var feedback: Feedback? {
        guard
            isCurrent,
            strength > 0,
            !isVertical || canPerformShortcut
        else { return nil }

        return Feedback(decision: isVertical ? nil : (isKeeping ? .keep : .trash), tint: tint, strength: strength)
    }

    private var verticalOffset: CGFloat {
        guard
            !isMotionReduced,
            decision == nil
        else { return 0 }

        if isVertical { return canPerformShortcut ? translation.height * 0.44 : 0 }
        return min(20, max(-20, translation.height * 0.22))
    }

    /*
     MARK: - Body
     */

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            let offset = decision == nil ? (isVertical ? 0 : translation.width) : width * (movesRight ? 1.35 : -1.35)

            PhotoImage(photo: photo, style: .card, accent: $accent, isPreloading: !isCurrent, setReadyAction: setReadyAction)
                .background(PhotoCleanerStyle.background)
                .overlay {
                    if
                        photo.isVideo,
                        !isPrivateReview,
                        isCurrent
                    {
                        ClipPlayer(item: photo, frames: $frames, scrubFraction: scrubFraction).allowsHitTesting(false)
                    }
                }
                .overlay {
                    if isRevealed {
                        PhotoOverlay
                    }
                }
                .clipShape(.rect(cornerRadius: cornerRadius))
                .overlay {
                    if !isFocused {
                        RoundedRectangle(cornerRadius: cornerRadius)
                            .strokeBorder(.white.opacity(0.22), lineWidth: 1)
                    }
                    RoundedRectangle(cornerRadius: cornerRadius)
                        .strokeBorder(
                            LinearGradient(colors: [tint, .white, tint],
                                           startPoint: UnitPoint(x: strength - 1, y: 0),
                                           endPoint: UnitPoint(x: strength, y: 1)),
                            lineWidth: 3
                        )
                        .opacity(strength)
                    if !isMotionReduced {
                        RoundedRectangle(cornerRadius: cornerRadius)
                            .strokeBorder(.radialGradient(colors: [.white, .white.opacity(0)], center: UnitPoint(
                                x: 0.5 + min(0.5, max(-0.5, translation.width / 180)),
                                y: 0.5 + min(0.5, max(-0.5, translation.height / 180))),
                                startRadius: 0, endRadius: width * 0.46), lineWidth: 3)
                            .opacity(strength)
                            .allowsHitTesting(false)
                    }
                }
                .contentShape(.rect(cornerRadius: cornerRadius))
                .shadow(color: .black.opacity(0.26), radius: 12, y: 5)
                .brightness(-0.12 * depth)
                .scaleEffect(isFocused ? 1 : 1 - 0.052 * depth, anchor: .bottom)
                .offset(y: isFocused ? 0 : 9 * depth)
                .rotation3DEffect(.degrees(isMotionReduced || isFocused ? 0 : -2 * depth), axis: (x: 1, y: 0, z: 0))
                .animation(isMotionReduced ? nil : .easeOut(duration: 0.22), value: isRevealed)
                .rotationEffect(.degrees(isMotionReduced ? 0 : offset / max(width, 1) * 12))
                .offset(x: isMotionReduced ? 0 : offset, y: verticalOffset)
                .onChange(of: feedback) {
                    if isCurrent { updateFeedbackAction(feedback) }
                }
                .sensoryFeedback(trigger: feedback?.strength == 1 && decision == nil) { _, reached in
                    reached ? haptic.impact : nil
                }
                .opacity(isMotionReduced && decision != nil ? 0 : 1)
                .highPriorityGesture(dragGesture(width: width), isEnabled: isCurrent && isReady && decision == nil)
                .overlay(alignment: .top) {
                    if
                        isCurrent,
                        !frames.isEmpty,
                        !isPrivateReview,
                        !isFocused,
                        decision == nil,
                        translation == .zero
                    {
                        VideoFilmstrip(frames: frames) { scrubFraction = $0 }
                            .padding(.horizontal, 18)
                            .padding(.top, 18)
                    }
                }
                .allowsHitTesting(isCurrent && decision == nil)
                .accessibilityHidden(!isCurrent)
        }
    }

    @ViewBuilder
    private var PhotoOverlay: some View {
        ZStack(alignment: .bottomLeading) {
            LinearGradient(colors: [.clear, .black.opacity(isFocused ? 0 : 0.64)], startPoint: .init(x: 0.5, y: 0.76), endPoint: .bottom)
                .contentShape(.rect)
                .gesture(
                    TapGesture(count: 2).onEnded { previewAction(true) }
                        .exclusively(before: TapGesture().onEnded { toggleControlsAction() })
                )
                .onLongPressGesture { previewAction(true) }
                .allowsHitTesting(isReady && !isPrivateReview)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Photo from \(photo.dateTitle), \(photo.detailTitle)")
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { toggleControlsAction() }
                .accessibilityAction(named: "Toggle zoom") { previewAction(true) }
                .accessibilityIdentifier("swipe-photo")
                .accessibilityHidden(!isReady || isPrivateReview)

            LinearGradient(
                colors: [tint.opacity(0.38), .clear],
                startPoint: isVertical ? .top : movesRight ? .leading : .trailing,
                endPoint: .center
            )
            .opacity(strength)
            .allowsHitTesting(false)
            .accessibilityHidden(true)

            PhotoMetadata
        }
        .overlay(alignment: isVertical ? .top : movesRight ? .topLeading : .topTrailing) {
            Label(title, systemImage: symbol)
                .font(.title3.bold())
                .foregroundStyle(.white)
                .padding(.horizontal, 18)
                .padding(.vertical, 11)
                .photoGlass(in: .capsule, tint: tint)
                .overlay { Capsule().strokeBorder(.white.opacity(0.85), lineWidth: 2) }
                .scaleEffect(isMotionReduced ? 1 : 0.78 + 0.22 * strength)
                .rotationEffect(.degrees(isMotionReduced || isVertical ? 0 : (movesRight ? -9 : 9) * strength))
                .padding(20)
                .padding(.top, isFocused ? 98 : 0)
                .opacity(strength)
                .accessibilityHidden(true)
        }
    }

    @ViewBuilder
    private var PhotoMetadata: some View {
        HStack {
            HStack(spacing: 6) {
                if photo.isFavorite {
                    Image(systemName: "heart.fill")
                        .accessibilityLabel("Favorite")
                }
                if photo.isLive {
                    Image(systemName: "livephoto")
                } else if photo.isVideo {
                    Image(systemName: "play.fill")
                }

                ViewThatFits(in: .horizontal) {
                    if !sizeText.isAccessibilitySize {
                        HStack(spacing: 8) {
                            Text(photo.dateTitle)
                            if photo.isVideo {
                                Text(photo.durationTitle).monospacedDigit()
                            } else if let bytes = photo.bytes {
                                Text(bytes.fileSizeTitle).monospacedDigit()
                            }
                        }
                        .fixedSize()
                    }
                    Text(photo.dateTitle).minimumScaleFactor(0.6)
                }
            }
            .font(.subheadline.weight(.semibold))
            .lineLimit(1)
            .padding(.horizontal, 13)
            .padding(.vertical, 9)
            .photoGlass(in: .capsule)
            .allowsHitTesting(false)

            Spacer(minLength: 10)

            Button("View full photo", systemImage: "arrow.up.left.and.arrow.down.right") { previewAction(false) }
                .labelStyle(.iconOnly)
                .buttonBorderShape(.circle)
                .photoControlStyle()
                .controlSize(.large)
                .disabled(!isReady)
        }
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
        .padding(14)
        .opacity(isFocused ? 0 : 1 - strength)
        .allowsHitTesting(!isFocused)
        .accessibilityHidden(isFocused)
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
                } else {
                    switch distance < 0 ? up : down {
                    case .favorite: favoriteAction()
                    case .album: albumAction()
                    case .tomorrow: postponeAction(1)
                    case .week: postponeAction(7)
                    case .move: if canSkip { moveAction() }
                    case .zoom: previewAction(true)
                    case .off: break
                    }
                }
            }
    }
}
