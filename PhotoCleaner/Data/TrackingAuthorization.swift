import AppTrackingTransparency
import UIKit

@MainActor
final class TrackingAuthorization {

    /*
     MARK: - Properties
     */

    private var isRequestInProgress = false

    /*
     MARK: - Actions
     */

    func requestAtLaunch(completionAction: @escaping @MainActor () -> Void) {
        guard
            !isRequestInProgress
        else { return }

        isRequestInProgress = true
        Task {
            defer {
                isRequestInProgress = false
            }

            if ATTrackingManager.trackingAuthorizationStatus == .notDetermined {
                guard
                    UIApplication.shared.applicationState == .active
                else { return }

                let status = await ATTrackingManager.requestTrackingAuthorization()

                // Only retry an interrupted launch when the app becomes active again.
                if
                    status == .notDetermined,
                    UIApplication.shared.applicationState != .active
                {
                    return
                }
            }

            completionAction()
        }
    }
}
