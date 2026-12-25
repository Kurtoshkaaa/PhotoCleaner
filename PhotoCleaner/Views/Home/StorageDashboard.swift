import SwiftUI

struct StorageDashboard: View {

    /*
     MARK: - Properties
     */

    @EnvironmentObject private var library: PhotosLibraryViewModel
    @EnvironmentObject private var navigation: RootViewModel
    @Environment(\.accessibilityReduceMotion) private var isMotionReduced
    @Environment(\.dynamicTypeSize) private var sizeText
    @State private var isVisible = false
    @Binding var isChoosingGoal: Bool

    /*
     MARK: - Body
     */

    var body: some View {
        if let storage = library.storage {
            VStack(alignment: .leading, spacing: 12) {
                let layout = sizeText.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12)) : AnyLayout(HStackLayout(spacing: 14))
                Button {
                    navigation.destination = "storage"
                } label: {
                    layout {
                        StorageRing(snapshot: storage, isCompact: true, split: library.catalog.photoFraction)
                        VStack(alignment: .leading, spacing: 5) {
                            HStack {
                                Text("iPhone storage").font(.headline)
                                Image(systemName: "chevron.right").font(.caption.bold())
                            }
                            Text("\(storage.free.fileSizeTitle) free of \(storage.total.fileSizeTitle)")
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(.white.opacity(0.86))
                                .contentTransition(.numericText())
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .multilineTextAlignment(.leading)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityHint("Storage insights")
                .accessibilityIdentifier("storage-insights")

                /*
                 */

                let photos = library.catalog.volumes[.photos]?.bytes ?? 0
                let videos = library.catalog.volumes[.videos]?.bytes ?? 0
                if photos + videos > 0 {
                    GeometryReader { geometry in
                        let part = Double(photos) / Double(photos + videos)
                        HStack(spacing: 0) {
                            Color.mint.frame(width: geometry.size.width * part)
                            Color.pink
                        }
                        .clipShape(.capsule)
                        .scaleEffect(x: isVisible ? 1 : 0, anchor: .leading)
                    }
                    .frame(height: 7)
                    .accessibilityHidden(true)
                }
                layout {
                    volume(.photos, tint: .mint)
                    volume(.videos, tint: .pink)
                }
                .accessibilityElement(children: .contain)
                Divider().overlay(.white.opacity(0.22))
                if library.ledger.hasGoal {
                    Button { isChoosingGoal = true } label: {
                        GoalMeter(ledger: library.ledger, selected: library.volumeMarked.bytes)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("space-goal")
                } else {
                    layout {
                        Button { isChoosingGoal = true } label: {
                            Label("Space goal", systemImage: "scope")
                                .frame(maxWidth: .infinity)
                        }
                        .accessibilityIdentifier("space-goal")
                        if !library.session.idsMarked.isEmpty {
                            Button(action: navigation.showReview) {
                                Label(library.volumeMarked.title, systemImage: "trash.fill")
                            }
                            .accessibilityLabel("Review trash")
                        }
                    }
                    .font(.subheadline.bold())
                    .photoControlStyle()
                }
            }
            .foregroundStyle(.white)
            .onAppear { isVisible = true }
            .animation(isMotionReduced ? nil : .easeOut(duration: 0.65), value: isVisible)
            .animation(isMotionReduced ? nil : .snappy, value: storage.free)
        }
    }

    @ViewBuilder
    private func volume(_ kind: CollectionKind, tint: Color) -> some View {
        let media = library.catalog.volumes[kind]
        HStack(spacing: 6) {
            Circle().fill(tint).frame(width: 8, height: 8)
            VStack(alignment: .leading, spacing: 2) {
                Text(kind == .photos ? "Photos" : "Videos").foregroundStyle(.white.opacity(0.8))
                Text(media?.title ?? Int64(0).fileSizeTitle).bold()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .font(.footnote)
        .accessibilityElement(children: .combine)
    }
}
