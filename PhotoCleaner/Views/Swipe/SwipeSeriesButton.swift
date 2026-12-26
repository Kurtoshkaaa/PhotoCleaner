import SwiftUI

struct SwipeSeriesButton: View {

    /*
     MARK: - Properties
     */

    let item: PhotoItem
    let startAction: (MediaSection) -> Void
    @EnvironmentObject private var library: PhotosLibraryViewModel
    @Environment(\.cleanerTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var isMotionReduced
    @Environment(\.dynamicTypeSize) private var sizeText

    private var series: MediaSection? {
        guard
            let position = library.catalog.positionsSimilar[item.id],
            let groups = library.catalog.groups[.similar],
            groups.indices.contains(position)
        else { return nil }

        return groups[position].getBattleGroup(catalog: library.catalog, session: library.session,
                                               shouldProtectFavorites: library.isProtectingFavorites, startingWith: item.id)
    }

    /*
     MARK: - Body
     */

    var body: some View {
        if let series {
            let count = series.items.count - 1
            Button { startAction(series) } label: {
                HStack(spacing: 8) {
                    if !sizeText.isAccessibilitySize {
                        HStack(spacing: -10) {
                            ForEach(series.items.dropFirst().prefix(2)) { photo in
                                PhotoImage(photo: photo, style: .thumbnail)
                                    .frame(width: 27, height: 32)
                                    .clipShape(.rect(cornerRadius: 8))
                                    .overlay {
                                        RoundedRectangle(cornerRadius: 8)
                                            .strokeBorder(.white.opacity(0.72), lineWidth: 1)
                                    }
                            }
                        }
                    }
                    ViewThatFits(in: .horizontal) {
                        Text("Pick the best · +\(count)")
                            .fixedSize()
                        Text(verbatim: "+\(count)")
                    }
                    .font(.footnote.bold())
                    .monospacedDigit()
                    Image(systemName: "chevron.right").font(.caption.bold())
                }
                .padding(.leading, sizeText.isAccessibilitySize ? 14 : 8)
                .padding(.trailing, 14)
                .padding(.vertical, sizeText.isAccessibilitySize ? 10 : 7)
                .foregroundStyle(.white)
                .photoGlass(in: .capsule, tint: theme.color, isInteractive: true)
                .overlay { Capsule().strokeBorder(.white.opacity(0.4), lineWidth: 1) }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Choose the best of \(series.items.count) similar photos")
            .accessibilityIdentifier("swipe-battle")
            .transition(isMotionReduced ? .opacity : .opacity.combined(with: .scale(scale: 0.92, anchor: .topLeading)))
        }
    }
}
