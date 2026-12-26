import Photos
import SwiftUI

struct ReverseSwipeView: View {

    /*
     MARK: - Properties
     */

    var scope: Set<String>?
    @EnvironmentObject private var library: PhotosLibraryViewModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.cleanerTheme) private var theme
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.accessibilityReduceMotion) private var isMotionReduced
    @AppStorage("swipeHaptic") private var haptic = SwipeHaptic.medium
    @State private var section: MediaSection?
    @State private var revision = UUID()
    @State private var items: [PhotoItem]?
    @State private var group = 0
    @State private var idsKept = Set<String>()
    @State private var isChecking = false
    @State private var isSaving = false
    @State private var hasChanged = false
    @State private var preview: PhotoItem?
    @State private var revisionSaved: Int?

    private var groupCount: Int { max(1, ((items?.count ?? 0) + 49) / 50) }
    private var current: [PhotoItem] {
        guard
            let items
        else { return [] }

        let position = min(max(0, group), groupCount - 1)
        let start = position * items.count / groupCount
        let end = (position + 1) * items.count / groupCount
        return Array(items[start..<end])
    }
    private var remaining: [PhotoItem] { current.filter { !idsKept.contains($0.id) } }

    /*
     MARK: - Body
     */

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    if revisionSaved != nil {
                        Result
                    } else if let items {
                        if
                            scope == nil,
                            !isChecking
                        {
                            Source
                        }
                        if items.count < 2 {
                            EmptyState
                        } else {
                            GridContent
                        }
                    } else {
                        LibrarySkeleton()
                    }
                }
                .padding(18)
            }
            .id("\(revision)-\(group)-\(isChecking)-\(revisionSaved != nil)")
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
            .disabled(isSaving)
            .safeAreaInset(edge: .bottom) {
                if
                    current.count > 1,
                    revisionSaved == nil
                {
                    Controls
                }
            }
            .background { PhotoCleanerBackground() }
            .navigationTitle("Keep the best")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if
                    isChecking,
                    revisionSaved == nil
                {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Edit") { isChecking = false }
                            .disabled(isSaving)
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }.disabled(isSaving)
                }
            }
        }
        .interactiveDismissDisabled(isSaving)
        .task(id: revision) {
            let candidates = section?.items ?? library.catalog.collections[.photos, default: []]
            let result = await Self.getPhotos(candidates, catalog: library.catalog, session: library.session, scope: scope)
            if !Task.isCancelled { items = result }
        }
        .task(id: isSaving) {
            if isSaving { await apply() }
        }
        .fullScreenCover(item: $preview) { PhotoPreview(photo: $0, isInspecting: true) }
        .alert("Photos changed", isPresented: $hasChanged) {
            Button("OK") { reload() }
        } message: {
            Text("Check your selection again before adding these photos to Review.")
        }
        .sensoryFeedback(trigger: idsKept.count) { _, _ in haptic.impact }
    }

    @ViewBuilder
    private var Source: some View {
        Menu {
            Button("All photos", systemImage: "photo.stack") { select(nil) }
            if !library.catalog.months.isEmpty {
                Menu("Months", systemImage: "calendar") {
                    ForEach(library.catalog.months) { month in
                        Button(month.title) { select(month) }
                    }
                }
            }
            if !library.catalog.albums.isEmpty {
                Menu("Albums", systemImage: "rectangle.stack") {
                    ForEach(library.catalog.albums) { album in
                        Button(album.title) { select(album) }
                    }
                }
            }
            if
                let sets = library.catalog.groups[.similar],
                !sets.isEmpty
            {
                Menu("Similar photos", systemImage: "square.stack.3d.up") {
                    ForEach(sets.prefix(40)) { set in
                        Button("\(set.title) · \(set.items.count)") { select(set) }
                    }
                }
            }
        } label: {
            HStack {
                Label(section?.title ?? String(localized: "All photos"), systemImage: "photo.stack")
                Spacer()
                Image(systemName: "chevron.up.chevron.down").font(.caption.bold())
            }
            .font(.headline)
            .foregroundStyle(.primary)
            .padding(14)
            .photoGlass(in: .rect(cornerRadius: 18), isInteractive: true)
        }
        .accessibilityIdentifier("best-source")
        .disabled(!idsKept.isEmpty)
    }

    @ViewBuilder
    private var EmptyState: some View {
        ContentUnavailableView {
            Label("Keep the best", systemImage: "photo.stack")
        } description: {
            Text("Choose at least two unreviewed photos. Favorites, protected and postponed items are skipped.")
        }
    }

    @ViewBuilder
    private var GridContent: some View {
        if
            groupCount > 1,
            !isChecking
        {
            HStack {
                Button("Previous group", systemImage: "chevron.left") { group -= 1 }
                    .disabled(group == 0)
                Spacer()
                Text("\(group + 1) / \(groupCount)").monospacedDigit().font(.headline)
                Spacer()
                Button("Next group", systemImage: "chevron.right") { group += 1 }
                    .disabled(group + 1 == groupCount)
            }
            .labelStyle(.iconOnly)
            .photoControlStyle()
            .buttonBorderShape(.circle)
            .controlSize(.large)
            .disabled(!idsKept.isEmpty)
        }

        VStack(spacing: 7) {
            Text(isChecking ? "Check the rest" : "Tap your keepers")
                .font(.system(.title2, design: .rounded, weight: .heavy))
            Text(isChecking
                 ? "Tap any photo to keep it too. The others go to Review only after you confirm."
                 : "Favorites, protected and postponed photos stay out of this set.")
                .foregroundStyle(.secondary).font(.subheadline)
        }
        .multilineTextAlignment(.center)

        let photos = isChecking ? remaining : current
        if photos.isEmpty {
            Label("Keep all", systemImage: "checkmark.circle.fill")
                .font(.headline).foregroundStyle(theme.light)
        } else {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: textSize.isAccessibilitySize ? 140 : 100), spacing: 6)], spacing: 6) {
                ForEach(photos) { item in cell(item) }
            }
        }
    }

    @ViewBuilder
    private func cell(_ item: PhotoItem) -> some View {
        let isKept = idsKept.contains(item.id)
        let shape = RoundedRectangle(cornerRadius: 18)
        Button {
            if isKept { idsKept.remove(item.id) } else { idsKept.insert(item.id) }
        } label: {
            Color.clear.aspectRatio(0.84, contentMode: .fit)
                .overlay { PhotoImage(photo: item, style: .thumbnail) }
                .clipShape(shape)
                .overlay { shape.strokeBorder(isKept ? theme.light : .white.opacity(0.2), lineWidth: isKept ? 3 : 1) }
                .overlay(alignment: .topLeading) {
                    Image(systemName: isKept ? "checkmark.circle.fill" : "circle")
                        .font(.title2.bold()).foregroundStyle(.white, theme.color)
                        .background(.black.opacity(0.45), in: .circle)
                        .padding(9)
                }
                .scaleEffect(isKept && !isMotionReduced ? 0.95 : 1)
                .animation(isMotionReduced ? nil : .snappy(duration: 0.22), value: isKept)
                .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Keep photo from \(item.dateTitle)")
        .accessibilityAddTraits(isKept ? .isSelected : [])
        .overlay(alignment: .bottomTrailing) {
            Button("View full photo", systemImage: "arrow.up.left.and.arrow.down.right") { preview = item }
                .labelStyle(.iconOnly).photoControlStyle().buttonBorderShape(.circle)
                .controlSize(.large).padding(6)
        }
    }

    @ViewBuilder
    private var Controls: some View {
        let count = remaining.count
        VStack(spacing: 10) {
            Text("\(idsKept.count) selected · \(count) remaining")
                .font(.subheadline.bold()).monospacedDigit()
                .multilineTextAlignment(.center)
                .contentTransition(.numericText())

            if isSaving {
                ProgressView().padding()
            } else if !isChecking {
                Button("Check the rest", systemImage: "arrow.right") { isChecking = true }
                    .buttonStyle(PhotoActionStyle()).disabled(idsKept.isEmpty)
                    .accessibilityIdentifier("best-check")
            } else {
                Button(count == 0 ? "Keep all" : "Keep selected & review rest") { isSaving = true }
                    .buttonStyle(PhotoActionStyle())
                    .accessibilityIdentifier("best-confirm")
                if count > 0 {
                    Text("Nothing is deleted from Photos.").foregroundStyle(.secondary).font(.footnote)
                }
            }
        }
        .padding(14)
        .photoGlass(in: .rect(cornerRadius: 28))
        .padding(.horizontal, 12)
        .padding(.bottom, 6)
    }

    @ViewBuilder
    private var Result: some View {
        SessionFinish(
            title: "Group reviewed", subtitle: String(localized: "Keep the best"),
            symbol: "heart.fill", countKept: idsKept.count, countMarked: remaining.count,
            total: current.count, highlights: Array(current.filter { idsKept.contains($0.id) }.prefix(5))
        )

        if (items?.count ?? 0) - current.count > 1 {
            Button("Next group", systemImage: "arrow.right", action: reload)
                .buttonStyle(PhotoActionStyle())
        } else if scope == nil {
            Button("Change collection", systemImage: "photo.stack") { select(nil) }
                .buttonStyle(PhotoActionStyle())
        }
        if
            revisionSaved == library.sessionRevision,
            library.session.lastSwipe == current.first?.id
        {
            Button("Undo group", systemImage: "arrow.uturn.backward") {
                library.undo()
                isChecking = false
                revisionSaved = nil
            }
            .photoControlStyle().controlSize(.large)
            .disabled(library.isFavoriting || library.isDeleting)
        }
    }

    /*
     MARK: - Actions
     */

    private func select(_ source: MediaSection?) {
        section = source
        reload()
    }

    private func reload() {
        items = nil
        revisionSaved = nil
        isChecking = false
        idsKept.removeAll()
        group = 0
        revision = UUID()
    }

    private func apply() async {
        defer { isSaving = false }
        let set = current
        let identifiers = Set(set.map(\.id))
        let isCurrent = await MediaSection.arePhotosCurrent(set, shouldProtectFavorites: true)
        if Task.isCancelled { return }
        guard
            isCurrent,
            !library.isLoading,
            let first = set.first,
            set.allSatisfy({ !library.isProtected($0) && !library.catalog.idsImportant.contains($0.id) }),
            library.finishSelection(identifiers, keeping: idsKept, anchor: first.id)
        else {
            hasChanged = true
            library.refresh()
            return
        }

        revisionSaved = library.sessionRevision
    }

    @concurrent
    private static func getPhotos(
        _ items: [PhotoItem], catalog: MediaCatalog, session: SwipeSession, scope: Set<String>?
    ) async -> [PhotoItem] {
        items.compactMap { item in
            guard
                !Task.isCancelled,
                scope?.contains(item.id) ?? true,
                let current = catalog.byID[item.id],
                !current.isVideo,
                !current.isFavorite,
                !catalog.idsImportant.contains(item.id),
                !catalog.idsProtected.contains(item.id),
                session.later[item.id] == nil,
                !session.isReviewed(item.id)
            else { return nil }

            return current
        }
    }
}
