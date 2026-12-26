import SwiftUI

struct SettingsThemePicker: View {

    /*
     MARK: - Properties
     */

    @Binding var theme: CleanerTheme
    @Environment(\.dynamicTypeSize) private var sizeText

    /*
     MARK: - Body
     */

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            let column = GridItem(.adaptive(minimum: sizeText.isAccessibilitySize ? 120 : 82), spacing: 8)
            LazyVGrid(columns: [column], alignment: .leading, spacing: 10) {
                ForEach(CleanerTheme.allCases) { choice in
                    swatch(choice)
                }
            }

            if theme == .adaptive {
                Label("Swipe and full-screen photos set the accent color.", systemImage: "eyedropper.halffull")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 14)
        .sensoryFeedback(.selection, trigger: theme)
    }

    @ViewBuilder
    private func swatch(_ choice: CleanerTheme) -> some View {
        let isSelected = theme == choice
        Button {
            theme = choice
        } label: {
            VStack(spacing: 7) {
                RoundedRectangle(cornerRadius: 16)
                    .fill(LinearGradient(colors: colors(choice), startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(height: 48)
                    .overlay {
                        if isSelected {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.title2)
                                .foregroundStyle(.white, .black.opacity(0.48))
                        }
                    }
                    .overlay {
                        RoundedRectangle(cornerRadius: 16)
                            .strokeBorder(.primary.opacity(isSelected ? 0.9 : 0.1), lineWidth: isSelected ? 2 : 1)
                    }

                Text(choice.name)
                    .font(.caption.weight(isSelected ? .bold : .medium))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(choice.name)
        .accessibilityIdentifier("theme-\(choice.rawValue)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    /*
     MARK: - Helpers
     */

    private func colors(_ choice: CleanerTheme) -> [Color] {
        switch choice {
        case .pureBlack: [.black, Color(white: 0.16)]
        case .adaptive: [.purple, .blue, .mint, .orange, .pink]
        default: [choice.highlight, choice.color, choice.color.mix(with: .black, by: 0.36)]
        }
    }
}
