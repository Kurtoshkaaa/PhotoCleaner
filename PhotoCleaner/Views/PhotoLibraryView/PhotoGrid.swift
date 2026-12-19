import SwiftUI

struct PhotoGrid: View {

    /*
     MARK: - Properties
     */

    let photos: [PhotoItem]
    var isSelecting = false
    var isReview = false
    @Binding var idsSelected: Set<String>

    @EnvironmentObject private var library: PhotosLibraryViewModel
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
                LazyVGrid(columns: columns, spacing: spacing) {
                    ForEach(photos) { photo in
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
                        .accessibilityLabel("Photo from \(photo.dateTitle)")
                        .accessibilityValue(getStatus(for: photo))
                        .accessibilityAddTraits(idsSelected.contains(photo.id) ? .isSelected : [])
                        .overlay(alignment: .topTrailing) {
                            badge(for: photo)
                        }
                    }
                }
                .simultaneousGesture(selectionGesture(cell: cell), isEnabled: isSelecting)
                .padding(.bottom, 12)
            }
            .scrollIndicators(.hidden)
        }
        .fullScreenCover(item: $photoPreview) { photo in
            PhotoPreview(photo: photo)
        }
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
            .buttonStyle(.glass)
            .buttonBorderShape(.circle)
            .controlSize(.regular)
            .padding(6)
        } else {
            Group {
                if isSelecting {
                    Image(systemName: idsSelected.contains(photo.id) ? "checkmark.circle.fill" : "circle")
                        .font(.title2.bold())
                        .foregroundStyle(.white, PhotoCleanerStyle.violet)
                } else if library.session.idsMarked.contains(photo.id) {
                    Image(systemName: "trash.fill")
                        .padding(6)
                        .background(PhotoCleanerStyle.coral, in: .circle)
                } else if library.session.idsKept.contains(photo.id) {
                    Image(systemName: "checkmark")
                        .padding(6)
                        .background(PhotoCleanerStyle.violet, in: .circle)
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

    private func selectionGesture(cell: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 12)
            .onChanged { value in
                if isDraggingSelection == nil {
                    isDraggingSelection = abs(value.translation.width) > abs(value.translation.height)
                }

                guard
                    isDraggingSelection == true
                else { return }

                select(at: value.startLocation, cell: cell)
                select(at: value.location, cell: cell)
            }
            .onEnded { _ in
                isDraggingSelection = nil
            }
    }

    private func select(at location: CGPoint, cell: CGFloat) {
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
            photos.indices.contains(index)
        else { return }

        idsSelected.insert(photos[index].id)
    }

    private func getStatus(for photo: PhotoItem) -> LocalizedStringKey {
        if library.session.idsMarked.contains(photo.id) {
            return "In trash"
        }

        return library.session.idsKept.contains(photo.id) ? "Kept" : "Not reviewed"
    }
}
