import SwiftUI

struct SettingsGlassGroup<Content: View>: View {

    /*
     MARK: - Properties
     */

    let title: LocalizedStringKey
    @ViewBuilder let content: Content

    /*
     MARK: - Body
     */

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.system(.headline, design: .rounded, weight: .bold))
                .padding(.leading, 6)
                .accessibilityAddTraits(.isHeader)

            VStack(spacing: 0) {
                content
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 16)
            .photoGlass(in: .rect(cornerRadius: 24))
        }
    }
}

struct SettingsDivider: View {

    /*
     MARK: - Body
     */

    var body: some View {
        Divider().padding(.leading, SettingsSymbol.textInset)
    }
}

struct SettingsSymbol: View {

    /*
     MARK: - Properties
     */

    static let size: CGFloat = 32
    static let spacing: CGFloat = 12
    static let textInset = size + spacing

    let name: String
    let color: Color

    /*
     MARK: - Body
     */

    var body: some View {
        Image(systemName: name)
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: Self.size, height: Self.size)
            .background {
                RoundedRectangle(cornerRadius: 10)
                    .fill(color.gradient)
                    .overlay { RoundedRectangle(cornerRadius: 10).fill(.black.opacity(0.12)) }
            }
            .accessibilityHidden(true)
    }
}

struct SettingsRow: View {

    /*
     MARK: - Properties
     */

    let symbol: String
    let color: Color
    let title: LocalizedStringKey
    var value: String?
    var accessory: String? = "chevron.right"

    /*
     MARK: - Body
     */

    var body: some View {
        HStack(spacing: SettingsSymbol.spacing) {
            SettingsSymbol(name: symbol, color: color)

            if let value {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) {
                        Text(title).fixedSize()
                        Spacer(minLength: 0)
                        Text(value).font(.subheadline).foregroundStyle(PhotoCleanerStyle.secondaryText).fixedSize()
                    }

                    VStack(alignment: .leading, spacing: 3) {
                        Text(title)
                        Text(value).font(.subheadline).foregroundStyle(PhotoCleanerStyle.secondaryText)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            } else {
                Text(title)
                Spacer(minLength: 0)
            }

            if let accessory {
                Image(systemName: accessory)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
        }
        .foregroundStyle(.primary)
        .lineLimit(nil)
        .fixedSize(horizontal: false, vertical: true)
        .multilineTextAlignment(.leading)
        .padding(.vertical, 12)
        .contentShape(.rect)
    }
}

struct SettingsToggle: View {

    /*
     MARK: - Properties
     */

    let symbol: String
    let color: Color
    let title: LocalizedStringKey
    var detail: LocalizedStringKey?
    @Binding var isOn: Bool
    @Environment(\.cleanerTheme) private var theme

    /*
     MARK: - Body
     */

    var body: some View {
        Toggle(isOn: $isOn) {
            HStack(spacing: SettingsSymbol.spacing) {
                SettingsSymbol(name: symbol, color: color)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                    if let detail {
                        Text(detail)
                            .font(.footnote)
                            .foregroundStyle(PhotoCleanerStyle.secondaryText)
                    }
                }
                .lineLimit(nil)
                .fixedSize(horizontal: false, vertical: true)
            }
        }
        .tint(theme.color)
        .padding(.vertical, 12)
        .contentShape(.rect)
    }
}
