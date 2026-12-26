import SwiftUI

struct SettingsAppearanceView: View {

    /*
     MARK: - Properties
     */

    @AppStorage(CleanerTheme.key) private var theme = CleanerTheme.purple
    @AppStorage(PhotoGlassPreferences.key) private var isGlassEnabled = true
    @AppStorage(PhotoGlassPreferences.intensityKey) private var intensity = 0.7
    @Environment(\.accessibilityReduceTransparency) private var isTransparencyReduced

    /*
     MARK: - Body
     */

    var body: some View {
        Preview
        SettingsGlassGroup(title: "Theme") {
            SettingsThemePicker(theme: $theme)
        }
        SettingsGlassGroup(title: "Liquid Glass") {
            SettingsToggle(symbol: "square.2.layers.3d", color: .cyan, title: "Liquid Glass",
                           detail: isTransparencyReduced ? "Reduce Transparency is on. Turn it off in Accessibility to see glass effects." : nil,
                           isOn: $isGlassEnabled)
                .accessibilityIdentifier("settings-glass")
            if
                isGlassEnabled,
                !isTransparencyReduced
            {
                Divider()
                VStack(spacing: 6) {
                    LabeledContent("Glass intensity", value: intensity.formatted(.percent))
                        .font(.subheadline.weight(.medium))
                    Slider(value: $intensity, in: 0.1...1, step: 0.05)
                        .tint(theme.color)
                        .accessibilityLabel("Glass intensity")
                        .accessibilityValue(intensity.formatted(.percent))
                }
                .padding(.vertical, 12)
            }
        }
        SettingsGlassGroup(title: "Appearance") {
            SettingsAppearancePicker()
        }
    }

    @ViewBuilder
    private var Preview: some View {
        Color.clear
            .frame(height: 158)
            .overlay {
                PracticeScene.alpine.Artwork
                    .aspectRatio(1, contentMode: .fill)
                    .overlay { theme.color.opacity(0.22) }
            }
            .overlay(alignment: .bottom) {
                GlassEffectContainer(spacing: 8) {
                    HStack(spacing: 14) {
                        sample("trash.fill", tint: PhotoCleanerStyle.coral)
                        sample("arrow.uturn.backward", tint: nil)
                        sample("checkmark", tint: theme.color)
                    }
                    .foregroundStyle(.white)
                }
                .environment(\.colorScheme, .dark)
                .padding(14)
            }
            .clipShape(.rect(cornerRadius: 28))
            .overlay {
                RoundedRectangle(cornerRadius: 28).strokeBorder(.white.opacity(0.34), lineWidth: 1)
            }
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private func sample(_ symbol: String, tint: Color?) -> some View {
        Image(systemName: symbol)
            .font(.title3.bold())
            .frame(width: 50, height: 50)
            .photoGlass(in: .circle, tint: tint)
    }
}
