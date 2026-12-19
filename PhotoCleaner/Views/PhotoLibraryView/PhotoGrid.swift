import SwiftUI

struct PhotoGrid: View {

    /*
     MARK: - Properties
     */

    let photos: [PhotoItem]
    var sections: [MediaSection] = []
    var isSelecting = false
    var isReview = false
    @Binding var idsSelected: Set<String>

    @EnvironmentObject private var library: PhotosLibraryViewModel
    @Environment(\.cleanerTheme) private var theme
    @Namespace private var namespace
    @Environment(\.accessibilityReduceMotion) private var isMotionReduced
    @State private var photoPreview: PhotoItem?
    @State private var isDraggingSelection: Bool?

    private let spacing: CGFloat = 6
    private var columnsCount: Int {
        guard
            isReview
        else { return 3 }

        switch photos.count {
        case 1: return 1
        case 2, 4: return 2
        default: return 3
        }
    }

    /*
     MARK: - Body
     */

    var body: some View {
        GeometryReader { geometry in
            let cell = (geometry.size.width - spacing * CGFloat(columnsCount - 1)) / CGFloat(columnsCount)
            let columns = Array(repeating: GridItem(.fixed(cell), spacing: spacing), count: columnsCount)

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    ForEach(sections.isEmpty ? [MediaSection(id: "all", title: "", items: photos)] : sections) { section in
                        if !section.title.isEmpty {
                            Text(section.title)
                                .font(.headline)
                                .accessibilityAddTraits(.isHeader)
                        }
                        grid(section.items, columns: columns, cell: cell)
                    }
                }
                .padding(.bottom, 12)
            }
            .scrollIndicators(.hidden)
        }
        .fullScreenCover(item: $photoPreview) { photo in
            if isMotionReduced {
                PhotoPreview(photo: photo)
            } else {
                PhotoPreview(photo: photo)
                    .navigationTransition(.zoom(sourceID: photo.id, in: namespace))
            }
        }
    }

    @ViewBuilder
    private func grid(_ items: [PhotoItem], columns: [GridItem], cell: CGFloat) -> some View {
        LazyVGrid(columns: columns, spacing: spacing) {
            ForEach(items) { photo in
                Button {
                    select(photo)
                } label: {
                    PhotoImage(photo: photo, style: columnsCount == 1 ? .card : .thumbnail)
                        .frame(width: cell, height: cell)
                        .overlay {
                            if idsSelected.contains(photo.id) {
                                Color.black.opacity(0.28)
                            }
                        }
                        .clipShape(.rect(cornerRadius: columnsCount == 1 ? 26 : 15))
                        .contentShape(.rect(cornerRadius: columnsCount == 1 ? 26 : 15))
                }
                .buttonStyle(.plain)
                .matchedTransitionSource(id: photo.id, in: namespace)
                .accessibilityLabel(photo.isVideo ? "Video from \(photo.dateTitle)" : "Photo from \(photo.dateTitle)")
                .overlay(alignment: .bottomLeading) {
                    HStack(spacing: 4) {
                        if photo.isFavorite { Image(systemName: "heart.fill") }
                        if photo.isLive { Image(systemName: "livephoto") }
                        if photo.isVideo { Label(photo.durationTitle, systemImage: "play.fill") }
                    }
                    .font(.caption2.bold())
                    .foregroundStyle(.white)
                    .shadow(radius: 2)
                    .padding(8)
                    .allowsHitTesting(false)
                }
                .accessibilityValue(getStatus(for: photo))
                .accessibilityAddTraits(idsSelected.contains(photo.id) ? .isSelected : [])
                .overlay(alignment: .topTrailing) {
                    badge(for: photo)
                }
            }
        }
        .simultaneousGesture(selectionGesture(items, cell: cell), isEnabled: isSelecting)
    }

    @ViewBuilder
    private func badge(for photo: PhotoItem) -> some View {
        if isReview {
            Button("Keep photo from \(photo.dateTitle)", systemImage: "arrow.uturn.backward") {
                library.review([photo.id], decision: .keep)
            }
            .labelStyle(.iconOnly)
            .font(.body.bold())
            .foregroundStyle(.white)
            .photoControlStyle()
            .buttonBorderShape(.circle)
            .controlSize(.regular)
            .padding(6)
        } else {
            Group {
                if isSelecting {
                    Image(systemName: idsSelected.contains(photo.id) ? "checkmark.circle.fill" : "circle")
                        .font(.title2.bold())
                        .foregroundStyle(.white, theme.color)
                } else if library.session.idsMarked.contains(photo.id) {
                    Image(systemName: "trash.fill")
                        .padding(6)
                        .background(PhotoCleanerStyle.coral, in: .circle)
                } else if library.session.idsKept.contains(photo.id) {
                    Image(systemName: "checkmark")
                        .padding(6)
                        .background(theme.color, in: .circle)
                }
            }
            .font(.caption.bold())
            .foregroundStyle(.white)
            .shadow(radius: 3)
            .padding(7)
            .accessibilityHidden(true)
            .allowsHitTesting(false)
        }
    }

    /*
     MARK: - Actions
     */

    private func select(_ photo: PhotoItem) {
        guard
            isSelecting
        else {
            photoPreview = photo
            return
        }

        if !idsSelected.insert(photo.id).inserted {
            idsSelected.remove(photo.id)
        }
    }

    private func selectionGesture(_ items: [PhotoItem], cell: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 12)
            .onChanged { value in
                if isDraggingSelection == nil {
                    isDraggingSelection = abs(value.translation.width) > abs(value.translation.height)
                }

                guard
                    isDraggingSelection == true
                else { return }

                select(at: value.startLocation, items: items, cell: cell)
                select(at: value.location, items: items, cell: cell)
            }
            .onEnded { _ in
                isDraggingSelection = nil
            }
    }

    private func select(at location: CGPoint, items: [PhotoItem], cell: CGFloat) {
        guard
            location.x >= 0,
            location.y >= 0
        else { return }

        let stride = cell + spacing
        let column = Int(location.x / stride)
        let row = Int(location.y / stride)
        let index = row * columnsCount + column

        guard
            column < columnsCount,
            items.indices.contains(index)
        else { return }

        idsSelected.insert(items[index].id)
    }

    private func getStatus(for photo: PhotoItem) -> LocalizedStringKey {
        if library.session.idsMarked.contains(photo.id) {
            return "In trash"
        }

        return library.session.idsKept.contains(photo.id) ? "Kept" : "Not reviewed"
    }
}
