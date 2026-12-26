import SwiftUI

struct SettingsAppearancePicker: View {

    /*
     MARK: - Properties
     */

    @AppStorage(CleanerAppearance.key) private var appearance = CleanerAppearance.dark
    @AppStorage(CleanerTheme.key) private var theme = CleanerTheme.purple
    @Environment(\.dynamicTypeSize) private var sizeText

    /*
     MARK: - Body
     */

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: sizeText.isAccessibilitySize ? 200 : 136), spacing: 10)], spacing: 10) {
            ForEach(CleanerAppearance.allCases, id: \.self) { mode in
                let isSelected = mode == (theme == .pureBlack ? .midnight : appearance)
                Button {
                    if
                        theme == .pureBlack,
                        mode != .midnight
                    {
                        theme = .graphite
                    }
                    appearance = mode
                } label: {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Image(systemName: mode.symbol)
                            Spacer()
                            if isSelected { Image(systemName: "checkmark.circle.fill") }
                        }
                        Capsule().fill(theme.color.gradient).frame(height: 6)
                        Text(LocalizedStringKey(mode == .light ? "Light theme" : mode.rawValue))
                            .font(.subheadline.bold())
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(12)
                    .foregroundStyle(mode == .light ? Color.black : .white)
                    .background(preview(mode), in: .rect(cornerRadius: 16))
                    .overlay {
                        RoundedRectangle(cornerRadius: 16)
                            .strokeBorder(isSelected ? theme.light : .secondary.opacity(0.3), lineWidth: isSelected ? 2 : 1)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("appearance-\(mode.rawValue)")
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(.vertical, 12)
    }

    /*
     MARK: - Helpers
     */

    private func preview(_ mode: CleanerAppearance) -> LinearGradient {
        let paper = Color(red: 0.96, green: 0.94, blue: 1)
        let colors: [Color] = switch mode {
        case .light: [paper, .white]
        case .dark: [PhotoCleanerStyle.surface, PhotoCleanerStyle.background]
        case .midnight: [.black, .black]
        case .system: [PhotoCleanerStyle.surface, .black, theme.color]
        }
        return LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}
