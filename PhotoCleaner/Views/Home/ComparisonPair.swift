import Photos
import SwiftUI

struct ComparisonPair: View {

    /*
     MARK: - Properties
     */

    let first: PhotoItem
    let second: PhotoItem
    let secondNumber: Int
    let plan: ComparisonPlan
    let toggleKeepAction: (String) -> Void

    @Environment(\.cleanerTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var isMotionReduced
    @Environment(\.dynamicTypeSize) private var sizeText
    @State private var preview: PhotoItem?
    @State private var zoom = ComparisonZoom()
    @State private var isReversed = false
    @GestureState private var zoomActive: ComparisonZoom?
    @GestureState private var isComparing = false

    private var photos: [PhotoItem] {
        isComparing != isReversed ? [second, first] : [first, second]
    }

    /*
     MARK: - Body
     */

    var body: some View {
        VStack(spacing: 10) {
            Color.clear
                .aspectRatio(1.42, contentMode: .fit)
                .overlay {
                    GeometryReader { geometry in
                        let pane = CGSize(width: (geometry.size.width - 10) / 2, height: geometry.size.height)
                        HStack(spacing: 10) {
                            ForEach(photos) { photo in
                                paneContent(photo, in: pane)
                            }
                        }
                        .gesture(magnification(in: pane))
                    }
                }

            /*
             */

            HStack(spacing: 10) {
                ForEach(photos) { photo in
                    keepButton(photo)
                }
            }

            Controls
        }
        .fullScreenCover(item: $preview) { photo in
            PhotoPreview(photo: photo, isInspecting: true)
        }
    }

    @ViewBuilder
    private func paneContent(_ photo: PhotoItem, in pane: CGSize) -> some View {
        let transform = zoomActive ?? zoom
        let image = getSize(photo)
        let number = photo.id == first.id ? 1 : secondNumber
        let isKept = plan.keep.contains(photo.id) || plan.locked.contains(photo.id)
        let shape = RoundedRectangle(cornerRadius: 22)
        PhotoImage(photo: photo, style: .card)
            .scaleEffect(transform.scale)
            .offset(transform.getOffset(image: image, in: pane))
            .frame(width: pane.width, height: pane.height)
            .clipShape(shape)
            .contentShape(shape)
            .highPriorityGesture(pan(image: image, in: pane), isEnabled: zoom.scale > 1)
            .onTapGesture(count: 2) { point in
                toggleZoom(around: point, image: image, in: pane)
            }
            .overlay(alignment: .top) {
                HStack {
                    Text(number, format: .number)
                        .font(.subheadline.bold())
                        .foregroundStyle(.white)
                        .padding(8)
                        .background(.black.opacity(0.55), in: .circle)
                        .accessibilityHidden(true)
                    Spacer()
                    Button("Preview photo \(number)", systemImage: "arrow.up.left.and.arrow.down.right") {
                        preview = photo
                    }
                    .labelStyle(.iconOnly)
                    .font(.footnote.bold())
                    .foregroundStyle(.white)
                    .photoControlStyle()
                    .buttonBorderShape(.circle)
                    .controlSize(.large)
                    .accessibilityHint("\(photo.dateTitle), \(photo.detailTitle)")
                }
                .padding(8)
            }
            .overlay { shape.strokeBorder(isKept ? theme.light : .white.opacity(0.22), lineWidth: isKept ? 2.5 : 1) }
    }

    @ViewBuilder
    private func keepButton(_ photo: PhotoItem) -> some View {
        let isSaved = plan.locked.contains(photo.id)
        let isMarked = plan.marked.contains(photo.id)
        let isKept = plan.keep.contains(photo.id)
        let number = photo.id == first.id ? 1 : secondNumber
        Button {
            toggleKeepAction(photo.id)
        } label: {
            Group {
                if isSaved {
                    Label("Kept", systemImage: "lock.fill")
                } else if isMarked {
                    Label("In Review", systemImage: "trash.fill")
                } else {
                    Label("Keep", systemImage: isKept ? "checkmark.circle.fill" : "circle")
                }
            }
            .font(.subheadline.bold())
            .padding(.vertical, 13)
            .frame(maxWidth: .infinity)
            .photoGlass(in: .capsule, tint: isKept || isSaved ? theme.color : nil, isInteractive: !isMarked && !isSaved)
        }
        .buttonStyle(.plain)
        .disabled(isSaved || isMarked)
        .accessibilityLabel(isSaved ? "Photo \(number) kept" : isMarked ? "Photo \(number) in Review" : "Keep photo \(number)")
        .accessibilityAddTraits(isKept || isSaved ? .isSelected : [])
    }

    @ViewBuilder
    private var Controls: some View {
        let layout = sizeText.isAccessibilitySize ? AnyLayout(VStackLayout()) : AnyLayout(HStackLayout())
        layout {
            Button {
                let pane = CGSize(width: 1, height: 1)
                toggleZoom(around: CGPoint(x: 0.5, y: 0.5), image: pane, in: pane)
            } label: {
                Label(zoom.scale == 1 ? "Zoom both" : "Reset zoom",
                      systemImage: zoom.scale == 1 ? "plus.magnifyingglass" : "minus.magnifyingglass")
                    .padding(.vertical, 13)
                    .frame(maxWidth: .infinity)
                    .contentShape(.rect)
            }

            Label("Hold to swap", systemImage: "arrow.left.arrow.right")
                .foregroundStyle(isComparing ? .primary : theme.light)
                .padding(.vertical, 13)
                .frame(maxWidth: .infinity)
                .contentShape(.rect)
                .gesture(DragGesture(minimumDistance: 0).updating($isComparing) { _, state, _ in
                    state = true
                })
                .accessibilityAddTraits(.isButton)
                .accessibilityLabel("Swap photos")
                .accessibilityAction { isReversed.toggle() }
        }
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(theme.light)
    }

    /*
     MARK: - Actions
     */

    private func toggleZoom(around point: CGPoint, image: CGSize, in pane: CGSize) {
        withAnimation(isMotionReduced ? nil : .snappy(duration: 0.2)) {
            zoom = zoom.scale > 1 ? ComparisonZoom() : zoom.zoomed(by: 2.5, around: point, image: image, in: pane)
        }
    }

    private func magnification(in pane: CGSize) -> some Gesture {
        func getZoom(_ value: MagnifyGesture.Value) -> ComparisonZoom {
            let isFirst = value.startAnchor.x <= 0.5
            let photo = isFirst ? photos[0] : photos[1]
            let start = value.startAnchor.x * (2 * pane.width + 10)
            let anchor = CGPoint(x: isFirst ? start : start - pane.width - 10, y: value.startAnchor.y * pane.height)
            return zoom.zoomed(by: value.magnification, around: anchor, image: getSize(photo), in: pane)
        }

        return MagnifyGesture()
            .updating($zoomActive) { value, state, _ in state = getZoom(value) }
            .onEnded { value in zoom = getZoom(value) }
    }

    private func pan(image: CGSize, in pane: CGSize) -> some Gesture {
        DragGesture()
            .updating($zoomActive) { value, state, _ in
                state = zoom.panned(by: value.translation, image: image, in: pane)
            }
            .onEnded { value in
                zoom = zoom.panned(by: value.translation, image: image, in: pane)
            }
    }

    private func getSize(_ photo: PhotoItem) -> CGSize {
        CGSize(width: photo.asset.pixelWidth, height: photo.asset.pixelHeight)
    }
}
