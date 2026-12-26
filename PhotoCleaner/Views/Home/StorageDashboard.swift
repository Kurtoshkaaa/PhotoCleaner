import SwiftUI

struct StorageDashboard: View {

    /*
     MARK: - Properties
     */

    @EnvironmentObject private var library: PhotosLibraryViewModel
    @EnvironmentObject private var navigation: RootViewModel
    @Environment(\.accessibilityReduceMotion) private var isMotionReduced
    @Environment(\.dynamicTypeSize) private var sizeText
    @Binding var isChoosingGoal: Bool

    /*
     MARK: - Body
     */

    var body: some View {
        if let storage = library.storage {
            VStack(alignment: .leading, spacing: 12) {
                let layout = sizeText.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12)) : AnyLayout(HStackLayout(spacing: 14))
                layout {
                    Button {
                        navigation.destination = "storage"
                    } label: {
                        layout {
                            StorageRing(snapshot: storage, isCompact: true, split: library.catalog.photoFraction)
                            VStack(alignment: .leading, spacing: 5) {
                                Text("iPhone storage").font(.headline)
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

                    if !library.ledger.hasGoal {
                        Button("Space goal", systemImage: "scope") { isChoosingGoal = true }
                            .labelStyle(.iconOnly)
                            .photoControlStyle()
                            .buttonBorderShape(.circle)
                            .controlSize(.large)
                            .accessibilityIdentifier("space-goal")
                    }
                }

                /*
                 */

                Divider().overlay(.white.opacity(0.22))
                if library.ledger.hasGoal {
                    Button { isChoosingGoal = true } label: {
                        GoalMeter(ledger: library.ledger, selected: library.volumeMarked.bytes)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("space-goal")
                }
            }
            .foregroundStyle(.white)
            .animation(isMotionReduced ? nil : .snappy, value: storage.free)
        }
    }
}
