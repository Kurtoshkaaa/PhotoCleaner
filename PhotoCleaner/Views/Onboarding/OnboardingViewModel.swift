import Combine
import Photos
import RealmSwift
import SwiftUI

enum OnboardingState: Int, CaseIterable {
    case goal, smartClean, swiping, compression, battle, screenshots, permissions

    /*
     MARK: - Properties
     */

    var feature: LocalizedStringKey {
        switch self {
        case .goal: "Your goal"
        case .smartClean: "Smart Clean"
        case .swiping: "Quick Clean"
        case .compression: "Compression"
        case .battle: "Photo Battles"
        case .screenshots: "Screenshots"
        case .permissions: "Your cleanup plan"
        }
    }

    var symbol: String {
        switch self {
        case .goal: "scope"
        case .smartClean: "sparkles"
        case .swiping: "rectangle.portrait.on.rectangle.portrait.angled.fill"
        case .compression: "arrow.down.right.and.arrow.up.left"
        case .battle: "rectangle.split.2x1.fill"
        case .screenshots: "viewfinder"
        case .permissions: "checkmark.shield.fill"
        }
    }

    var title: LocalizedStringKey {
        switch self {
        case .goal: "What would you like to do?"
        case .smartClean: "Make room for new photos"
        case .swiping: "Sort photos with a swipe"
        case .compression: "Shrink large videos"
        case .battle: "Which shot would you keep?"
        case .screenshots: "Find what matters"
        case .permissions: "You choose what goes"
        }
    }

    /*
     MARK: - Helpers
     */

    func getDescription(isReversed: Bool, isReplay: Bool) -> LocalizedStringKey {
        switch self {
        case .goal:
            "Choose a goal to try a quick example."
        case .smartClean:
            "Tap the copy you’d keep. The other goes to the trash for review. Nothing is deleted without your confirmation."
        case .swiping:
            isReversed
                ? "Swipe left to keep or right for the trash. Try it on these samples, then undo with the arrow."
                : "Swipe right to keep or left for the trash. Try it on these samples, then undo with the arrow."
        case .compression:
            "Compare the smaller copy with the original before saving. You can keep both versions."
        case .battle:
            "Tap a sample to pick your favorite. In a real battle, review every choice before anything goes to the trash."
        case .screenshots:
            "Tap the groups of screenshots you’d keep. These samples won’t change your library."
        case .permissions:
            isReplay
                ? "Photos are analyzed on this device. Review the trash and restore any photo before confirming deletion."
                : "Choose your entire library or just a few photos. PhotoCleaner checks them on your device and asks before deleting."
        }
    }
}

@MainActor
final class OnboardingViewModel: ObservableObject {

    /*
     MARK: - Properties
     */

    @Published var focus = CleanupFocus.saved
    @Published private(set) var state: OnboardingState = .goal
    @Published private(set) var isRequestingAccess = false
    var steps: [OnboardingState] { focus.steps }
    var index: Int { steps.firstIndex(of: state) ?? 0 }

    /*
     MARK: - Actions
     */

    func goBack() {
        guard
            !isRequestingAccess,
            index > 0
        else { return }

        state = steps[index - 1]
    }

    func updateState() {
        guard
            !isRequestingAccess
        else { return }

        if steps.indices.contains(index + 1) {
            state = steps[index + 1]
        } else {
            UserDefaults.standard.set(focus.rawValue, forKey: CleanupFocus.key)
            requestPhotoAccess()
        }
    }

    private func requestPhotoAccess() {
        isRequestingAccess = true
        Task {
            let access = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
            UserDefaults.standard.set(access == .authorized || access == .limited, forKey: FirstReviewView.key)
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
