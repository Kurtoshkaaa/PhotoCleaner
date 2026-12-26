import SwiftUI

struct PhotoGrid: View {

    /*
     MARK: - Properties
     */

    let photos: [PhotoItem]
    var sections: [MediaSection] = []
    var isSelecting = false
    var isReview = false
    var isLibrary = false
    var positionKey: String?
    @State private var sectionVisible: String?
    @Environment(\.scenePhase) private var phase
    var jumpTarget: Binding<String?> = .constant(nil)
    @AppStorage("galleryColumns") private var density = 3
    @State private var scrollIndex = 0
    @State private var isScrolling = false
    @Binding var idsSelected: Set<String>

    @EnvironmentObject private var library: PhotosLibraryViewModel
    @Environment(\.cleanerTheme) private var theme
    @Namespace private var namespace
    @Environment(\.accessibilityReduceMotion) private var isMotionReduced
    @State private var survivor: PhotoItem?
    @State private var photoPreview: PhotoItem?
    @State private var isDraggingSelection: Bool?

    private let spacing: CGFloat = 6
    private var columnsCount: Int {
        if isLibrary { return max(2, min(density, 5)) }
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

            ScrollViewReader { proxy in
                ScrollView {
                    gallery(columns: columns, cell: cell)
                }
                .onScrollGeometryChange(for: Int.self) { value in
                    Int(max(0, value.contentOffset.y + value.contentInsets.top) / max(1, cell + spacing)) * columnsCount
                } action: { _, index in
                    if isLibrary && sections.isEmpty { scrollIndex = index }
                }
                .onScrollPhaseChange { _, phase in
                    isScrolling = phase != .idle
                    if phase == .idle { savePosition() }
                }
                .onScrollTargetVisibilityChange(idType: String.self, threshold: 0.01) { identifiers in
                    if !sections.isEmpty { sectionVisible = identifiers.first }
                }
                .onAppear {
                    guard
                        let positionKey,
                        let saved = UserDefaults.standard.string(forKey: positionKey)
                    else { return }

                    if sections.isEmpty {
                        guard
                            let index = photos.firstIndex(where: { $0.id == saved })
                        else { return }

                        scrollIndex = index
                    } else {
                        guard
                            sections.contains(where: { $0.id == saved })
                        else { return }

                        sectionVisible = saved
                    }
                    proxy.scrollTo(saved, anchor: .top)
                }
                .onDisappear { savePosition() }
                .onChange(of: phase) { if phase == .background { savePosition() } }
                .overlay(alignment: .top) {
                    if
                        isLibrary,
                        sections.isEmpty,
                        isScrolling,
                        photos.indices.contains(scrollIndex)
                    {
                        Text(photos[scrollIndex].dateTitle)
                            .font(.caption.bold()).padding(10).photoGlass(in: .capsule)
                            .allowsHitTesting(false)
                    }
                }
                .simultaneousGesture(MagnifyGesture().onEnded { value in
                    let scale = value.magnification
                    guard
                        scale > 1.12 || scale < 0.88
                    else { return }

                    let anchor = photos.indices.contains(scrollIndex) ? photos[scrollIndex].id : nil
                    withAnimation(isMotionReduced ? nil : .snappy) {
                        density = min(5, max(2, columnsCount + (scale < 1 ? 1 : -1)))
                    }
                    if
                        sections.isEmpty,
                        let anchor
                    {
                        proxy.scrollTo(anchor, anchor: .top)
                    }
                }, isEnabled: isLibrary && !isSelecting)
                .onChange(of: jumpTarget.wrappedValue) {
                    guard
                        let identifier = jumpTarget.wrappedValue
                    else { return }

                    jumpTarget.wrappedValue = nil
                    withAnimation(isMotionReduced ? nil : .snappy) {
                        proxy.scrollTo(identifier, anchor: .top)
                    }
                }
                .scrollIndicators(.hidden)
            }
        }
        .fullScreenCover(item: $survivor) { item in
            PhotoPreview(photo: item, isInspecting: true)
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
    private func gallery(columns: [GridItem], cell: CGFloat) -> some View {
        LazyVStack(alignment: .leading, spacing: 12) {
            ForEach(sections.isEmpty ? [MediaSection(id: "all", title: "", items: photos)] : sections) { section in
                if isLibrary && !section.title.isEmpty {
                    PeriodHeader(section: section)
                        .id(section.id)
                } else if !section.title.isEmpty {
                    Text(section.title)
                        .font(.headline)
                        .accessibilityAddTraits(.isHeader)
                }
                if isReview {
                    Button("Keep group") {
                        library.review(Set(section.items.map(\.id)), decision: .keep)
                    }
                    .font(.subheadline.bold())
                    .photoControlStyle()
                }
                grid(section.items, columns: columns, cell: cell)
            }
        }
        .scrollTargetLayout(isEnabled: positionKey != nil && !sections.isEmpty)
        .padding(.bottom, 12)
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
                .overlay(alignment: .topLeading) {
                    if isReview && library.catalog.idsImportant.contains(photo.id) {
                        Image(systemName: "exclamationmark.shield.fill")
                            .font(.caption.bold())
                            .foregroundStyle(.white)
                            .padding(6)
                            .background(.black.opacity(0.7), in: .circle)
                            .padding(6)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                }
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
                .overlay(alignment: .bottomTrailing) {
                    if
                        isReview,
                        let match = library.session.duplicateMatches?[photo.id],
                        !library.session.idsMarked.contains(match.survivorID),
                        let item = library.getItem(match.survivorID)
                    {
                        Button("Preview retained copy", systemImage: "square.on.square") { survivor = item }
                            .labelStyle(.iconOnly)
                            .photoControlStyle()
                            .buttonBorderShape(.circle)
                            .padding(5)
                    }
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
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.circle)
            .tint(.black.opacity(0.68))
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

    private func savePosition() {
        guard
            let positionKey
        else { return }

        if sections.isEmpty {
            if photos.indices.contains(scrollIndex) {
                UserDefaults.standard.set(photos[scrollIndex].id, forKey: positionKey)
            }
        } else if let sectionVisible {
            UserDefaults.standard.set(sectionVisible, forKey: positionKey)
        }
    }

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
        if isReview && library.catalog.idsImportant.contains(photo.id) {
            return "In trash · Check before deleting"
        }
        if library.session.idsMarked.contains(photo.id) {
            return "In trash"
        }

        return library.session.idsKept.contains(photo.id) ? "Kept" : "Not reviewed"
    }
}
