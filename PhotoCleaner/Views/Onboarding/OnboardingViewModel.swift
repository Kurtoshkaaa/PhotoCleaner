import Combine
import Photos
import RealmSwift
import SwiftUI

enum OnboardingState: Int, CaseIterable {
    case smartClean = 1
    case swiping
    case compression
    case permissions

    /*
     MARK: - Properties
     */

    var feature: LocalizedStringKey {
        switch self {
        case .smartClean: "Smart Clean"
        case .swiping: "Quick Clean"
        case .compression: "Compression"
        case .permissions: "Photo access"
        }
    }

    var symbol: String {
        switch self {
        case .smartClean: "sparkles"
        case .swiping: "rectangle.portrait.on.rectangle.portrait.angled.fill"
        case .compression: "arrow.down.right.and.arrow.up.left"
        case .permissions: "checkmark.shield.fill"
        }
    }

    var title: LocalizedStringKey {
        switch self {
        case .smartClean: "Make room for new photos"
        case .swiping: "Sort photos with a swipe"
        case .compression: "Shrink photos and videos"
        case .permissions: "You choose what goes"
        }
    }

    /*
     MARK: - Helpers
     */

    func getDescription(isReversed: Bool, isReplay: Bool) -> LocalizedStringKey {
        switch self {
        case .smartClean:
            "Compare similar shots side by side. PhotoCleaner suggests the best one and finds exact duplicates."
        case .swiping:
            isReversed
                ? "Swipe left to keep or right for the trash. Try it on these samples, then undo with the arrow."
                : "Swipe right to keep or left for the trash. Try it on these samples, then undo with the arrow."
        case .compression:
            "Compare the smaller copy with the original before saving. You can keep both versions."
        case .permissions:
            isReplay
                ? "Photos are analyzed on this device. Review the trash and restore any photo before confirming deletion."
                : "Choose your entire library or just a few photos. PhotoCleaner checks them on your device and asks before deleting."
        }
    }

    func getButtonTitle(isReplay: Bool) -> LocalizedStringKey {
        switch self {
        case .smartClean: "Try swiping"
        case .swiping, .compression: "Continue"
        case .permissions: isReplay ? "Done" : "Choose access"
        }
    }
}

@MainActor
final class OnboardingViewModel: ObservableObject {

    /*
     MARK: - Properties
     */

    @Published private(set) var state: OnboardingState = .smartClean
    @Published private(set) var isRequestingAccess = false

    /*
     MARK: - Actions
     */

    func goBack() {
        guard
            !isRequestingAccess,
            let previous = OnboardingState(rawValue: state.rawValue - 1)
        else { return }

        state = previous
    }

    func updateState() {
        guard
            !isRequestingAccess
        else { return }

        switch state {
        case .smartClean: state = .swiping
        case .swiping: state = .compression
        case .compression: state = .permissions
        case .permissions: requestPhotoAccess()
        }
    }

    private func requestPhotoAccess() {
        isRequestingAccess = true
        Task {
            _ = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
            isRequestingAccess = false
            finishOnboarding()
        }
    }

    private func finishOnboarding() {
        let settings = Settings.current
        try? settings.realm?.safeWrite {
            settings.isOnboardingCompleted = true
        }
        if settings.isOnboardingCompleted {
            ProductMetrics.record(.onboardingCompleted)
        }
    }
}
