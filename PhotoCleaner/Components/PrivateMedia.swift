import SwiftUI

extension EnvironmentValues {

    /*
     MARK: - Properties
     */

    @Entry var isPrivateReview = false
    @Entry var isProtectionLocked = false
    @Entry var protectionIDs: Set<String> = []
    @Entry var shouldLockFavorites = false
}

struct PrivateReviewButton: View {

    /*
     MARK: - Properties
     */

    @AppStorage(AppPrivacy.reviewKey) private var isEnabled = false
    @Environment(\.cleanerTheme) private var theme

    /*
     MARK: - Body
     */

    var body: some View {
        Button {
            isEnabled.toggle()
        } label: {
            Image(systemName: isEnabled ? "eye.slash.fill" : "eye")
                .font(.body.weight(.semibold))
                .foregroundStyle(isEnabled ? Color.white : .primary)
                .frame(width: 44, height: 44)
                .photoGlass(in: .circle, tint: isEnabled ? theme.color : nil, isInteractive: true)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Private review")
        .accessibilityValue(isEnabled ? "On" : "Off")
        .accessibilityAddTraits(isEnabled ? .isSelected : [])
        .accessibilityIdentifier("private-review")
        .sensoryFeedback(.selection, trigger: isEnabled)
    }
}

private struct PrivateMedia: ViewModifier {

    /*
     MARK: - Properties
     */

    let photo: PhotoItem?
    @Environment(\.isPrivateReview) private var isPrivateReview
    @Environment(\.isProtectionLocked) private var isProtectionLocked
    @Environment(\.protectionIDs) private var protectionIDs
    @Environment(\.shouldLockFavorites) private var shouldLockFavorites
    @Environment(\.scenePhase) private var phase
    @GestureState private var isHolding = false

    private var isProtected: Bool {
        guard
            isProtectionLocked
        else { return false }

        guard
            let photo
        else { return true }

        return protectionIDs.contains(photo.id) || (shouldLockFavorites && photo.isFavorite)
    }

    /*
     MARK: - Body
     */

    @ViewBuilder
    func body(content: Content) -> some View {
        if isProtected {
            content
                .hidden()
                .overlay {
                    Color(white: 0.12)
                        .overlay {
                            Image(systemName: "lock.fill").foregroundStyle(.white)
                        }
                        .contentShape(.rect)
                        .onTapGesture { ProtectedMediaAccess.shared.unlock() }
                        .accessibilityLabel("Protected")
                        .accessibilityAddTraits(.isButton)
                        .accessibilityAction(named: "Unlock", ProtectedMediaAccess.shared.unlock)
                }
        } else if isPrivateReview {
            let isVisible = isHolding && phase == .active
            content
                .blur(radius: isVisible ? 0 : 32, opaque: true)
                .clipped()
                .overlay {
                    if !isVisible {
                        Color.black.opacity(0.48)
                            .overlay {
                                Image(systemName: "eye.slash.fill")
                                    .foregroundStyle(.white)
                                    .font(.body)
                                    .accessibilityHidden(true)
                            }
                            .allowsHitTesting(false)
                    }
                }
                .contentShape(.rect)
                .simultaneousGesture(
                    LongPressGesture(minimumDuration: 0.25, maximumDistance: 12)
                        .sequenced(before: DragGesture(minimumDistance: 0))
                        .updating($isHolding) { value, state, _ in
                            if case .second(true, _) = value { state = true }
                        }
                )
                .accessibilityHint("Hold to reveal")
                .transaction { $0.animation = nil }
        } else {
            content
        }
    }
}

extension View {
    func privateMedia(photo: PhotoItem?) -> some View {
        modifier(PrivateMedia(photo: photo))
    }
}
