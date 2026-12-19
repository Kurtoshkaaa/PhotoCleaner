import SwiftUI

struct CollectionView: View {

    /*
     MARK: - Properties
     */

    let kind: CollectionKind
    @EnvironmentObject private var library: PhotosLibraryViewModel
    @EnvironmentObject private var navigation: RootViewModel
    @Environment(\.dismiss) private var dismiss

    private var items: [PhotoItem] { library.catalog.collections[kind, default: []] }

    /*
     MARK: - Body
     */

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                if
                    kind.needsScan,
                    library.scan == nil
                {
                    ScanPrompt
                } else if items.isEmpty {
                    ContentUnavailableView("No matches", systemImage: kind.symbol, description: Text(explanation))
                } else if kind.isGrouped {
                    ComparisonView(groups: library.catalog.groups[kind, default: []], isExact: kind == .duplicates)
                } else {
                    Text(explanation).font(.footnote).foregroundStyle(.secondary)
                    Text("\(items.count) items · \(library.catalog.volumes[kind]?.title ?? "")").font(.headline)
                    PhotoGrid(photos: items, idsSelected: .constant([]))
                    if items.contains(where: { !library.isProtected($0) }) {
                        Button("Swipe collection", systemImage: "rectangle.stack.fill") {
                            library.startCollection(kind.rawValue, items: items)
                            navigation.showSwipe()
                            dismiss()
                        }
                        .buttonStyle(PhotoActionStyle())
                    }
                }
            }
            .multilineTextAlignment(.center)
            .padding()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { PhotoCleanerBackground() }
            .navigationTitle(kind.rawValue)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
        }
    }

    @ViewBuilder
    private var ScanPrompt: some View {
        Image(systemName: kind.symbol).font(.largeTitle)
        Text("Scan your library").font(.title.bold())
        Text("PhotoCleaner compares files on this device. Cloud-only originals are skipped. Keep the app open until the scan finishes.")
            .foregroundStyle(.secondary)
        if let progress = library.scanProgress {
            ProgressView(value: progress)
            Button("Cancel scan", action: library.stopScan).photoControlStyle()
        } else {
            Button("Scan on device", action: library.startScan)
                .buttonStyle(PhotoActionStyle())
        }
    }

    private var explanation: String {
        switch kind {
        case .large: "Videos of 50 MB or more, largest first. Scan to check unknown local sizes."
        case .older: "Photos taken more than a year ago."
        case .blurry: "Possible blur or low detail. Check each shot before deleting."
        case .memories: "Taken on this date in previous years."
        case .favorites where library.isProtectingFavorites: "Favorites are protected. You can change this in Settings."
        case .duplicates, .similar: "Scan again after adding more photos or downloading originals."
        default: "Only items you’ve allowed PhotoCleaner to access appear here."
        }
    }
}

private struct ComparisonView: View {

    /*
     MARK: - Properties
     */

    let groups: [MediaSection]
    let isExact: Bool
    @EnvironmentObject private var library: PhotosLibraryViewModel
    @EnvironmentObject private var navigation: RootViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var index = 0
    @State private var selected: String?
    @State private var preview: PhotoItem?

    /*
     MARK: - Body
     */

    var body: some View {
        if groups.indices.contains(index) {
            let group = groups[index]
            let best = group.items.first(where: { $0.isFavorite }) ?? group.items[0]
            let choice = group.items.first(where: { $0.id == selected }) ?? best
            let remaining = group.items.filter {
                $0.id != choice.id && !library.isProtected($0) && !library.session.idsKept.contains($0.id)
            }

            HStack {
                Button("Previous", systemImage: "chevron.left") { changeGroup(-1) }.disabled(index == 0)
                Spacer()
                Text("Group \(index + 1) of \(groups.count)").font(.headline)
                Spacer()
                Button("Next", systemImage: "chevron.right") { changeGroup(1) }.disabled(index + 1 == groups.count)
            }
            .labelStyle(.iconOnly)
            .photoControlStyle()

            Button { preview = choice } label: {
                PhotoImage(photo: choice, style: .card)
                    .clipShape(.rect(cornerRadius: 24))
                    .overlay(alignment: .topLeading) {
                        Label(choice.id == best.id ? "Recommended" : "Selected", systemImage: "sparkles")
                            .font(.caption.bold())
                            .padding(12)
                            .photoGlass(in: .capsule)
                            .padding()
                    }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Preview selection")
            .fullScreenCover(item: $preview) { PhotoPreview(photo: $0, isInspecting: true) }

            Text(isExact ? "Matching file contents. Choose one to keep." : "Suggested by image quality. Tap a thumbnail to choose.")
                .font(.footnote)
                .foregroundStyle(.secondary)
            ScrollView(.horizontal) {
                LazyHStack {
                    ForEach(group.items) { photo in
                        Button { selected = photo.id } label: {
                            PhotoImage(photo: photo, style: .thumbnail)
                                .frame(width: 72, height: 80)
                                .clipShape(.rect(cornerRadius: 12))
                                .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(.white, lineWidth: photo.id == choice.id ? 3 : 0) }
                                .overlay(alignment: .bottomTrailing) {
                                    if library.isProtected(photo) || library.session.idsKept.contains(photo.id) {
                                        Image(systemName: "lock.fill").padding(5).background(.black.opacity(0.6), in: .circle)
                                    }
                                }
                        }
                        .accessibilityLabel("Select \(photo.dateTitle), \(photo.detailTitle)")
                        .accessibilityAddTraits(choice.id == photo.id ? .isSelected : [])
                    }
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .scrollIndicators(.hidden)
            Text("\(remaining.count) for review · \(MediaVolume(remaining).title)").font(.subheadline)
            Button("Keep choice & review rest") {
                library.review([choice.id], decision: .keep)
                library.review(Set(remaining.map(\.id)), decision: .trash)
                if index + 1 < groups.count {
                    changeGroup(1)
                } else {
                    navigation.showReview()
                    dismiss()
                }
            }
            .buttonStyle(PhotoActionStyle())
            .disabled(remaining.isEmpty)
        }
    }

    /*
     MARK: - Actions
     */

    private func changeGroup(_ direction: Int) {
        selected = nil
        index += direction
    }
}
