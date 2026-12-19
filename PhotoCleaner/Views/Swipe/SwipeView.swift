import SwiftUI

struct SwipeView: View {

    /*
     MARK: - Properties
     */

    @EnvironmentObject private var library: PhotosLibraryViewModel
    @EnvironmentObject private var navigation: RootViewModel
    @Environment(\.dynamicTypeSize) private var sizeText
    @Environment(\.accessibilityReduceMotion) private var isMotionReduced

    @State private var photoPreview: PhotoItem?
    @State private var idsReady = Set<String>()
    @State private var decision: SwipeSession.Decision?

    private var session: SwipeSession {
        library.session
    }

    /*
     MARK: - Body
     */

    var body: some View {
        PhotoPage(title: "PhotoCleaner") {
            if library.photos.isEmpty {
                ContentUnavailableView("No photos yet", systemImage: "photo.stack", description: Text("Photos you add to your library will appear here."))
            } else if let photo = library.photosVisible.first {
                ProgressHeader

                /*
                 */

                Color.clear
                    .overlay { CardStack }
                    .padding(.bottom, 12)

                /*
                 */

                HStack(spacing: 12) {
                    Button("Trash", systemImage: "trash.fill") {
                        swipe(.trash, photo: photo)
                    }
                    .buttonStyle(PhotoActionStyle(isDestructive: true))
                    .disabled(!idsReady.contains(photo.id))

                    UndoButton

                    Button("Keep", systemImage: "checkmark") {
                        swipe(.keep, photo: photo)
                    }
                    .buttonStyle(PhotoActionStyle())
                }
                .labelStyle(PhotoDecisionLabelStyle())
                .allowsHitTesting(decision == nil)
                .padding(.top, 6)
                .padding(.bottom, 18)
            } else {
                SessionSummary
            }
        }
        .fullScreenCover(item: $photoPreview) { photo in
            PhotoPreview(photo: photo, isSwipe: true)
        }
        .sensoryFeedback(.impact(weight: .light), trigger: session.countReviewed)
    }

    @ViewBuilder
    private var CardStack: some View {
        let photos = library.photosVisible
        ZStack {
            ForEach(photos) { item in
                let isCurrent = item.id == photos.first?.id
                SwipeCard(
                    photo: item,
                    isCurrent: isCurrent,
                    isRevealed: isCurrent || decision != nil,
                    isReady: idsReady.contains(item.id),
                    decision: isCurrent ? decision : nil,
                    setReadyAction: { setReady($0, for: item.id) },
                    previewAction: { photoPreview = item },
                    swipeAction: { swipe($0, photo: item) }
                )
                .zIndex(isCurrent ? 1 : 0)
            }
        }
    }

    /*
     MARK: - Progress
     */

    @ViewBuilder
    private var ProgressHeader: some View {
        VStack(spacing: 10) {
            HStack(spacing: 14) {
                ViewThatFits(in: .horizontal) {
                    Text("\(session.countReviewed) of \(library.photos.count) reviewed")
                    Text("\(session.countReviewed)/\(library.photos.count)")
                }
                .foregroundStyle(.secondary)
                .accessibilityLabel("\(session.countReviewed) of \(library.photos.count) reviewed")

                Spacer(minLength: 0)

                Label("\(session.idsMarked.count)", systemImage: "trash.fill")
                    .foregroundStyle(PhotoCleanerStyle.pink)
                    .accessibilityLabel("\(session.idsMarked.count) in trash")

                Label("\(session.idsKept.count)", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(PhotoCleanerStyle.lavender)
                    .accessibilityLabel("\(session.idsKept.count) kept")
            }
            .font(sizeText.isAccessibilitySize ? .caption.weight(.semibold) : .subheadline.weight(.semibold))
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .monospacedDigit()
            .contentTransition(.numericText())

            ProgressView(value: Double(session.countReviewed), total: Double(library.photos.count))
                .tint(PhotoCleanerStyle.lavender)
                .accessibilityHidden(true)
        }
        .animation(isMotionReduced ? nil : .snappy(duration: 0.24), value: session.countReviewed)
    }

    @ViewBuilder
    private var UndoButton: some View {
        Button("Undo last swipe", systemImage: "arrow.uturn.backward", action: library.undo)
            .foregroundStyle(.white)
            .labelStyle(.iconOnly)
            .buttonStyle(.glass)
            .buttonBorderShape(.circle)
            .controlSize(.extraLarge)
            .disabled(!session.canUndo)
    }

    @ViewBuilder
    private var SessionSummary: some View {
        ScrollView {
            VStack(spacing: 18) {
                Image(.onboardingImageStep3)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: 255)
                    .accessibilityHidden(true)

                Text("All caught up!")
                    .font(.system(.largeTitle, design: .rounded, weight: .bold))

                Text("\(session.idsKept.count) kept · \(session.idsMarked.count) in trash")
                    .foregroundStyle(.secondary)

                if !session.idsMarked.isEmpty {
                    Button("Review trash", systemImage: "trash", action: navigation.showReview)
                        .buttonStyle(PhotoActionStyle())
                } else {
                    Button("Start over", systemImage: "arrow.clockwise", action: library.startOver)
                        .buttonStyle(PhotoActionStyle())
                }

                if session.canUndo {
                    Button("Undo last swipe", systemImage: "arrow.uturn.backward", action: library.undo)
                        .buttonStyle(.glass)
                        .controlSize(.large)
                }
            }
            .multilineTextAlignment(.center)
            .padding(.vertical, 20)
        }
        .defaultScrollAnchor(.center, for: .alignment)
    }

    /*
     MARK: - Actions
     */

    private func setReady(_ isReady: Bool, for id: String) {
        if isReady {
            idsReady.insert(id)
        } else {
            idsReady.remove(id)
        }
    }

    private func swipe(_ choice: SwipeSession.Decision, photo: PhotoItem) {
        guard
            decision == nil,
            choice == .keep || idsReady.contains(photo.id)
        else { return }

        withAnimation(isMotionReduced ? .linear(duration: 0.1) : .easeOut(duration: 0.22)) {
            decision = choice
        } completion: {
            library.swipe(photo.id, decision: choice)
            decision = nil
        }
    }
}
