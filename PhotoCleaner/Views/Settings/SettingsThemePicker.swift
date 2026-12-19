import SwiftUI

struct SettingsThemePicker: View {

    /*
     MARK: - Properties
     */

    @Binding var theme: CleanerTheme

    /*
     MARK: - Body
     */

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                Title.fixedSize()
                Spacer(minLength: 0)
                Swatches
            }

            VStack(alignment: .leading, spacing: 4) {
                Title
                Swatches.padding(.leading, SettingsSymbol.textInset)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 8)
        .sensoryFeedback(.selection, trigger: theme)
    }

    @ViewBuilder
    private var Title: some View {
        HStack(spacing: SettingsSymbol.spacing) {
            SettingsSymbol(name: "paintpalette.fill", color: theme.color)
            VStack(alignment: .leading, spacing: 3) {
                Text("Theme")
                Text(theme.name)
                    .font(.footnote)
                    .foregroundStyle(PhotoCleanerStyle.secondaryText)
            }
        }
    }

    @ViewBuilder
    private var Swatches: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.fixed(44), spacing: 0), count: 4), spacing: 0) {
            ForEach(CleanerTheme.allCases) { option in
                let isSelected = theme == option
                Button {
                    theme = option
                } label: {
                    Circle()
                        .fill(.linearGradient(colors: [option.light, option.color], startPoint: .topLeading, endPoint: .bottomTrailing))
                        .frame(width: 29, height: 29)
                        .overlay {
                            if isSelected {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 14, weight: .heavy))
                                    .foregroundStyle(.white)
                                    .shadow(color: .black.opacity(0.35), radius: 1)
                                Circle().stroke(.white, lineWidth: 2).padding(-4)
                            }
                        }
                        .frame(width: 44, height: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(option.name)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .frame(width: 176)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Theme")
    }
}
