import Photos
import SwiftUI

struct CompressionView: View {

    /*
     MARK: - Properties
     */

    @EnvironmentObject private var library: PhotosLibraryViewModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.cleanerTheme) private var theme
    @Environment(\.dynamicTypeSize) private var sizeText

    @State private var kind = CollectionKind.photos
    @State private var itemSelected: PhotoItem?
    @State private var isEditing = false
    @State private var isSelectingBatch = false
    @State private var idsBatch = Set<String>()
    @State private var isBatchPresented = false
    @State private var batchRecipe = CompressionRecipe()
    @State private var drafts: [CompressionDraft] = []
    @State private var draftPending: CompressionDraft?
    @State private var isStale = false

    private var items: [PhotoItem] {
        let collection = library.catalog.collections[kind, default: []]
        let marked = library.session.idsMarked
        return marked.isEmpty ? collection : collection.filter { !marked.contains($0.id) }
    }

    /*
     MARK: - Body
     */

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    Introduction
                    if !isSelectingBatch {
                        ForEach(drafts, id: \.kind) { draft in
                            resumeCard(draft)
                        }
                    }

                    /*
                     */

                    Picker("Media", selection: $kind) {
                        Text("Photos").tag(CollectionKind.photos)
                        Text("Videos").tag(CollectionKind.videos)
                    }
                    .pickerStyle(.segmented)

                    /*
                     */

                    let available = items
                    if available.isEmpty {
                        ContentUnavailableView(
                            kind == .photos ? String(localized: "No photos") : String(localized: "No videos"),
                            systemImage: kind == .photos ? "photo" : "video"
                        )
                    } else {
                        let columns = Array(repeating: GridItem(.flexible(), spacing: 7), count: sizeText.isAccessibilitySize ? 2 : 3)
                        LazyVGrid(columns: columns, spacing: 7) {
                            ForEach(available) { item in
                                CompressionThumbnail(item: item) {
                                    guard
                                        !library.session.idsMarked.contains(item.id)
                                    else { return }

                                    if isSelectingBatch {
                                        if !idsBatch.insert(item.id).inserted { idsBatch.remove(item.id) }
                                    } else {
                                        itemSelected = item
                                        isEditing = true
                                    }
                                }
                                .overlay(alignment: .topTrailing) {
                                    if idsBatch.contains(item.id) {
                                        Image(systemName: "checkmark.circle.fill")
                                            .font(.title2)
                                            .foregroundStyle(.white, Color.indigo)
                                            .padding(6)
                                            .allowsHitTesting(false)
                                    }
                                }
                                .accessibilityAddTraits(idsBatch.contains(item.id) ? .isSelected : [])
                            }
                        }
                    }
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 12)
            }
            .scrollIndicators(.hidden)
            .background { PhotoCleanerBackground() }
            .navigationTitle("Compress")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close", systemImage: "xmark") { dismiss() }
                }
            }
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button(isSelectingBatch ? "Cancel" : "Batch") {
                        if isSelectingBatch { CompressionDraft.discard(.batch) }
                        idsBatch.removeAll()
                        batchRecipe = CompressionRecipe()
                        isSelectingBatch.toggle()
                        loadDrafts()
                    }
                    .accessibilityIdentifier("compression-batch")
                }
            }
            .safeAreaInset(edge: .bottom) {
                if isSelectingBatch {
                    Button("Review batch · \(idsBatch.count)", systemImage: "arrow.right") {
                        isBatchPresented = true
                    }
                    .buttonStyle(PhotoActionStyle())
                    .disabled(idsBatch.isEmpty)
                    .padding()
                }
            }
            .onAppear(perform: loadDrafts)
            .onChange(of: idsBatch) {
                guard
                    isSelectingBatch,
                    !isBatchPresented
                else { return }

                CompressionDraft.save(.batch, items: idsBatch.compactMap(library.getItem), recipe: batchRecipe)
            }
            .disabled(draftPending != nil)
            .task(id: draftPending) {
                guard
                    let draftPending
                else { return }

                let valid = await draftPending.validate(library.catalog.byID, excluding: library.session.idsMarked)
                guard
                    !Task.isCancelled
                else { return }

                restore(draftPending, using: valid)
            }
            .alert("Some files changed or are unavailable. Only unchanged files can be restored.", isPresented: $isStale) {
                Button("OK", role: .cancel) {}
            }
            .sheet(isPresented: $isBatchPresented, onDismiss: {
                idsBatch.removeAll()
                isSelectingBatch = false
                loadDrafts()
            }) {
                BatchCompressionView(items: library.photos.filter { idsBatch.contains($0.id) }, recipe: batchRecipe)
            }
            .navigationDestination(isPresented: $isEditing) {
                if let itemSelected {
                    CompressionEditor(item: itemSelected, finishAction: { dismiss() })
                }
            }
        }
    }

    @ViewBuilder
    private func resumeCard(_ draft: CompressionDraft) -> some View {
        HStack(spacing: 14) {
            Button {
                draftPending = draft
            } label: {
                VStack(alignment: .leading, spacing: 4) {
                    Label(draft.kind == .batch ? "Resume batch" : "Resume compression", systemImage: "clock.arrow.circlepath")
                        .font(.headline)
                    Text("\(draft.recipe.preset.title) · \(draft.records.count)")
                        .font(.caption).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            Button("Discard draft", systemImage: "xmark") {
                CompressionDraft.discard(draft.kind)
                loadDrafts()
            }
            .labelStyle(.iconOnly)
            .controlSize(.large)
            .photoControlStyle()
        }
        .padding(16)
        .photoGlass(in: .rect(cornerRadius: 22))
    }

    @ViewBuilder
    private var Introduction: some View {
        VStack(alignment: .leading, spacing: 9) {
            Label("Make a smaller copy", systemImage: "arrow.down.right.and.arrow.up.left")
                .font(.system(.title3, design: .rounded, weight: .bold))
            Text("Choose a file on this device. Compare both versions before saving. Live Photos and favorites stay protected.")
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.82))
        }
        .padding(18)
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            .linearGradient(colors: [theme.color, PhotoCleanerStyle.surface], startPoint: .topLeading, endPoint: .bottomTrailing),
            in: .rect(cornerRadius: 24)
        )
    }

    /*
     MARK: - Actions
     */

    private func loadDrafts() {
        drafts = CompressionDraft.Kind.allCases.compactMap(CompressionDraft.load)
    }

    private func restore(_ draft: CompressionDraft, using valid: [PhotoItem]) {
        draftPending = nil
        let current = valid.filter { item in
            guard
                let latest = library.getItem(item.id),
                latest.asset.modificationDate == item.asset.modificationDate
            else { return false }

            return !library.session.idsMarked.contains(item.id)
        }
        guard
            let first = current.first
        else {
            isStale = true
            CompressionDraft.discard(draft.kind)
            loadDrafts()
            return
        }

        kind = first.isVideo ? .videos : .photos
        if draft.kind == .batch {
            isStale = current.count != draft.records.count
            batchRecipe = draft.recipe
            idsBatch = Set(current.map(\.id))
            isSelectingBatch = true
        } else {
            itemSelected = first
            isEditing = true
        }
    }
}

