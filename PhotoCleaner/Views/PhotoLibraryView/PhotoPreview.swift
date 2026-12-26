import Photos
import SwiftUI

struct PhotoPreview: View {

    /*
     MARK: - Properties
     */

    let photo: PhotoItem
    var isSwipe = false
    var isInspecting = false
    var isZoomed = false

    @Environment(\.dismiss) private var dismiss
    @Environment(\.isProtectionLocked) private var isProtectionLocked
    @Environment(\.isPrivateReview) private var isPrivateReview
    @Environment(\.accessibilityReduceMotion) private var isMotionReduced
    @EnvironmentObject private var library: PhotosLibraryViewModel
    @State private var isReady = false
    @State private var isSavingStill = false
    @State private var isShowingDetails = false
    @State private var isReadingText = false
    @State private var isFindingMatches = false
    @State private var isSharingSafely = false
    @State private var shouldReviewText = false
    @State private var zoom: CGFloat = 1
    @State private var offset = CGSize.zero
    @GestureState private var magnification: CGFloat = 1
    @GestureState private var translation = CGSize.zero

    /*
     MARK: - Body
     */

    var body: some View {
        if
            isProtectionLocked,
            library.isProtected(library.getItem(photo.id) ?? photo)
        {
            NavigationStack {
                ProtectedMediaGate()
                    .toolbar { Button("Close") { dismiss() } }
                    .background { PhotoCleanerBackground() }
            }
        } else {
            Preview
        }
    }

