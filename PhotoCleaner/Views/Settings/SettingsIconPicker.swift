import SwiftUI

struct SettingsIconPicker: View {

    /*
     MARK: - Properties
     */

    let icon: String
    let changeIconAction: (CleanerTheme) -> Void

    @Environment(\.cleanerTheme) private var theme

    /*
     MARK: - Body
     */

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: SettingsSymbol.spacing) {
                SettingsSymbol(name: "app.badge.fill", color: .indigo)
                Text("App icon")
                Spacer()
                Text(CleanerTheme(rawValue: icon)?.name ?? icon)
                    .font(.subheadline)
                    .foregroundStyle(PhotoCleanerStyle.secondaryText)
            }

            /*
             */

            HStack(spacing: 10) {
                ForEach(CleanerTheme.appIcons) { choice in
                    let isSelected = icon == choice.rawValue
                    Button {
                        changeIconAction(choice)
                    } label: {
                        Image("IconPreview\(choice.rawValue)")
                            .resizable()
                            .scaledToFit()
                            .frame(maxWidth: 58)
                            .clipShape(.rect(cornerRadius: 14))
                            .overlay {
                                if isSelected {
                                    RoundedRectangle(cornerRadius: 17)
                                        .strokeBorder(theme.light, lineWidth: 2)
                                        .padding(-4)
                                }
                            }
                            .overlay(alignment: .bottomTrailing) {
                                if isSelected {
                                    Image(systemName: "checkmark.circle.fill")
                                        .font(.system(size: 19, weight: .bold))
                                        .foregroundStyle(.white, theme.color)
                                        .offset(x: 4, y: 4)
                                }
                            }
                            .frame(maxWidth: .infinity)
                            .contentShape(.rect)
                    }
                    .accessibilityLabel("App icon, \(choice.name)")
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
        }
        .padding(.top, 12)
        .padding(.bottom, 18)
    }
}