private struct CompressionThumbnail: View {

    /*
     MARK: - Properties
     */

    let item: PhotoItem
    let selectAction: () -> Void

    @State private var canCompress: Bool?

    private var protectionTitle: String? {
        if item.isLive { return String(localized: "Live") }
        return canCompress == false ? String(localized: "Protected") : nil
    }

    /*
     MARK: - Body
     */

    var body: some View {
        Button(action: selectAction) {
            Color.clear
                .aspectRatio(1, contentMode: .fit)
                .overlay { PhotoImage(photo: item, style: .thumbnail) }
                .overlay(alignment: .bottomLeading) {
                    if let protectionTitle {
                        HStack(spacing: 3) {
                            Image(systemName: "lock.fill")
                            Text(protectionTitle)
                                .lineLimit(1)
                                .minimumScaleFactor(0.65)
                        }
                        .font(.caption.bold())
                        .padding(6)
                        .background(.black.opacity(0.72), in: .capsule)
                        .padding(6)
                    } else if item.isFavorite {
                        Image(systemName: "heart.fill")
                            .padding(8)
                            .background(.black.opacity(0.65), in: .circle)
                            .padding(6)
                            .accessibilityLabel("Favorite")
                    } else if let title = item.bytes?.fileSizeTitle ?? (item.isVideo ? item.durationTitle : nil) {
                        Text(title)
                            .font(.caption.bold())
                            .lineLimit(1)
                            .minimumScaleFactor(0.65)
                            .padding(6)
                            .background(.black.opacity(0.64), in: .capsule)
                            .padding(6)
                    }
                }
                .clipShape(.rect(cornerRadius: 16))
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(canCompress != true || protectionTitle != nil)
        .task(id: item.asset.modificationDate) {
            canCompress = nil
            let allowed = await CompressionLibrary.canCompress(item)
            if !Task.isCancelled { canCompress = allowed }
        }
        .accessibilityLabel(item.isVideo
                             ? String(localized: "Video from \(item.dateTitle), \(item.detailTitle)")
                             : String(localized: "Photo from \(item.dateTitle), \(item.detailTitle)"))
        .accessibilityValue(protectionTitle ?? (item.isFavorite ? String(localized: "Favorite") : ""))
    }
}
