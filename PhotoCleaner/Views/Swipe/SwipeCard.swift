import Photos
import SwiftUI

struct SwipeCard: View {

    /*
     MARK: - Properties
     */

    let photo: PhotoItem
    let isCurrent: Bool
    let isRevealed: Bool
    let isReady: Bool
    let decision: SwipeSession.Decision?
    let setReadyAction: (Bool) -> Void
    let previewAction: () -> Void
    let swipeAction: (SwipeSession.Decision) -> Void

    @Environment(\.dynamicTypeSize) private var sizeText
    @Environment(\.accessibilityReduceMotion) private var isMotionReduced
    @GestureState(resetTransaction: Transaction(animation: .snappy(duration: 0.25)))
    private var translation: CGFloat = 0

    private var isKeeping: Bool {
        decision == .keep || (decision == nil && translation > 0)
    }

    private var tint: Color {
        isKeeping ? PhotoCleanerStyle.violet : PhotoCleanerStyle.coral
    }

    private var strength: Double {
        decision == nil ? min(1, abs(translation) / 80) : 1
    }

    /*
     MARK: - Body
     */

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            let offset = decision == nil ? translation : width * (isKeeping ? 1.35 : -1.35)

            PhotoImage(photo: photo, style: .card, setReadyAction: setReadyAction)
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
                        .strokeBorder(tint, lineWidth: 3)
                        .opacity(strength)
                }
                .contentShape(.rect(cornerRadius: 30))
                .shadow(color: .black.opacity(0.26), radius: 12, y: 5)
                .brightness(isRevealed ? 0 : -0.18)
                .scaleEffect(isRevealed ? 1 : 0.92, anchor: .bottom)
                .offset(y: isRevealed ? 0 : 11)
                .animation(isMotionReduced ? nil : .easeOut(duration: 0.22), value: isRevealed)
                .rotationEffect(.degrees(isMotionReduced ? 0 : offset / max(width, 1) * 12))
                .offset(x: isMotionReduced ? 0 : offset)
                .opacity(isMotionReduced && decision != nil ? 0 : 1)
                .highPriorityGesture(dragGesture(width: width), isEnabled: isCurrent && isReady && decision == nil)
                .allowsHitTesting(isCurrent && decision == nil)
                .accessibilityHidden(!isCurrent)
        }
    }

    @ViewBuilder
    private var PhotoOverlay: some View {
        ZStack(alignment: .bottomLeading) {
            LinearGradient(colors: [.clear, .black.opacity(0.8)], startPoint: .init(x: 0.5, y: 0.72), endPoint: .bottom)
                .contentShape(.rect)
                .gesture(TapGesture().onEnded { previewAction() })
                .allowsHitTesting(isReady)
                .accessibilityHidden(true)

            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(photo.dateTitle)
                            .font(.title3.bold())
                            .lineLimit(1)
                            .minimumScaleFactor(0.5)
                        if photo.asset.isFavorite {
                            Image(systemName: "heart.fill")
                                .accessibilityLabel("Favorite")
                        }
                    }
                    if !sizeText.isAccessibilitySize {
                        Text(photo.resolutionTitle)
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

                Spacer(minLength: 10)

                Button("View full photo", systemImage: "arrow.up.left.and.arrow.down.right", action: previewAction)
                    .labelStyle(.iconOnly)
                    .buttonBorderShape(.circle)
                    .photoControlStyle()
                    .controlSize(.large)
                    .disabled(!isReady)
            }
            .foregroundStyle(.white)
            .padding(14)
        }
        .overlay(alignment: isKeeping ? .topLeading : .topTrailing) {
            Label(isKeeping ? "Keep" : "Trash", systemImage: isKeeping ? "checkmark" : "trash.fill")
                .font(.title3.bold())
                .foregroundStyle(.white)
                .padding(.horizontal, 18)
                .padding(.vertical, 11)
                .photoGlass(in: .capsule, tint: tint)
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
                translation = value.translation.width
            }
            .onEnded { value in
                let distance = value.translation.width
                let prediction = value.predictedEndTranslation.width
                let isFlick = abs(distance) > 24 && abs(prediction) > width * 0.48 && distance.sign == prediction.sign

                guard
                    abs(distance) > abs(value.translation.height),
                    abs(distance) > width * 0.21 || isFlick
                else { return }

                swipeAction(distance > 0 ? .keep : .trash)
            }
    }
}
