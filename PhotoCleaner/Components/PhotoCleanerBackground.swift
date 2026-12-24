import SwiftUI

enum PhotoCleanerStyle {

    /*
     MARK: - Properties
     */

    static let lavender = Color(red: 0.78, green: 0.68, blue: 1)
    static let pink = Color(red: 1, green: 0.47, blue: 0.62)
    static let violet = Color(red: 0.46, green: 0.24, blue: 0.96)
    static let coral = Color(red: 0.93, green: 0.12, blue: 0.33)
    static let secondaryText = Color.primary.opacity(0.76)
    static let surface = Color(red: 0.20, green: 0.16, blue: 0.29)
    static let background = Color(red: 0.055, green: 0.042, blue: 0.094)
}

struct PhotoCleanerBackground: View {

    /*
     MARK: - Properties
     */

    @Environment(\.colorScheme) private var scheme
    @AppStorage(CleanerAppearance.key) private var appearance = CleanerAppearance.dark
    @Environment(\.cleanerTheme) private var theme

    /*
     MARK: - Body
     */

    var body: some View {
        ZStack {
            let isMidnight = appearance == .midnight
            let isLight = scheme == .light
            if isLight {
                Color(red: 0.965, green: 0.956, blue: 0.997)
            } else {
                isMidnight ? Color.black : PhotoCleanerStyle.background
            }
            Image(.splashBackground)
                .resizable()
                .opacity(isMidnight ? 0 : isLight ? 0.035 : 0.10)

            RadialGradient(
                colors: [theme.color.opacity(isMidnight ? 0 : isLight ? 0.12 : 0.33), .clear],
                center: .topLeading,
                startRadius: 0,
                endRadius: 480
            )
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}