    @ViewBuilder
    private var Preview: some View {
        VStack(spacing: 16) {
            HStack {
                VStack(alignment: .leading) {
                    Text(photo.dateTitle)
                        .font(.headline)
                    Text((library.getItem(photo.id) ?? photo).detailTitle)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("Details", systemImage: "info.circle") { isShowingDetails = true }
                Button("Close", systemImage: "xmark") { dismiss() }
            }
            .labelStyle(.iconOnly)
            .photoControlStyle()
            .buttonBorderShape(.circle)
            .controlSize(.large)
            .padding(.horizontal, 20)

            /*
             */

            if photo.isVideo {
                VideoPreview(photo: photo, isReady: $isReady, canEdit: !isInspecting)
            } else {
                ZoomableImage
            }

            /*
             */

            if !isInspecting {
                if !photo.isVideo {
                    HStack(spacing: 12) {
                        Button("Find similar", systemImage: "photo.stack") { isFindingMatches = true }
                            .accessibilityIdentifier("photo-similar")
                        if photo.isLive {
                            Button("Save still", systemImage: "livephoto") { isSavingStill = true }
                        }
                        Button(photo.isScreenshot ? "Screenshot assistant" : "Text & codes", systemImage: "text.viewfinder") {
                            isReadingText = true
                        }
                        .accessibilityIdentifier("photo-assistant")
                        Button("Safe share", systemImage: "lock.shield") { isSharingSafely = true }
                            .accessibilityIdentifier("photo-share-safe")
                    }
                    .labelStyle(.iconOnly)
                    .photoControlStyle()
                    .buttonBorderShape(.circle)
                    .controlSize(.large)
                    .disabled(!isReady)
                }
                PhotoDecisionBar {
                    if library.isProtected(photo) {
                        Label("Protected", systemImage: "heart.fill").font(.subheadline)
                    } else if !library.session.idsMarked.contains(photo.id) {
                        Button("Trash", systemImage: "trash.fill") { review(.trash) }
                            .buttonStyle(PhotoActionStyle(isDestructive: true))
                            .disabled(!isReady)
                    }

                    Button("Keep", systemImage: "checkmark") { review(.keep) }
                        .buttonStyle(PhotoActionStyle())
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 12)
            }
        }
        .background(.black)
        .environment(\.colorScheme, .dark)
        .task(id: photo.id) { await library.measureIfNeeded(photo) }
        .onAppear { zoom = isZoomed ? 2.5 : 1 }
        .onReceive(library.$photos) { photos in
            if !photos.contains(where: { $0.id == photo.id }) {
                dismiss()
            }
        }
        .sheet(isPresented: $isFindingMatches) { VisualSearchView(photo: photo) }
        .sheet(isPresented: $isSharingSafely) { SafeShareView(photo: photo) }
        .sheet(isPresented: $isSavingStill) { LiveStillView(item: photo) }
        .sheet(isPresented: $isReadingText, onDismiss: finishAssistant) {
            ScreenshotAssistant(item: photo) { shouldReviewText = true }
        }
        .sheet(isPresented: $isShowingDetails) { PhotoDetails(photo: library.getItem(photo.id) ?? photo) }
    }

    @ViewBuilder
    private var ZoomableImage: some View {
        GeometryReader { geometry in
            let size = geometry.size
            let scale = min(6, max(1, zoom * magnification))
            let delta = CGSize(width: offset.width + translation.width, height: offset.height + translation.height)
            Color.black.overlay {
                PhotoImage(photo: photo, style: .preview) { isReady = $0 }
                    .scaleEffect(scale)
                    .offset(limit(delta, scale: scale, size: size))
            }
            .clipped()
            .contentShape(.rect)
            .gesture(
                MagnifyGesture()
                    .updating($magnification) { value, state, _ in state = value.magnification }
                    .onEnded { value in
                        zoom = min(6, max(1, zoom * value.magnification))
                        offset = limit(offset, scale: zoom, size: size)
                    }
            )
            .simultaneousGesture(
                DragGesture()
                    .updating($translation) { value, state, _ in state = value.translation }
                    .onEnded { value in
                        let delta = CGSize(width: offset.width + value.translation.width,
                                           height: offset.height + value.translation.height)
                        offset = limit(delta, scale: zoom, size: size)
                    },
                isEnabled: zoom > 1
            )
            .onTapGesture(count: 2) { point in
                withAnimation(isMotionReduced ? nil : .snappy) {
                    zoom = zoom > 1 ? 1 : 2.5
                    let origin = CGSize(width: (size.width / 2 - point.x) * zoom, height: (size.height / 2 - point.y) * zoom)
                    offset = limit(origin, scale: zoom, size: size)
                }
            }
            .onLongPressGesture {
                if !isPrivateReview { isShowingDetails = true }
            }
            .accessibilityLabel("Photo from \(photo.dateTitle)")
            .accessibilityAction(named: "Toggle zoom") {
                zoom = zoom > 1 ? 1 : 2.5
                offset = .zero
            }
        }
    }

    /*
     MARK: - Actions
     */

    private func finishAssistant() {
        defer { shouldReviewText = false }
        guard
            shouldReviewText,
            let current = library.getItem(photo.id),
            current.asset.modificationDate == photo.asset.modificationDate,
            !library.isProtected(current),
            !library.session.idsMarked.contains(photo.id)
        else { return }

        review(.trash)
    }

    private func review(_ decision: SwipeSession.Decision) {
        if isSwipe {
            library.swipe(photo.id, decision: decision)
        } else {
            library.review([photo.id], decision: decision)
        }
        dismiss()
    }

    private func limit(_ value: CGSize, scale: CGFloat, size: CGSize) -> CGSize {
        let width = CGFloat(max(1, photo.asset.pixelWidth))
        let height = CGFloat(max(1, photo.asset.pixelHeight))
        let factor = min(size.width / width, size.height / height) * scale
        let horizontal = max(0, (width * factor - size.width) / 2)
        let vertical = max(0, (height * factor - size.height) / 2)
        return CGSize(width: min(horizontal, max(-horizontal, value.width)),
                      height: min(vertical, max(-vertical, value.height)))
    }
}

struct PhotoDetails: View {

    /*
     MARK: - Properties
     */

    let photo: PhotoItem
    @Environment(\.dismiss) private var dismiss

    /*
     MARK: - Body
     */

    var body: some View {
        NavigationStack {
            List {
                LabeledContent("Date", value: photo.asset.creationDate?.formatted() ?? photo.dateTitle)
                LabeledContent("Dimensions", value: photo.resolutionTitle)
                LabeledContent("Size", value: photo.bytes?.fileSizeTitle ?? String(localized: "Unavailable"))
                LabeledContent("Type", value: photo.isVideo ? String(localized: "Video") : photo.isLive ? String(localized: "Live Photo") : String(localized: "Photo"))
                if photo.isVideo { LabeledContent("Duration", value: photo.durationTitle) }
                if photo.isFavorite { Label("Favorite", systemImage: "heart.fill") }
            }
            .scrollContentBackground(.hidden)
            .background { PhotoCleanerBackground() }
            .navigationTitle("Details")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                Button("Done") { dismiss() }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
