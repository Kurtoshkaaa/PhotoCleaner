import ActivityKit
import Foundation

@MainActor
final class CleaningActivity {

    /*
     MARK: - Properties
     */

    private var activity: Activity<CleaningAttributes>?
    private var lastUpdate = Date.distantPast
    private var state = CleaningAttributes.ContentState(processed: 0, fraction: 0, bytes: 0, isPaused: false)

    /*
     MARK: - Actions
     */

    func start(total: Int, isCompression: Bool, processed: Int = 0) {
        finish()
        guard
            total > 0,
            !UserDefaults.standard.bool(forKey: AppPrivacy.reviewKey),
            ActivityAuthorizationInfo().areActivitiesEnabled
        else { return }

        state = .init(processed: processed, fraction: Double(processed) / Double(total), bytes: 0, isPaused: false)
        let attributes = CleaningAttributes(isCompression: isCompression, total: total)
        activity = try? Activity.request(attributes: attributes, content: .init(state: state, staleDate: .now.addingTimeInterval(60)), pushType: nil)
        lastUpdate = .distantPast
    }

    func update(processed: Int, fraction: Double, bytes: Int64, seconds: Int?) {
        guard
            let activity,
            !UserDefaults.standard.bool(forKey: AppPrivacy.reviewKey),
            Date.now.timeIntervalSince(lastUpdate) >= 2 || processed == activity.attributes.total
        else { return }

        lastUpdate = .now
        state = .init(processed: processed, fraction: fraction, bytes: bytes, seconds: seconds, isPaused: false)
        let snapshot = state
        Task { await activity.update(.init(state: snapshot, staleDate: .now.addingTimeInterval(60))) }
    }

    func finish(isPaused: Bool = false) {
        guard
            let activity
        else { return }

        self.activity = nil
        state.isPaused = isPaused
        let snapshot = state
        Task {
            await activity.end(.init(state: snapshot, staleDate: nil), dismissalPolicy: isPaused ? .after(.now.addingTimeInterval(90)) : .immediate)
        }
    }

    static func clearInterrupted() async {
        for activity in Activity<CleaningAttributes>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }
}
