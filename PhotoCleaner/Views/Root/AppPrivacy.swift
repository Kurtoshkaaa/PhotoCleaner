import LocalAuthentication
import SwiftUI

@MainActor
enum AppPrivacy {

    static let lockKey = "cleanerLockEnabled"
    static let veilKey = "cleanerHideInSwitcher"
    static let reviewKey = "cleanerPrivateReview"
    static let collectionKey = "cleanerLockProtected"

    static func authenticate(_ context: LAContext) async -> Bool {
        guard
            context.canEvaluatePolicy(.deviceOwnerAuthentication, error: nil)
        else { return false }

        let reason = String(localized: "Confirm your identity to use PhotoCleaner.")
        return (try? await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)) == true
    }
}

struct PrivacyControls: View {

    /*
     MARK: - Properties
     */

    @AppStorage(AppPrivacy.lockKey) private var isLocked = false
    @AppStorage(AppPrivacy.veilKey) private var isPrivate = false
    @AppStorage(AppPrivacy.reviewKey) private var isReviewPrivate = false
    @AppStorage(AppPrivacy.collectionKey) private var isCollectionLocked = false
    @State private var isVerifying = false
    @State private var hasFailed = false

    /*
     MARK: - Body
     */

    var body: some View {
        SettingsToggle(symbol: "eye.slash", color: .purple, title: "Private review",
                       detail: "Hold a photo to reveal it. Widget previews and Live Activities stay private.",
                       isOn: $isReviewPrivate)
            .accessibilityIdentifier("settings-private-review")
        SettingsDivider()
        SettingsToggle(symbol: "lock.rectangle.stack.fill", color: .blue, title: "Lock protected photos",
                       detail: "Verify your identity to view protected photos and videos. They lock again when you leave the app.",
                       isOn: Binding(get: { isCollectionLocked }, set: { changeLock($0, isCollection: true) }))
            .disabled(isVerifying)
        SettingsDivider()
        SettingsToggle(symbol: "faceid", color: .green, title: "App lock",
                       detail: "Use Face ID, Touch ID or your device passcode when you return.",
                       isOn: Binding(get: { isLocked }, set: { changeLock($0, isCollection: false) }))
            .disabled(isVerifying)
            .alert("Unable to verify identity", isPresented: $hasFailed) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("Check that your device has a passcode and try again.")
            }
        SettingsDivider()
        SettingsToggle(symbol: "eye.slash.fill", color: .indigo, title: "Hide in app switcher",
                       detail: "Blur the preview when you leave PhotoCleaner.",
                       isOn: isLocked || isCollectionLocked || isReviewPrivate ? .constant(true) : $isPrivate)
            .disabled(isLocked || isCollectionLocked || isReviewPrivate)
    }

    /*
     MARK: - Actions
     */

    private func changeLock(_ enabled: Bool, isCollection: Bool) {
        guard
            !isVerifying
        else { return }

        isVerifying = true
        Task {
            defer { isVerifying = false }
            if await AppPrivacy.authenticate(LAContext()) {
                if isCollection {
                    ProtectedMediaAccess.shared.lock()
                    isCollectionLocked = enabled
                } else {
                    isLocked = enabled
                }
            } else {
                hasFailed = true
            }
        }
    }
}

struct PrivacyGate: View {

    /*
     MARK: - Properties
     */

    @Binding var needsUnlock: Bool
    @Environment(\.scenePhase) private var phase
    @State private var isVerifying = false
    @State private var isAutomatic = true
    @State private var context: LAContext?

    /*
     MARK: - Body
     */

    var body: some View {
        VStack(spacing: 24) {
            DeckArtwork(symbol: "lock.fill")
            Text("PhotoCleaner").font(.largeTitle.bold())
            Button("Unlock", systemImage: "lock.open.fill", action: unlock)
                .buttonStyle(PhotoActionStyle())
                .disabled(isVerifying)
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { PhotoCleanerBackground() }
        .onChange(of: phase, initial: true) {
            if phase == .background {
                context?.invalidate()
                context = nil
                isVerifying = false
                isAutomatic = true
            } else if
                phase == .active,
                isAutomatic
            {
                unlock()
            }
        }
    }

    /*
     MARK: - Actions
     */

    private func unlock() {
        guard
            !isVerifying
        else { return }

        let attempt = LAContext()
        context = attempt
        isAutomatic = false
        isVerifying = true
        Task {
            let verified = await AppPrivacy.authenticate(attempt)
            guard
                context === attempt
            else { return }

            context = nil
            isVerifying = false
            if verified && phase != .background { needsUnlock = false }
        }
    }
}

// A separate non-key window also covers sheets, full-screen previews and system editors.
struct SwitcherPrivacy: ViewModifier {

    /*
     MARK: - Properties
     */

    @AppStorage(AppPrivacy.lockKey) private var isLocked = false
    @AppStorage(AppPrivacy.veilKey) private var isPrivate = false
    @AppStorage(AppPrivacy.reviewKey) private var isReviewPrivate = false
    @AppStorage(AppPrivacy.collectionKey) private var isCollectionLocked = false
    @State private var covers: [String: UIWindow] = [:]

    /*
     MARK: - Body
     */

    func body(content: Content) -> some View {
        content
            .onReceive(NotificationCenter.default.publisher(for: UIScene.willDeactivateNotification)) { notification in
                guard
                    isLocked || isPrivate || isReviewPrivate || isCollectionLocked,
                    let scene = notification.object as? UIWindowScene,
                    covers[scene.session.persistentIdentifier] == nil
                else { return }

                let cover = UIWindow(windowScene: scene)
                cover.windowLevel = .alert + 1
                cover.isUserInteractionEnabled = false
                cover.rootViewController = UIHostingController(rootView: PrivacyCurtain())
                cover.rootViewController?.view.backgroundColor = .clear
                cover.isHidden = false
                covers[scene.session.persistentIdentifier] = cover
            }
            .onReceive(NotificationCenter.default.publisher(for: UIScene.didActivateNotification)) { removeCover($0) }
            .onReceive(NotificationCenter.default.publisher(for: UIScene.didDisconnectNotification)) { removeCover($0) }
    }

    /*
     MARK: - Actions
     */

    private func removeCover(_ notification: Notification) {
        if let scene = notification.object as? UIWindowScene {
            covers.removeValue(forKey: scene.session.persistentIdentifier)?.isHidden = true
        }
    }
}

private struct PrivacyCurtain: View {
    var body: some View {
        ZStack {
            Rectangle().fill(.ultraThickMaterial)
            PhotoCleanerStyle.surface.opacity(0.88)
            Image(.splashLogo).resizable().scaledToFit().frame(width: 92, height: 92)
        }
        .ignoresSafeArea()
    }
}
