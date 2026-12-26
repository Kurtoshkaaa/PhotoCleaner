import SwiftUI

extension EnvironmentValues {

    /*
     MARK: - Properties
     */

    @Entry var isPhotoGlassEnabled = true
    @Entry var glassIntensity = 0.7
}

struct PhotoGlassPreferences: ViewModifier {

    /*
     MARK: - Properties
     */

    static let key = "photoCleanerGlassEnabled"
    static let intensityKey = "cleanerGlassIntensity"
    @AppStorage(Self.intensityKey) private var intensity = 0.7
    @AppStorage(CleanerAppearance.key) private var appearance = CleanerAppearance.dark
    @AppStorage(CleanerTheme.key) private var theme = CleanerTheme.purple
    @AppStorage(Self.key) private var isEnabled = true
    @Environment(\.accessibilityReduceMotion) private var isMotionReduced
    @Environment(\.accessibilityReduceTransparency) private var isTransparencyReduced

    /*
     MARK: - Body
     */

    func body(content: Content) -> some View {
        content
            .environment(\.isPhotoGlassEnabled, isEnabled && !isTransparencyReduced)
            .environment(\.cleanerTheme, theme)
            .environment(\.glassIntensity, min(1, max(0.1, intensity)))
            .animation(isTransparencyReduced || isMotionReduced ? nil : .easeInOut(duration: 0.32), value: theme)
            .preferredColorScheme(theme == .pureBlack ? .dark : appearance.scheme)
    }
}

private struct PhotoGlassSurface<Surface: Shape>: ViewModifier {

    /*
     MARK: - Properties
     */

    @Environment(\.colorScheme) private var scheme
    @Environment(\.glassIntensity) private var intensity
    @Environment(\.cleanerTheme) private var theme
    let shape: Surface
    let tint: Color?
    let isInteractive: Bool

    @Environment(\.isPhotoGlassEnabled) private var isGlassEnabled
    @Environment(\.accessibilityReduceMotion) private var isMotionReduced

    /*
     MARK: - Body
     */

    func body(content: Content) -> some View {
        let solid = tint ?? (scheme == .light ? .white : theme == .pureBlack ? Color(white: 0.1) : PhotoCleanerStyle.surface)
        let glass = Glass.regular
            .tint(tint?.opacity((scheme == .light ? 1 : 0.8) * (1 - 0.35 * intensity)))
            .interactive(isInteractive && !isMotionReduced)

        content
            .background(solid.opacity(isGlassEnabled ? (1 - intensity) * 0.85 : 1), in: shape)
            .glassEffect(isGlassEnabled ? glass : .identity, in: shape)
    }
}

private struct PhotoControlStyle: ViewModifier {

    /*
     MARK: - Properties
     */

    @Environment(\.isPhotoGlassEnabled) private var isGlassEnabled

    /*
     MARK: - Body
     */

    func body(content: Content) -> some View {
        if isGlassEnabled {
            content.buttonStyle(.glass)
        } else {
            content
                .buttonStyle(.borderedProminent)
                .tint(PhotoCleanerStyle.surface)
                .foregroundStyle(.white)
        }
    }
}

extension View {

    /*
     MARK: - Modifiers
     */

    func photoGlass(in shape: some Shape, tint: Color? = nil, isInteractive: Bool = false) -> some View {
        modifier(PhotoGlassSurface(shape: shape, tint: tint, isInteractive: isInteractive))
    }

    func photoControlStyle() -> some View {
        modifier(PhotoControlStyle())
    }
}
