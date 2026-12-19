import AppTrackingTransparency
import UIKit

@MainActor
final class TrackingAuthorization {

    /*
     MARK: - Properties
     */

    private var isSessionReady = false
    private var isRequestInProgress = false
    private var hasRequestedInForeground = false
    private var hasReactivatedDuringRequest = false

    /*
     MARK: - Actions
     */

    func handleSessionReady() {
        isSessionReady = true
        requestIfReady()
    }

    func handleApplicationDidBecomeActive() {
        hasReactivatedDuringRequest = isRequestInProgress
        requestIfReady()
    }

    func handleApplicationDidEnterBackground() {
        hasRequestedInForeground = false
    }

    /*
     MARK: - Helpers
     */

    private func requestIfReady() {
        guard
            isSessionReady,
            UIApplication.shared.applicationState == .active,
            !isRequestInProgress,
            !hasRequestedInForeground,
            ATTrackingManager.trackingAuthorizationStatus == .notDetermined
        else { return }

        isRequestInProgress = true
        hasReactivatedDuringRequest = false
        Task {
            guard
                UIApplication.shared.applicationState == .active
            else {
                isRequestInProgress = false
                return
            }

            let status = await ATTrackingManager.requestTrackingAuthorization()
            isRequestInProgress = false

            guard
                status == .notDetermined
            else {
                hasRequestedInForeground = true
                return
            }

            // Activation can arrive before the interrupted request finishes.
            if hasReactivatedDuringRequest {
                requestIfReady()
            } else if UIApplication.shared.applicationState == .active {
                // Another system prompt can suppress ATT. Wait for the next foreground session.
                hasRequestedInForeground = true
            }
        }
    }
}
