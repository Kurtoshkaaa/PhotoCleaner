import SwiftUI

struct SolidDock: View {

    /*
     MARK: - Properties
     */

    @EnvironmentObject private var navigation: RootViewModel
    @EnvironmentObject private var library: PhotosLibraryViewModel
    @Environment(\.cleanerTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var isMotionReduced
    @Namespace private var selection

    /*
     MARK: - Body
     */

    var body: some View {
        HStack(spacing: 4) {
            tab(.home, "Home", "house.fill")
            tab(.library, "Library", "square.grid.2x2.fill")
            tab(.swipe, "Swipe", "rectangle.stack.fill")
            tab(.search, "Search", "magnifyingglass")
            tab(.review, "Review", library.session.idsMarked.isEmpty ? "trash" : "trash.fill")
                .overlay(alignment: .topTrailing) {
                    let count = library.session.idsMarked.count
                    if count > 0 {
                        Text(count > 99 ? "99+" : String(count))
                            .font(.caption2.bold()).foregroundStyle(.white).padding(4)
                            .background(.red, in: .capsule)
                            .contentTransition(.numericText())
                            .allowsHitTesting(false)
                    }
                }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .padding(6)
        .background(.background, in: .capsule)
        .shadow(color: .black.opacity(0.16), radius: 12)
        .animation(isMotionReduced ? nil : .snappy, value: navigation.sectionSelected)
    }

    @ViewBuilder
    private func tab(_ section: RootViewModel.Section, _ title: LocalizedStringKey, _ symbol: String) -> some View {
        let isSelected = section == navigation.sectionSelected
        Button { navigation.sectionSelected = section } label: {
            Image(systemName: symbol)
                .font(section == .swipe ? .title2.bold() : .body.bold())
                .symbolEffect(.bounce, options: .nonRepeating, value: !isMotionReduced && isSelected)
                .rotationEffect(.degrees(section == .swipe && isSelected && !isMotionReduced ? -10 : 0))
                .foregroundStyle(isSelected ? .white : theme.light)
                .frame(maxWidth: .infinity, minHeight: 46)
                .background {
                    if isSelected {
                        Capsule().fill(theme.color.gradient).matchedGeometryEffect(id: "tab", in: selection)
                    }
                }
                .contentShape(.capsule)
        }
        .accessibilityLabel(title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
