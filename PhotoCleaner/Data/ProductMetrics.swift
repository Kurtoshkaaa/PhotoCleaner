import Foundation

/// Installation-local totals. No identifiers, photo metadata, or network transport.
@MainActor
enum ProductMetrics {

    /*
     MARK: - Properties
     */

    enum Event: String, CaseIterable {
        case onboardingStarted, onboardingCompleted
        case paywallShown, purchaseStarted, purchaseVerified, purchaseCancelled, purchasePending
    }

    static let keyEnabled = "photoCleanerLocalMetrics"
    private static let keyCounts = "photoCleanerEventTotals"

    /*
     MARK: - Actions
     */

    static func record(_ event: Event, defaults: UserDefaults = .standard) {
        guard
            defaults.object(forKey: keyEnabled) as? Bool != false
        else { return }

        var totals = counts(defaults: defaults)
        switch event {
        case .onboardingStarted, .onboardingCompleted:
            totals[event.rawValue] = 1
        default:
            totals[event.rawValue, default: 0] += 1
        }
        defaults.set(totals, forKey: keyCounts)
    }

    static func clear(defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: keyCounts)
    }

    static func counts(defaults: UserDefaults = .standard) -> [String: Int] {
        defaults.dictionary(forKey: keyCounts) as? [String: Int] ?? [:]
    }
}
