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
    @State private var isSummaryVisible = false
    @State private var isChoosingSession = false
    @State private var isZoomed = false
    @State private var photoDetails: PhotoItem?
    @Environment(\.cleanerTheme) private var theme
    @State private var idsReady = Set<String>()
    @State private var decision: SwipeSession.Decision?

    private var session: SwipeSession {
        library.session
    }

    /*
     MARK: - Body
     */

    var body: some View {
        PhotoPage(title: "Swipe") {
            if library.photos.isEmpty {
                ContentUnavailableView("No photos yet", systemImage: "photo.stack", description: Text("Photos you add to your library will appear here."))
            } else if let photo = library.photosVisible.first {
                ProgressHeader

                /*
                 */

                Color.clear
                    .overlay { CardStack }
                    .task(id: photo.id) { await library.measureIfNeeded(photo) }
                    .padding(.bottom, 12)

                /*
                 */

                PhotoDecisionBar {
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
                .allowsHitTesting(decision == nil)
                .padding(.top, 6)
                .padding(.bottom, 18)
            } else {
                SessionSummary
            }
        }
        .sheet(isPresented: $isChoosingSession) {
            SessionPicker()
        }
        .sheet(item: $photoDetails) { photo in
            PhotoDetails(photo: photo)
        }
        .fullScreenCover(item: $photoPreview) { photo in
            PhotoPreview(photo: photo, isSwipe: true, isZoomed: isZoomed)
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
                    canSkip: session.canSkip,
                    previewAction: { zoom in
                        isZoomed = zoom
                        photoPreview = item
                    },
                    detailsAction: { photoDetails = item },
                    favoriteAction: { library.favorite(item) },
                    skipAction: { library.skip(item.id) },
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
            HStack {
                Button(session.title, systemImage: "line.3.horizontal.decrease") {
                    isChoosingSession = true
                }
                .photoControlStyle()
                .lineLimit(1)
                .disabled(decision != nil)

                Spacer(minLength: 0)

                if !sizeText.isAccessibilitySize {
                    UpcomingPhotos
                }

                if let item = library.photosVisible.first {
                    Menu {
                        Button("Favorite and keep", systemImage: "heart.fill") { library.favorite(item) }
                        Button("Move to end", systemImage: "arrow.down.to.line") { library.skip(item.id) }
                            .disabled(!session.canSkip)
                        Button("Details", systemImage: "info.circle") { photoDetails = item }
                    } label: {
                        Image(systemName: "ellipsis").frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("Photo actions")
                    .disabled(decision != nil)
                }
            }

            HStack(spacing: 14) {
                ViewThatFits(in: .horizontal) {
                    Text("\(session.countReviewed) of \(session.ids.count) reviewed")
                    Text("\(session.countReviewed)/\(session.ids.count)")
                }
                .foregroundStyle(.secondary)
                .accessibilityLabel("\(session.countReviewed) of \(session.ids.count) reviewed")

                Spacer(minLength: 0)

                Label("\(library.volumeMarked.title)", systemImage: "trash.fill")
                    .foregroundStyle(PhotoCleanerStyle.pink)
                    .accessibilityLabel("\(session.idsMarked.count) in trash, \(library.volumeMarked.title)")

                Label("\(session.countKept)", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(theme.light)
                    .accessibilityLabel("\(session.countKept) kept")
            }
            .font(sizeText.isAccessibilitySize ? .caption.weight(.semibold) : .subheadline.weight(.semibold))
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .monospacedDigit()
            .contentTransition(.numericText())

            ProgressView(value: Double(session.countReviewed), total: Double(session.ids.count))
                .tint(theme.light)
                .accessibilityHidden(true)
        }
        .animation(isMotionReduced ? nil : .snappy(duration: 0.24), value: session.countReviewed)
    }

    @ViewBuilder
    private var UpcomingPhotos: some View {
        let items = session.idsUpcoming.dropFirst().compactMap(library.getItem)
        HStack(spacing: -18) {
            ForEach(Array(items.enumerated()), id: \.element.id) { position, item in
                PhotoImage(photo: item, style: .thumbnail)
                    .frame(width: 29, height: 35)
                    .clipShape(.rect(cornerRadius: 7))
                    .overlay { RoundedRectangle(cornerRadius: 7).strokeBorder(.white.opacity(0.7)) }
                    .rotationEffect(.degrees(Double(position - 1) * 8))
                    .zIndex(Double(items.count - position))
            }
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    @ViewBuilder
    private var UndoButton: some View {
        Button("Undo last swipe", systemImage: "arrow.uturn.backward", action: library.undo)
            .foregroundStyle(.white)
            .labelStyle(.iconOnly)
            .photoControlStyle()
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
                    .frame(maxWidth: 218)
                    .scaleEffect(isMotionReduced || isSummaryVisible ? 1 : 0.78)
                    .animation(.spring(duration: 0.48), value: isSummaryVisible)
                    .accessibilityHidden(true)

                Text(session.title)
                    .font(.headline)
                    .foregroundStyle(theme.light)

                Text(session.ids.isEmpty ? "Nothing to swipe" : "All caught up!")
                    .font(.system(.largeTitle, design: .rounded, weight: .bold))

                if session.ids.isEmpty {
                    Text("Try another collection. Protected favorites stay out of swipe sessions.")
                        .foregroundStyle(.secondary)
                } else {
                    VStack(spacing: 6) {
                        Text("\(session.countReviewed) reviewed").font(.headline)
                        Text("\(session.countKept) kept · \(session.countMarked) in trash")
                        if !session.idsMarked.isEmpty {
                            Text("Total in Review · \(library.volumeMarked.title)")
                                .foregroundStyle(theme.light)
                        }
                    }
                    .foregroundStyle(.secondary)
                }

                if
                    session.isQuick,
                    !session.nextQuick.isEmpty
                {
                    Button("Next \(session.nextQuick.count) photos", systemImage: "bolt.fill", action: library.startQuick)
                        .buttonStyle(PhotoActionStyle())
                }

                if !session.idsMarked.isEmpty {
                    Button("Review trash", systemImage: "trash", action: navigation.showReview)
                        .buttonStyle(PhotoActionStyle())
                }

                Button("Change collection", systemImage: "line.3.horizontal.decrease") {
                    isChoosingSession = true
                }
                .photoControlStyle()
                .controlSize(.large)

                if session.countKept > 0 {
                    Button("Start over", systemImage: "arrow.clockwise", action: library.startOver)
                        .photoControlStyle()
                        .controlSize(.large)
                }

                if session.canUndo {
                    Button("Undo last swipe", systemImage: "arrow.uturn.backward", action: library.undo)
                        .photoControlStyle()
                        .controlSize(.large)
                }
            }
            .multilineTextAlignment(.center)
            .padding(.vertical, 20)
        }
        .defaultScrollAnchor(.center, for: .alignment)
        .onAppear { isSummaryVisible = true }
        .onDisappear { isSummaryVisible = false }
        .sensoryFeedback(.success, trigger: isSummaryVisible) { _, visible in
            visible && session.isQuick && !session.ids.isEmpty
        }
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
