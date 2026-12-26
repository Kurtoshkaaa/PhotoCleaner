import SwiftUI

struct SettingsIconView: View {

    /*
     MARK: - Properties
     */

    @Environment(\.cleanerTheme) private var theme
    @State private var icon = UIApplication.shared.alternateIconName ?? CleanerTheme.purple.rawValue
    @State private var messageIcon: String?
    @State private var isChangingIcon = false

    /*
     MARK: - Body
     */

    var body: some View {
        Image("IconPreview\(icon)")
            .resizable()
            .scaledToFit()
            .frame(width: 118, height: 118)
            .clipShape(.rect(cornerRadius: 28))
            .shadow(color: theme.color.opacity(0.36), radius: 20, y: 10)
            .padding(.vertical, 24)
            .accessibilityHidden(true)

        SettingsGlassGroup(title: "App icon") {
            SettingsIconPicker(icon: icon, changeIconAction: changeIcon)
                .disabled(isChangingIcon)
            if
                CleanerTheme.appIcons.contains(theme),
                icon != theme.rawValue
            {
                SettingsDivider()
                Button {
                    changeIcon(theme)
                } label: {
                    SettingsRow(symbol: "paintbrush.fill", color: theme.color, title: "Match theme",
                                value: theme.name, accessory: nil)
                }
                .disabled(isChangingIcon)
            }
        }
        .alert("Couldn’t change the icon", isPresented: Binding(
            get: { messageIcon != nil },
            set: { if !$0 { messageIcon = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(messageIcon ?? "")
        }
    }

    /*
     MARK: - Actions
     */

    private func changeIcon(_ choice: CleanerTheme) {
        guard
            !isChangingIcon,
            icon != choice.rawValue
        else { return }

        isChangingIcon = true
        Task {
            defer { isChangingIcon = false }
            do {
                try await UIApplication.shared.setAlternateIconName(choice == .purple ? nil : choice.rawValue)
                icon = choice.rawValue
            } catch {
                messageIcon = error.localizedDescription
            }
        }
    }
}
