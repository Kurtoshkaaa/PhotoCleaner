import Foundation

/// Installation-local totals. No identifiers, photo metadata, or network transport.
@MainActor
enum ProductMetrics {

    /*
     MARK: - Properties
     */

    enum Event: String, CaseIterable {
        case onboardingStarted, onboardingCompleted
        case firstSwipe, cleanupCompleted, undo, battleCompleted, returnDayOne, returnDaySeven
        case paywallShown, purchaseStarted, purchaseVerified, purchaseCancelled, purchasePending
    }

    static let keyEnabled = "photoCleanerLocalMetrics"
    private static let keyStart = "photoCleanerStatsStart"
    private static let keyCounts = "photoCleanerEventTotals"

    /*
     MARK: - Actions
     */

    static func visit(defaults: UserDefaults = .standard, now: Date = .now, calendar: Calendar = .current) {
        guard
            defaults.object(forKey: keyEnabled) as? Bool != false
        else { return }

        guard
            let start = defaults.object(forKey: keyStart) as? Date
        else {
            defaults.set(now, forKey: keyStart)
            return
        }

        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: start), to: calendar.startOfDay(for: now)).day
        if days == 1 { record(.returnDayOne, defaults: defaults, now: now) }
        if days == 7 { record(.returnDaySeven, defaults: defaults, now: now) }
    }

    static func recordTool(_ name: String, defaults: UserDefaults = .standard) {
        guard
            defaults.object(forKey: keyEnabled) as? Bool != false,
            !name.isEmpty,
            name.count <= 32,
            name.allSatisfy({ $0.isASCII && $0.isLetter })
        else { return }

        var totals = counts(defaults: defaults)
        totals["tool." + name, default: 0] += 1
        defaults.set(totals, forKey: keyCounts)
    }

    static func record(_ event: Event, defaults: UserDefaults = .standard, now: Date = .now) {
        guard
            defaults.object(forKey: keyEnabled) as? Bool != false
        else { return }

        var totals = counts(defaults: defaults)
        if
            [.firstSwipe, .cleanupCompleted].contains(event),
            totals[event.rawValue] == nil,
            let start = defaults.object(forKey: keyStart) as? Date
        {
            totals["seconds." + event.rawValue] = max(0, Int(now.timeIntervalSince(start)))
        }
        switch event {
        case .onboardingStarted, .onboardingCompleted, .firstSwipe, .returnDayOne, .returnDaySeven:
            if totals[event.rawValue] == 1 { return }
            totals[event.rawValue] = 1
        default:
            totals[event.rawValue, default: 0] += 1
        }
        defaults.set(totals, forKey: keyCounts)
    }

    static func clear(defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: keyCounts)
        defaults.removeObject(forKey: keyStart)
    }

    static func counts(defaults: UserDefaults = .standard) -> [String: Int] {
        defaults.dictionary(forKey: keyCounts) as? [String: Int] ?? [:]
    }
}
