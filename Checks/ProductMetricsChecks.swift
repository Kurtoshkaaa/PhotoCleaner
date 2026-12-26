import Foundation

@main
struct ProductMetricsChecks {

    /*
     MARK: - Checks
     */

    @MainActor
    static func main() {
        let suite = "PhotoCleanerChecks-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        for _ in 0..<2 {
            ProductMetrics.record(.onboardingStarted, defaults: defaults)
            ProductMetrics.record(.paywallShown, defaults: defaults)
        }
        ProductMetrics.record(.purchaseCancelled, defaults: defaults)
        let totals = ProductMetrics.counts(defaults: defaults)
        precondition(totals["onboardingStarted"] == 1)
        precondition(totals["paywallShown"] == 2)
        precondition(totals["purchaseCancelled"] == 1)
        precondition(totals["purchaseVerified"] == nil)

        let start = Date(timeIntervalSince1970: 1_800_000_000)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        for day in [0, 1, 1, 7, 8] {
            ProductMetrics.visit(defaults: defaults, now: start.addingTimeInterval(Double(day * 86_400)), calendar: calendar)
        }
        for seconds in [12.0, 30.0] {
            ProductMetrics.record(.firstSwipe, defaults: defaults, now: start.addingTimeInterval(seconds))
            ProductMetrics.record(.cleanupCompleted, defaults: defaults, now: start.addingTimeInterval(seconds))
            ProductMetrics.recordTool("battle", defaults: defaults)
        }
        let engagement = ProductMetrics.counts(defaults: defaults)
        precondition(engagement["returnDayOne"] == 1 && engagement["returnDaySeven"] == 1)
        precondition(engagement["seconds.firstSwipe"] == 12 && engagement["seconds.cleanupCompleted"] == 12)
        precondition(engagement["cleanupCompleted"] == 2 && engagement["tool.battle"] == 2)

        defaults.set(false, forKey: ProductMetrics.keyEnabled)
        ProductMetrics.clear(defaults: defaults)
        ProductMetrics.visit(defaults: defaults)
        ProductMetrics.recordTool("battle", defaults: defaults)
        ProductMetrics.record(.paywallShown, defaults: defaults)
        precondition(ProductMetrics.counts(defaults: defaults).isEmpty)

        defaults.set(true, forKey: ProductMetrics.keyEnabled)
        ProductMetrics.record(.purchaseVerified, defaults: defaults)
        precondition(ProductMetrics.counts(defaults: defaults) == ["purchaseVerified": 1])
        print("Local metrics, opt-out and reset checks passed")
    }
}
