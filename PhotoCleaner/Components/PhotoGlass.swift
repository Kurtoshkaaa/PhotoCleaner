import SwiftUI

extension EnvironmentValues {

    /*
     MARK: - Properties
     */

    @Entry var isPhotoGlassEnabled = true
}

struct PhotoGlassPreferences: ViewModifier {

    /*
     MARK: - Properties
     */

    static let key = "photoCleanerGlassEnabled"
    @AppStorage("cleanerTheme") private var theme = CleanerTheme.purple
    @AppStorage(Self.key) private var isEnabled = true
    @Environment(\.accessibilityReduceTransparency) private var isTransparencyReduced

    /*
     MARK: - Body
     */

    func body(content: Content) -> some View {
        content
            .environment(\.isPhotoGlassEnabled, isEnabled && !isTransparencyReduced)
            .environment(\.cleanerTheme, theme)
    }
}

private struct PhotoGlassSurface<Surface: Shape>: ViewModifier {

    /*
     MARK: - Properties
     */

    let shape: Surface
    let tint: Color?
    let isInteractive: Bool

    @Environment(\.isPhotoGlassEnabled) private var isGlassEnabled
    @Environment(\.accessibilityReduceMotion) private var isMotionReduced

    /*
     MARK: - Body
     */

    func body(content: Content) -> some View {
        let glass = Glass.regular
            .tint(tint?.opacity(0.6))
            .interactive(isInteractive && !isMotionReduced)

        content
            .background(isGlassEnabled ? .clear : tint ?? PhotoCleanerStyle.surface, in: shape)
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
