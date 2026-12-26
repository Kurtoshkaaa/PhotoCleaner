import SwiftUI

struct HomeTools: View {

    /*
     MARK: - Properties
     */

    @Binding var tool: HomeTool?
    let catalogAction: () -> Void
    @AppStorage(HomeTool.pinsKey) private var pins = ""
    @AppStorage(CleanupFocus.key) private var focus: CleanupFocus = .space
    @Environment(\.dynamicTypeSize) private var sizeText
    @Environment(\.cleanerTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var isMotionReduced

    /*
     MARK: - Body
     */

    var body: some View {
        let routes = HomeTool.getPins(pins, focus: focus)
        VStack(alignment: .leading, spacing: 10) {
            let header = sizeText >= .xxLarge
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
                : AnyLayout(HStackLayout())
            header {
                Text("Quick actions")
                    .font(.system(.headline, design: .rounded, weight: .bold))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityAddTraits(.isHeader)
                Button("All tools", systemImage: "square.grid.2x2.fill", action: catalogAction)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(theme.light)
                    .padding(.vertical, 13)
                    .accessibilityIdentifier("home-tools")
            }

            /*
             */

            ViewThatFits(in: .horizontal) {
                if sizeText <= .large {
                    row(routes)
                        .frame(minWidth: CGFloat(routes.count) * 81)
                }
                let count = sizeText.isAccessibilitySize ? 1 : min(2, routes.count)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: count), spacing: 16) {
                    ForEach(routes) { tile($0, isCompact: false) }
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 16)
            .photoGlass(in: .rect(cornerRadius: 25))
            .animation(isMotionReduced ? nil : .snappy, value: routes)
        }
    }

    @ViewBuilder
    private func row(_ routes: [HomeTool]) -> some View {
        HStack(alignment: .top, spacing: 4) {
            ForEach(routes) { tile($0, isCompact: routes.count >= 3) }
        }
    }

    @ViewBuilder
    private func tile(_ route: HomeTool, isCompact: Bool) -> some View {
        Button { tool = route } label: {
            let layout = isCompact ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
            layout {
                ToolIcon(tool: route)
                Text(route.title)
                    .font(.system(isCompact ? .caption : .footnote, design: .rounded, weight: .semibold))
                    .multilineTextAlignment(isCompact ? .center : .leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: isCompact ? .center : .leading)
            .padding(.vertical, 1)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("home-\(route.rawValue)")
    }
}

struct ToolIcon: View {

    /*
     MARK: - Properties
     */

    let tool: HomeTool

    /*
     MARK: - Body
     */

    var body: some View {
        Image(systemName: tool.symbol)
            .font(.headline)
            .foregroundStyle(.white)
            .frame(width: 42, height: 42)
            .background(tool.color.mix(with: .black, by: 0.15).gradient, in: .rect(cornerRadius: 15))
            .overlay { RoundedRectangle(cornerRadius: 15).strokeBorder(.white.opacity(0.2)) }
            .accessibilityHidden(true)
    }
}

struct HomePreviews: View {

    /*
     MARK: - Properties
     */

    let items: [PhotoItem]

    /*
     MARK: - Body
     */

    var body: some View {
        ZStack {
            ForEach(Array(items.prefix(3).enumerated().reversed()), id: \.element.id) { index, photo in
                PhotoImage(photo: photo, style: .thumbnail)
                    .frame(width: 50, height: 60)
                    .clipShape(.rect(cornerRadius: 13))
                    .overlay { RoundedRectangle(cornerRadius: 13).strokeBorder(.white.opacity(0.65)) }
                    .rotationEffect(.degrees(Double(index) * 9 - 7))
                    .offset(x: CGFloat(index) * 9)
            }
        }
        .frame(width: 70, height: 66, alignment: .leading)
        .accessibilityHidden(true)
    }
}
