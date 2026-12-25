import SwiftUI

enum HomeTool: String, Identifiable {
    case modes, compress, battle, rules, events, videos, new, storage
    var id: String { rawValue }
}

struct HomeTools: View {

    /*
     MARK: - Properties
     */

    @Binding var tool: HomeTool?
    @Environment(\.dynamicTypeSize) private var sizeText
    @Environment(\.cleanerTheme) private var theme

    /*
     MARK: - Body
     */

    var body: some View {
        let columns = sizeText.isAccessibilitySize ? 1 : sizeText >= .xxLarge ? 2 : 3
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 9), count: columns), spacing: 9) {
            tile(.battle, title: "Photo Battles", symbol: "rectangle.split.2x1.fill", tint: .pink)
            tile(.rules, title: "Smart Rules", symbol: "slider.horizontal.3", tint: .indigo)
            tile(.modes, title: "Modes", symbol: "square.grid.2x2.fill", tint: theme.light)
            tile(.compress, title: "Compress", symbol: "arrow.down.right.and.arrow.up.left", tint: .teal)
            tile(.videos, title: "Compare videos", symbol: "film.stack.fill", tint: .blue)
            tile(.events, title: "Events", symbol: "calendar.badge.clock", tint: .orange)
        }
    }

    @ViewBuilder
    private func tile(_ route: HomeTool, title: LocalizedStringKey, symbol: String, tint: Color) -> some View {
        Button { tool = route } label: {
            let layout = sizeText.isAccessibilitySize ? AnyLayout(HStackLayout()) : AnyLayout(VStackLayout(spacing: 8))
            layout {
                Image(systemName: symbol)
                    .font(.headline)
                    .foregroundStyle(.white)
                    .frame(width: 38, height: 38)
                    .background(tint.gradient, in: .rect(cornerRadius: 13))
                Group {
                    if sizeText.isAccessibilitySize {
                        Text(title)
                    } else {
                        Text(title).lineLimit(2, reservesSpace: true).minimumScaleFactor(0.8)
                    }
                }
                .font(.system(.footnote, design: .rounded, weight: .semibold))
                .multilineTextAlignment(sizeText.isAccessibilitySize ? .leading : .center)
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 7)
            .padding(.vertical, 14)
            .photoGlass(in: .rect(cornerRadius: 22), isInteractive: true)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("home-\(route.rawValue)")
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
