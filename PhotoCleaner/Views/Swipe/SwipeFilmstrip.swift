import SwiftUI

struct SwipeFilmstrip: View {

    /*
     MARK: - Properties
     */

    @Binding var decision: PhotoItem?
    let previewAction: (PhotoItem) -> Void
    @EnvironmentObject private var library: PhotosLibraryViewModel
    @Environment(\.cleanerTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var isMotionReduced
    @State private var countVisible = 36

    /*
     MARK: - Body
     */

    var body: some View {
        let session = library.session
        let previous = session.getRecentDecisions(limit: countVisible)
        let next = session.idsUpcoming
        let current = next.first
        GeometryReader { viewport in
            ScrollViewReader { reader in
                ScrollView(.horizontal) {
                    LazyHStack(spacing: 6) {
                        if previous.count < session.countReviewed {
                            Button("Earlier decisions", systemImage: "chevron.backward.2") {
                                countVisible += 36
                                if let first = previous.first {
                                    reader.scrollTo(first, anchor: .center)
                                }
                            }
                            .labelStyle(.iconOnly)
                            .frame(width: 44, height: 44)
                            .photoGlass(in: .circle, isInteractive: true)
                        }

                        ForEach(previous + next, id: \.self) { identifier in
                            if let item = library.getItem(identifier) {
                                cell(item, isCurrent: identifier == current)
                            }
                        }
                    }
                }
                .contentMargins(.horizontal, max(0, (viewport.size.width - 44) / 2), for: .scrollContent)
                .scrollIndicators(.hidden)
                .onChange(of: current, initial: true) { oldValue, value in
                    guard
                        let value
                    else { return }

                    countVisible = 36
                    withAnimation(isMotionReduced || oldValue == value ? nil : .snappy(duration: 0.25)) {
                        reader.scrollTo(value, anchor: .center)
                    }
                }
            }
        }
        .frame(height: 54)
        .accessibilityIdentifier("swipe-filmstrip")
    }

    @ViewBuilder
    private func cell(_ item: PhotoItem, isCurrent: Bool) -> some View {
        let isReviewed = library.session.isReviewed(item.id)
        let isKept = library.session.idsKept.contains(item.id)
        let shape = RoundedRectangle(cornerRadius: 12)
        Button {
            if isReviewed {
                decision = item
            } else {
                previewAction(item)
            }
        } label: {
            PhotoImage(photo: item, style: .thumbnail)
                .frame(width: 44, height: 50)
                .clipShape(shape)
                .overlay {
                    if isCurrent {
                        shape.strokeBorder(theme.light, lineWidth: 3)
                            .shadow(color: theme.color, radius: 4)
                    }
                }
                .overlay(alignment: .bottomTrailing) {
                    if isReviewed {
                        Image(systemName: isKept ? "checkmark.circle.fill" : "trash.circle.fill")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundStyle(.white, isKept ? Color.teal : Color.pink)
                    }
                }
                .scaleEffect(isCurrent ? 1 : 0.87)
                .opacity(isCurrent || isReviewed ? 1 : 0.58)
                .animation(isMotionReduced ? nil : .snappy(duration: 0.22), value: isCurrent)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isCurrent ? "Current photo" : isReviewed ? (isKept ? "Kept" : "In trash") : "Upcoming photo")
        .accessibilityValue(item.dateTitle)
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
    }
}
