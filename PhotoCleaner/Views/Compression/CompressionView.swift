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
                        idsBatch.removeAll()
                        isSelectingBatch.toggle()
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
            .sheet(isPresented: $isBatchPresented, onDismiss: {
                idsBatch.removeAll()
                isSelectingBatch = false
            }) {
                BatchCompressionView(items: library.photos.filter { idsBatch.contains($0.id) })
            }
            .navigationDestination(isPresented: $isEditing) {
                if let itemSelected {
                    CompressionEditor(item: itemSelected, finishAction: { dismiss() })
                }
            }
        }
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
        if item.isFavorite { return String(localized: "Favorite") }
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
        .accessibilityValue(protectionTitle ?? "")
    }
}
